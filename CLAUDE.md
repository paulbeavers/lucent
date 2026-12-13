# Working on lucent

The desktop half of [starch](https://github.com/paulbeavers/starch): a script
that turns a fresh Arch install into a Hyprland desktop, the configuration it
deploys, and `lucent-config`. `README.md` is written for someone using it; this
file is for someone changing it.

## The configuration is Lua, and that has consequences

Hyprland 0.55 deprecated the hyprlang `.conf` format and 0.57 removes it.
`config/hypr/*.lua` is the current form. The files still ending in `.conf` —
`hyprlock` and `hypridle` — belong to other programs and keep their
own formats.

**`hyprctl dispatch` now takes Lua, and the old syntax fails silently.** With a
Lua config Hyprland wraps everything after `dispatch` in `return
hl.dispatch(...)` and evaluates it, so `hyprctl dispatch dpms off` is a syntax
error. The legacy translator is still in the binary but nothing on the IPC path
can reach it, and the error goes back to the caller, which throws it away. This
had quietly broken screen blanking, log out, `SUPER+C/V` and the workspace row
in the bar. Every call in this repo uses the Lua form:

    hyprctl dispatch 'hl.dsp.focus({ workspace = 3 })'

`hyprctl repl` lists what is under `hl.dsp`. Watch for arguments that are
accepted but wrong: `hl.dsp.dpms("off")` is not an error, it silently means
*toggle*. The table form `{ action = "off" }` is what you want.

**Third-party tools that send the old strings cannot be fixed from here.**
Waybar's `hyprland/workspaces`, for one, hardcodes `dispatch workspace N` with
no setting to change it. Anything new that "does nothing when clicked" is worth
checking here first.

**`hl.config` sets one key and leaves its siblings alone.** That is what makes
`settings.lua` safe: `hyprland.lua` loads it last, so `lucent-config` can
override four input settings without rewriting `input.lua`.

**`settings.lua` is loaded last, which makes it useless for anything the
hand-written modules *act on* rather than read.** Binds are the case in point:
`keybinds.lua` registers all of them when `hyprland.lua` requires it, long
before `settings.lua` exists. That is why the modifier lives in its own
`keys.lua`, which `keybinds.lua` requires itself. Anything else that has to be
decided before a module runs needs the same treatment.

**Window opacity is `opacity.lua`, for the same reason and one more.**
`rules.lua` drops foot's and thunar's own opacity when the file exists, since a
rule multiplies the global value, and it has to know that before `settings.lua`
loads. Like `keys.lua` below, it must never be added to `config/`.

**The modifier is a *trio*: `mod`, `alt` and `solo`.** `keybinds.lua` spells
no modifier literally. Default is `mod=SUPER, alt=ALT, solo=ALT`; picking
Alt/Option in lucent-config gives `mod=ALT, alt=CTRL, solo="ALT + CTRL"`.

Two wrong answers, both of which were written before this one. Reassigning
only `mod` collapses `mod + ALT + H` into `ALT + H` — already Focus left —
eleven collisions Hyprland reports not one of. Then *swapping* the pair, so
the secondary becomes SUPER, fixes every collision and is still wrong: SUPER
is Command, and the whole reason the setting exists is a Mac host that keeps
Command for itself. Thirteen binds would read as bound and never fire, which
beats a collision for being completely silent. **The test for this layout is
that no bind references SUPER at all**, not merely that nothing collides:

    luajit tools/keymap-dump.lua config/hypr ALT | grep SUPER   # must be empty

`solo` exists because `CTRL + Tab` and `CTRL + bracketleft` belong to the
applications running under the compositor, so the three binds that use the
secondary alone take the primary too when ALT leads.

`ALT + CTRL` is a busier namespace than `SUPER + ALT`, because `mod + CTRL`
already carries the resize and silent-workspace binds. That is why the
consume/expel and fit-into-view scrolling binds sit on X and F: on C and V
they collide with Centre window and Toggle floating. Changed in both layouts,
not just the one that needs it, so the keymap keeps one shape. Check both
after touching binds — it normalises modifiers into a modmask the way Hyprland
does, so it catches collisions spelled in a different order that a string
comparison misses:

    luajit tools/keymap-dump.lua config/hypr SUPER   # exits 1 on a collision
    luajit tools/keymap-dump.lua config/hypr ALT

**`hyprctl reload` builds a fresh Lua state.** Verified on 0.56.2: a global set
through `hyprctl repl` is gone afterwards, and every module is re-`require`d
from disk. So rewriting a generated module and reloading is enough — if the
state had been reused, `require`'s cache would have made a changed `keys.lua`
do nothing until the next login, silently.

**`keys.lua` must never be added to `config/`.** It is generated, like
`monitors.lua` and `settings.lua`, and none of those are in the repo. Put it
there and `install.sh` deploys it on every run, overwriting the chosen
modifier — and because the sync only backs up files that differ, it would look
like the setting simply refused to stick.

Check a change with `Hyprland --verify-config -c config/hypr/hyprland.lua`,
which needs no running compositor, or `hyprctl configerrors` in a session.
**Neither reports deprecations.** `--verify-config` said "config ok" to the
`on_created_empty` that 0.57 deprecated; only `hyprctl deprecated-config`, in
a running session, lists them. Run it after every Hyprland upgrade.

**Anything that talks to the IPC socket has to speak Lua.** A Lua-configured
Hyprland evaluates everything after `dispatch` as Lua, so a program that sends
`dispatch focuswindow address:…` gets a syntax error back and its clicks do
nothing. Waybar's `hyprland/workspaces` was the example, and one reason the bar
is lucent's own. Check a new shell component for this before adopting it.

**The bar and the dock are lucent-shell** (`config/lucent-shell/`), one
Quickshell program drawing both, and there is no fallback: Quickshell is a
requirement, installed on Arch and Fedora 44, built by install.sh on Ubuntu
26.04 (below), and missing on Fedora 43, which install.sh refuses.
`QUICKSHELL_MIN` (0.2.1, Fedora 44's) is checked before configs are deployed.
Waybar and a GTK dock used to stand in where Quickshell was missing; they were
removed on 2026-11-05, and install.sh moves their deployed configs into the
backup directory. `autostart.lua` starts `bar.sh`; SUPER+SHIFT+R is `bar.sh
--restart`; theme.sh calls `bar.sh --theme`. The shell reads dock-mode,
dock-position, dock-scope, dock-autohide, dock-pinned and dock-hidden in
`~/.config/lucent`, and the
palette theme.sh renders beside them, `~/.config/lucent/colors.css` and
`font.css`, which lucent-config reads too.

The dock is lucent's own because every packaged one was blurry on a scaled
panel: nwg-dock-hyprland and cairo-dock load icons as bitmaps at the logical
size, so at 1.33 the surface stretches them. That was judged side by side on
the hardware, as every scaling question must be. Not visible from the code:

- **Panel style is one window.** `PanelBar.qml` holds the workspaces,
  `DockRow` and the status modules in one surface, so the dock needs no
  surface or zone of its own there.
- **Its process is `qs`, whatever it runs**, so nothing can use `pgrep -x`
  for it. `bar.sh` finds it by its bar's layer namespace, `lucent-bar` (the
  floating dock is `lucent-dock`), and stops it with `qs kill -p`. `qs -n`
  refuses a second instance.
- **Hiding the dock is IPC, not a stop.** `dock.sh` writes or removes
  `dock-hidden` and then runs `qs -p ~/.config/lucent-shell ipc call dock
  hide|show`; at start `bar.sh` passes the file's state as
  `LUCENT_DOCK_HIDDEN`, because a file's absence cannot be watched. Mode,
  position, scope and auto-hide are read at start, so `dock.sh --mode`,
  `--position`, `--scope` and `--autohide` restart the shell.
- **Minimized is a place, not a state.** Hyprland has none, so
  `minimize.lua` parks a window on `special:minimized`, which nothing shows,
  and the dock lists what is there (`Hypr.minimized`). Bringing one back is a
  *silent* move then a focus: a plain move out of a special workspace also
  closes whatever special workspace that monitor shows, scratchpad included.
  Apps' own minimize buttons cannot work on 0.57: xdg-shell's
  `set_minimized` only feeds the fullscreen-request path and never reaches
  Lua. Only foreign-toplevel requests arrive, as `window.minimize`.
- **Auto-hide is an input region, not an unmap.** The window stays mapped
  with `ExclusionMode.Ignore`; the content slides off the edge, and `mask`
  shrinks to a 3px strip there so windows underneath keep their clicks.
  Once out, the region is the content *plus* the strip: without the strip a
  pointer resting on the edge beside the floating dock left it, hid it,
  reached the strip and showed it again, forever.
- **Dock buttons are kept by key** (`ScriptModel`), so a title that changes does
  not rebuild the button being clicked. A drag draws offsets and saves on
  release, and is dropped when its app is no longer where it was.
- **The focused window comes from Hyprland's event**, not `focusHistoryID === 0`:
  the history keeps its last window when the focus is on an empty workspace.
- **All text is a `Label`**, which is plain text. Qt guesses the format
  otherwise, and a window title could load an image or pass for a menu entry.
- **`Sys` is the only sampler**, for the bars and the overview alike.
  `SystemInfo`, `SystemHealth` and `ProcessList` run while the overview is open.
- **Launching from a test runs the app.** `Apps.launch` executes the desktop
  file's command, so a headless test that launches anything needs a stub of
  that command on its PATH; an mpv test once left two players running. File
  reads from a QML test need `QML_XHR_ALLOW_FILE_READ=1`.
- **Qt does not read GTK's icon theme.** `bar.sh` passes `QS_ICON_THEME` from
  gsettings at start; `bar.sh --theme` restarts the shell only when a theme
  brought a different icon theme. Colours and the font are watched; the watch
  survives theme.sh replacing the files by rename on Quickshell 0.3.2, and has
  not been checked on 0.2.1. SUPER+SHIFT+R always works.
- **It dispatches through `hyprctl`, in Lua**, not quickshell's
  `Hyprland.dispatch`: 0.3 knows about Lua configs, 0.2.1 (Fedora 44's)
  does not. The workspace row is one Repeater.
- **Glyphs are escapes.** Private-use characters get lost along the way (a
  bar's icons and the power menu's were once plain spaces). Write them as
  `\uXXXX` in QML and `$'\U000FXXXX'` in bash, each checked with
  `fc-list ":charset=XXXX"` against JetBrainsMono Nerd Font.
- **The calendar is a rich-text tooltip** in the palette's colours. Week
  numbers come from each row's fourth day: ISO's rule for a Monday-first
  week, and right for a Sunday-first locale too.
- **Its API floor is 0.2.1.** Lint against a package's own types, extracted
  to a scratch directory, with Qt 6's qmllint (`/usr/lib/qt6/bin/qmllint`;
  the `qmllint` on PATH may be Qt 5's and report nothing): `qmllint -I
  <pkg>/usr/lib/qt6/qml FILE`. The singletons (Theme, Settings, Hypr, Sys,
  Apps) show as missing members, because quickshell registers them at
  runtime; that and PanelWindow's `anchor.*`/`margins.*` are not errors.
- **Test it headless** by copying the directory, turning each PanelWindow
  into a FloatingWindow, wrapping its children in an Item and grabbing that
  to a PNG (a window's own content item has no QML engine and cannot be
  grabbed). A fake `hyprctl` on PATH that prints sample `-j clients` drives
  the workspaces and the dock. Icons never load headless, even hicolor ones,
  so judge them in a session. **Stub `pkill` and `pgrep` too** when running
  bar.sh or dock.sh that way: the real ones reach the desktop you are on. A
  nested Hyprland (`Hyprland -c FILE` from a session) with `grim` is the
  other way, and draws the real thing.
- **The panel's right-hand modules are tighter than the top bar's islands**
  (padding 6 rather than 10, margin 1 rather than 2), and each glyph sits 4px
  from its figure. In the panel the dock follows the workspaces rather than
  sitting in the middle, so it moves right as workspaces 6-10 appear.
- **The edge is `~/.config/lucent/dock-position`**, bottom or top. Left and
  right were tried and taken out (2026-10-31): the panel's status items do not
  fit a column, so they only worked in dock style, and an option that did
  nothing in panel style read as broken.
- **Not yet judged on a retina MacBook.** Sharpness at 1.33 is the reason
  lucent has its own dock; that has to be seen on the hardware.

**State that must survive a reload lives on the window or on disk, never in a
Lua table.** `floatall.lua` marks the windows it floated with the tag
`floatall`, so turning the mode off tiles those and leaves the ones a rule
floated alone; a list in the module would be emptied by the first reload.
Which workspaces float is a file, `~/.config/lucent/float-workspaces`, read on
every `window.open` and `window.move_to_workspace`. The old all-or-nothing
marker, `float-all`, still reads as workspaces 1-10 until the first change
replaces it; nothing migrates on load, because `tools/keymap-dump.lua` loads
the module too. The dock's hidden state is `~/.config/lucent/dock-hidden` for
the same reason, and its pins are `~/.config/lucent/dock-pinned`.

## install.sh

**Three distros, one desktop.** `DISTRO` (arch | fedora | ubuntu, from
`/etc/os-release`) selects the package lists, the package manager, the greeter
account and where Hyprland comes from. Everything under `config/` is shared and
must stay distro-neutral. A package added to one list needs its counterpart in
the other two; names differ often — Fedora has `python3-gobject`, `Thunar`,
`qt6-qtwayland`, Ubuntu has `python3-gi`, `mako-notifier`, `libnotify-bin`,
`fd-find`, `qtwayland5`. `dnf repoquery <name>` answers on a Fedora box; for
Ubuntu, nothing local does, so check the archive before writing a name down:

    curl -s "https://people.canonical.com/~ubuntu-archive/madison.cgi?package=NAME&s=resolute&a=&c=&t="

Only one suite per query — a comma-separated list silently returns nothing.
The PPA's own contents come from the Launchpad API (`getPublishedSources` /
`getPublishedBinaries`, which paginate; `total_size` tells you if you only got
the first page). A source published for a series does not mean a binary was
built for it: `uwsm` is a published source for resolute with no binary, and
PPA `waybar` is amd64-only.

Neither Fedora nor Ubuntu has a Hyprland that can read this config. Fedora has
none; **Ubuntu 26.04's universe has 0.53.3**, which has no Lua at all. In both
cases an installed build or an already-enabled repository is respected if it is
new enough, and the default — `nett00n/hyprland` COPR, `ppa:cppiber/hyprland` —
is enabled only when nothing provides one.

On Ubuntu the check used to ask only whether a candidate existed, so universe
satisfied it and the PPA never went on. 0.53.3 ignores `hyprland.lua`, generates
a stock config and starts nothing, and its wallpapers are in
`hyprland-backgrounds`, so the whole desktop was a black screen and a pointer.
A machine in that state re-runs `install.sh` to replace it, along with the hypr*
tools that share its libraries. **The PPA has no arm64 builds in any series**, so
there the script refuses rather than installing the old one.

**That replacement cannot be an upgrade.** The PPA's `libhyprcursor1`,
`libudis86.1` and `hyprland-data` ship files still owned by `libhyprcursor0`,
`libudis86-0` and `hyprland`, with no `Replaces` to cover them, so dpkg stops with
"trying to overwrite" and leaves the stack half unpacked, with `hyprland` at `iU`
reporting the new version. install.sh removes those three first, and treats `iU`
as needing the same. **Test apt changes against real apt**, in a chroot of
`ubuntu-base` under `unshare --map-auto --map-root-user --mount --pid --fork`: it
needs no root, and a dependency check of the indexes passed this collision clean.

**The PPA's hyprpolkitagent crashes everywhere but Hyprland.** Its package enables
it in `graphical-session.target` for every user, so it starts under GDM's greeter
and in a GNOME session too. GNOME Shell holds the agent slot there, so 0.2.0 logs
`An authentication agent already exists` and segfaults in `libsdbus-c++`, ten
restarts at a time, leaving reports in `/var/crash` that Ubuntu shows as crash
dialogs. In the Hyprland session itself it is healthy, which is why this looks
intermittent. install.sh adds a drop-in with
`ConditionEnvironment=XDG_CURRENT_DESKTOP=Hyprland`. That condition reads the
user manager's environment, which is why autostart.lua starts the agent in the same
shell as `dbus-update-activation-environment`: under GDM's plain Hyprland entry
there is no uwsm to have set it already.

**26.04 has no Quickshell, so install.sh builds one.** The source is Ubuntu's own
package from the next release, pinned by hash in `QUICKSHELL_SHA256`, without its
crash handler because `libcpptrace-dev` is the one build dependency 26.04 lacks. It
is a real `.deb`, the build dependencies are removed afterwards (suggests ignored, or
`xml-core` keeps `debhelper`), and a failure stops the install after that clean-up,
so a re-run retries. Its log is `/tmp/lucent-quickshell-XXXXXX.log`. Two costs: a
superseded source leaves the pool, which turns that URL into a 404 and a fresh install
into a refusal until `QUICKSHELL_DSC` is moved on; and it depends on `qt6-base-private-abi` and `qt6-declarative-private-abi`,
so a Qt ABI update in `resolute-updates` needs a rebuild. A release that packages
it skips all of this, because a candidate wins.

**Ubuntu's packages enable their user units for every graphical session**, in
`/etc/systemd/user/graphical-session.target.wants/`. autostart.lua starts
`hyprland-session.target`, which brings them all up beside the copies it starts
itself, so a Hyprland session had a second hypridle and, while lucent still installed
waybar, a second bar. At GDM's greeter the same units fail in a restart loop.
install.sh masks `waybar`, `hypridle`, `mako`, `swaync` and `hyprsunset` on Ubuntu.
`foot-server`, uwsm's `fumon` and `spice-vdagent` are left: they do no harm. Anything
new that runs twice, or fails only at the login screen, is worth checking here
first, and nothing in lucent can use `systemctl --user` on a masked unit.

**Ubuntu turns on subpixel font smoothing and Arch does not**, through
`/etc/fonts/conf.d/10-sub-pixel-rgb.conf`. `config/fontconfig/conf.d/` overrides it
per user, so every distro renders greyscale. It wins because `50-user.conf` reads
that directory after the system's `10-` files. Check with `fc-match -v sans | grep
rgba`, where 5 is none; running programs keep what they loaded.

**Ubuntu's floor is 26.04, and both reasons matter.** The PPA reaches only
0.54.3 on 24.04, below the 0.55 that reads the Lua config; and 24.04's archive
has no `swayosd`, which is the *only* thing bound to the volume, mute and
brightness keys — so a 24.04 desktop would come up with those keys silently
dead, which is this repo's least favourite failure mode. An older release is
refused by codename, not version number: a derivative reports its own
`VERSION_ID` (Mint 23 is Ubuntu 26.04), so `UBUNTU_CODENAME` is the only field
that says which archive is underneath. Every codename *below* the floor is
listed, so an unrecognised one can only be newer and proceeds with a warning
rather than refusing a release that did not exist yet.

**The login manager is SDDM on Arch and greetd + tuigreet elsewhere.** Arch
switched on 2026-10-26: tuigreet draws on the text console, and its box came
out as stray characters, inconsistently and worst on slow machines. SDDM is
set up as Omarchy sets it up — its Qt 6 greeter drawn by Hyprland, under a
theme of our own (`sddm/lucent/`, laid out like `hyprlock.conf`). Three things
about it are not visible from the code:

- **The greeter's Hyprland gets a config of its own, `/etc/lucent/greeter.lua`,**
  built by `write_greeter` from the desktop's generated `monitors.lua`,
  `gpu.lua` and `keyboard.lua`. The greeter runs as `sddm` and cannot read a
  home directory, so they are copied, and the config phase rebuilds the copy
  every run. Without them the login screen would have the wrong scale, the
  wrong keyboard layout and, under UTM or Parallels, two pointers.
- **`metadata.desktop` must say `QtVersion=6`.** Without it SDDM starts its
  Qt 5 greeter, which needs `qt5-declarative`, which nothing installs: no
  login screen at all.
- **An Arch machine with our greetd keeps it unless `--login-manager` is
  given.** A plain re-run is a config refresh and must not swap a working
  login screen; it first did, on a desktop that was not a starch install, and
  failed half way with neither greeter enabled. With the flag, the `Managed
  by` marker in `/etc/greetd/config.toml` marks greetd as ours: it is
  disabled, SDDM is enabled, and only then is every `greetd*` package removed
  together — `greetd` and `greetd-agreety` depend on each other, so removing
  `greetd` and `greetd-tuigreet` alone is refused by pacman. Enabling before
  removing means a failed removal still leaves a login screen.

Test the theme without logging out, against the installed copy:
`sddm-greeter-qt6 --test-mode --theme /usr/share/sddm/themes/lucent`.

**The greetd account is named differently on Fedora and Ubuntu**, and
`config.toml` naming one that does not exist is a login screen that never
appears: `greetd` on Fedora, `_greetd` on Debian and Ubuntu (from the
package's `sysusers.d`). Ubuntu also arbitrates through
`/etc/X11/default-display-manager` as well as the systemd alias — a display
manager installed later reads that file to decide whether to take the alias
back, so the unit alone does not keep greetd in charge.

**`grep -s` still exits 2 on a missing file**, and under `set -o pipefail` that
exit comes out of the whole pipeline and reads as "no match". 26.04 is
deb822-only and ships no `/etc/apt/sources.list` at all, so the universe check
failed on every real machine: each run decided universe needed adding, the
system phase could never report itself complete, and a re-run never became the
config-only refresh it is supposed to be. `apt_component_enabled` now passes
grep only the paths that exist.

**Ubuntu's installed-package set is cached**, because `pkg_installed` is called
once per name in `WANTED` and one `dpkg-query` pass costs the same as one
lookup. It is read before anything is installed, so `UBUNTU_PKGSET=""` after
`apt-get install` is not optional — without it every package just installed
reads back as still missing and the run reports all of them as skipped.

**apt has no `--skip-unavailable`.** One unknown name fails the whole
transaction, so anything no enabled repository offers is filtered out *before*
`apt-get` sees it. That filter has to wait for both universe and the Hyprland
PPA, or the first run writes the entire desktop off as unavailable and then
leaves it uninstalled on the very run that enables the component.

**Ubuntu's `firefox` is a transitional stub** that installs snapd and the
snap, and it carries a *higher* version than Mozilla's real `.deb`, so the
pin in `/etc/apt/preferences.d/mozilla` is what makes the repository work at
all. Without it apt keeps choosing the snap.

**Ubuntu Desktop arrives with that stub already installed**, and counting it as
Firefox left the snap in place with the repository unused, and theme.sh's Firefox
rendering looking in directories the snap does not use. install.sh now replaces it,
which apt calls a downgrade because of the stub's epoch, and refuses under `-y`
without `--allow-downgrades`. It waits while the snap is open. It copies
`~/snap/firefox/common/.mozilla/firefox` to `~/.mozilla/firefox` and writes the mapping
from `/usr/lib/firefox`'s hash to that profile into `profiles.ini` and `installs.ini`.
Without the mapping Firefox silently starts a new, empty profile, which a test against
a real Firefox caught: clearing the snap's own mapping is not enough. On a first run
it also has to install curl itself, because `PKGS_BASE` comes later, and with no key
the machine stayed on the snap. That is the likely reason it was left there.

**Apport turns aborts at logout into crash dialogs at the next login.** hyprlock,
hypridle and others assert on losing the compositor, which Arch's coredumps keep quiet
about. `/etc/apport/report-ignore/lucent` lists those programs by path, and only those:
Hyprland, the bar and applications still report. What is left of a real crash in one
of them is `journalctl` for services, and `journalctl -t lucent-lock` for hyprlock.

**It does not touch the boot.** No Plymouth, initramfs or kernel command line:
the splash lives in starch, which owns the machines it installs. It used to live
here, and on Fedora that meant a desktop install replacing the distro's boot
theme and rebuilding every initramfs.

**starch sources `lib/packages-arch.sh`**, for the medium's offline repository,
and `lib/broadcom-ids.sh`, on the medium. Both hold arrays and nothing else, so
that they can be sourced anywhere. A package an Arch machine may ask for has to
be in the first, or an offline install fails.

`install.sh` is the options and the order of steps; `lib/` does the work, with one
`packages-` and one `system-` file per distribution. A new top-level entry here
has to be named in starch's `build.sh`, which stops until it is.

**`gpu.lua` and `keyboard.lua` carry a checksum of themselves.** While it matches
nobody has edited the file and a run may rewrite it; once it does not, the file is
the user's. One without a checksum, from 26.12, counts as unedited when its code
is what that version generated.

**NVIDIA's open driver needs Turing or newer**, and its package blacklists
nouveau, so one older card in the machine keeps it on nouveau and Mesa. A driver
that is already there is never removed.

Idempotent by design: a second run detects that packages and services are in
place and becomes a config sync, and asks for root only for what changed. It
backs up only files that actually changed. Two synced files are patched after
they land — theme.sh writes the palette and font into `hyprlock.conf` and
between markers in wofi's `style.css`, and wallpaper.sh the wallpaper into
`hyprlock.conf` — so the sync compares them with those values masked
(`themed_view`), or every run would back them up and copy them again.

**What lucent-config owns is seeded, not synced.** `defaults/` holds files that
are copied only when missing: today `hypr/hypridle.conf`. Shipping it in
`config/` put the default timeouts back over the Idle page's on every run, the
`keys.lua` trap again, silently. `colors.lua` is not shipped at all: theme.sh
writes it, and `theme.lua` falls back to a built-in palette until it exists.
`monitors.lua` is left alone once written, so a hand-tuned layout survives,
and so is the lid drop-in — lucent-config owns it afterwards. It used to be
rewritten whenever it differed from the default, which put a lid set to
"lock" in lucent-config back to suspend on the next run, silently.

**The repo was `hyprland-setup` until 2026-10-17**, and installed machines
still say so: `/etc/greetd/config.toml` carries `Managed by hyprland-setup`,
and that marker is how a re-run knows greetd is already done. The check
accepts both names. Drop the old one and every existing install treats its
own greetd config as foreign, and the system phase stops reporting complete.

The settings app was `starch-config` until the same day, and the rename left
three things for an installed machine that the code still has to handle:

- install.sh removes `/usr/local/lib/starch-config`, its `/usr/local/bin`
  link and its `.desktop` file, or the launcher shows two "Settings".
- `~/.config/starch/settings.json` became `~/.config/lucent/settings.json`,
  and `10-starch-lid.conf` became `10-lucent-lid.conf`. Each old name is
  read while the new file is absent and removed when the new one is written;
  install.sh renames an old lid file in place. Drop the fallbacks and an
  install that had turned the welcome page off gets it back, and one with its
  lid set to "lock" goes back to suspending.
- Generated files written before the rename still say `Generated by
  starch-config` in their header. Harmless; they change on the next save.

**Grep for the halves, not just the name.** The title bar spelled it as two
labels, `"starch"` and `"config"`, and survived a rename that searched for
`starch-config`. The lid path lived in install.sh *and* lucent-config, and
renaming one left the other recreating the old file on every run. Before
calling a rename done, `grep -rni starch` and account for every hit.

**Anything `*.sh` under `config/` is chmod 755 on deploy**, deliberately:
install media strips modes, so without it every keybind that runs a script is a
silent no-op. A new script that is not `*.sh` will not get the bit.

## lucent-config

GTK4 through PyGObject, **deliberately without libadwaita** — it encodes
GNOME's design language and resists being overridden.

- **`sidebar`, `titlebar` and `card` are built-in GTK style classes** with
  their own backgrounds and `:backdrop` variants. Styling them is arguing with
  Adwaita, and Adwaita's more specific selectors win. Every class here is
  namespaced `sc-`. Suspect this first for "my CSS is being ignored".
- **Translucency is not symmetric.** A dark `@base` at 60% over a wallpaper
  still reads dark; a light one turns grey and swallows its own dark text.
  `theme.py` decides light-vs-dark from `@base` luminance and the stylesheet
  carries two sets of alphas. Test any visual change against Catppuccin Latte.
- It is themed from `~/.config/lucent/colors.css`, the palette `theme.sh`
  renders for the shell too, watched via a monitor on the *directory* — `theme.sh` moves a temp
  file into place, so a watch on the old inode goes deaf after one switch.
- It never edits a hand-written config. It owns `hypridle.conf`, `settings.lua`,
  `keys.lua` and `opacity.lua`, and rewrites them whole. `monitors.lua` is edited
  in place (`monitors.py`), because nwg-displays writes it too and it has rules
  for screens that are not connected. `.bak` is the last file the app did not
  write itself. `hypridle.conf` has the same `general` block as
  `defaults/hypr/hypridle.conf`, and a test compares them.
- hypridle runs even with every timeout off: it is what locks before a sleep.
  Outside the home directory it owns one file,
  `/etc/systemd/logind.conf.d/10-lucent-lid.conf`, written through pkexec.
- Its own record of choices, `~/.config/lucent/settings.json`, holds only
  what cannot be read back from the system — today just "show at login". It
  is created the first time that switch is touched, so its absence is normal.
- The Dock page keeps no state of its own. "Show at login" is the
  `dock-hidden` marker SUPER+D writes, and the style is `dock-mode`, applied
  through `dock.sh --mode`; the page reads both back.
- Nor does the Windows page. Its switches, one per workspace 1-10, are
  floatall.lua's floating workspaces, which SUPER+SHIFT+V toggles for the
  workspace in front of you: the page reads `~/.config/lucent/float-workspaces`
  back, and Apply calls `require("floatall").set_workspaces({...})` through
  `hyprctl repl`. That reaches the module keybinds.lua already loaded, so open
  windows float or tile at once. Apply sends only the switches you touched,
  laid over the file as it is then, because the key may have changed other
  workspaces since the page was drawn.
  It watches the file's directory (floatall.lua replaces the file by rename),
  so the switches follow the key while the page is open.

Display scale is the setting worth understanding: a scale is legal only if it
is a multiple of 1/120 *and* divides the resolution into whole pixels both
ways. Hyprland accepts anything and then silently snaps, so a config can say
1.5 while the session runs at 1.6. `scales.py` enumerates the legal ones.

## The terminal is foot, not kitty

kitty draws with OpenGL. Under UTM on a Mac it opened an empty window, which
is worse than failing: `terminal.sh` used to fall back to foot when kitty
*exited* at launch, and an empty window never exits. foot draws on the CPU, so
it opens on any graphics stack, and since 2026-10-25 it is the only terminal.
What that gave up: ligatures and kitty's image protocol (foot does sixel).
foot reads `colors.ini` only at start, but theme.sh recolours open windows by
writing OSC 4/10/11/12/17/19 to each one's pty. The font cannot follow that
way, so a theme's `mono` reaches new terminals only.

**A theme can carry fonts and icons** (`font`, `mono`, `icons`; Adwaita Light
uses them). Each target gets the family where it can be overridden: the shell
from `font.css`, kept out of `colors.css` so that lucent-config can take the
palette alone and append `font.css` after its own stylesheet, keeping its
monospace look the default; foot and mako from their included files, which come after
their own `font=`; wofi inside its theme markers, its hand-written `*` rule
no longer naming a family; hyprlock and `colors.lua` by substitution. GTK's
font family is theme.sh's too, with the size left alone because it is the
Look page's — which is why install.sh no longer sets `font-name` on a
re-run: it would undo a theme's font. A theme without a key gets lucent's
default back, so switching away restores everything.

**GTK apps follow the palette through `gtk-3.0/lucent.css` and
`gtk-4.0/lucent.css`,** which theme.sh renders and each toolkit's `gtk.css`
`@import`s (one line, added at the top if missing, so a hand-written
`gtk.css` survives). Not obvious from the code:

- **GTK 3 needs explicit widget rules.** Adwaita's GTK 3 rules use literal
  colours, so redefining its named colours (`@theme_bg_color`) changes almost
  nothing. Every GTK 3 toplevel — window, dialog, message dialog, menu,
  tooltip — carries the class `background`, so the rules hang off
  `.background:not(#window)`: wofi's window is `#window`, already themed by its
  own stylesheet, which these would otherwise override. Note that `:not(#id)` counts as an id for
  specificity, so every rule carries the prefix or loses to the bare one.
- **GTK 4: libadwaita only.** libadwaita (1.6+) takes its colours from CSS
  variables (`--window-bg-color` and the rest), set in `:root`. GTK 4's own
  theme uses literal colours too, and rules for plain GTK 4 apps
  (pavucontrol) would also land on lucent-config and on libadwaita's
  widgets, with no selector to tell them apart, so those stay stock.
- **The import helper once never wrote the import on a fresh machine.**
  `{ echo; [[ -f $conf ]] && cat "$conf"; } > tmp && mv` fails the whole
  write when gtk.css does not exist yet, because the `&&` is the group's
  last command. It is an `if` now. Test both a missing and an existing
  gtk.css.
- GTK rereads these only when the GTK theme name changes: dark to light
  recolours open windows, dark to dark reaches new ones. A running
  `thunar --daemon` keeps what it loaded; `thunar -q`.
- **Test headless with GTK's Broadway backend:** `broadwayd :7` (GTK 4:
  `gtk4-broadwayd :8`), the app with `GDK_BACKEND=broadway
  BROADWAY_DISPLAY=:7` under `dbus-run-session`, and headless Firefox's
  `--screenshot` of a page that iframes `http://127.0.0.1:8087/` and holds
  its load event open a few seconds (a screenshot at plain load is blank).
  Set `GTK_THEME=Adwaita:dark` as the session does. Stop everything by PID
  afterwards; the private bus leaves gvfsd, tumblerd and xfconfd behind.

**Firefox follows the palette through `userChrome.css`, not GTK.** With
"System theme" Firefox takes its toolbar from GTK's header bar
(`-moz-headerbar`), but it came out stock grey whatever gtk.css said. So
theme.sh's `render_firefox` writes `chrome/lucent.css` into every profile in
`profiles.ini` — under `~/.config/mozilla/firefox`, where Firefox keeps new
profiles now, and `~/.mozilla/firefox` — imports it from `userChrome.css`
and adds `toolkit.legacyUserProfileCustomizations.stylesheets` to `user.js`,
each only if missing. It sets Firefox's own colour variables, and those get
renamed, so it writes two generations: 158's (`--toolbar-background-color`,
`--toolbar-text-color`) and 150's, which Fedora 44 ships (`--toolbar-bgcolor`,
`--toolbar-color`). A Firefox whose names are in neither list stays stock grey
with every file in place, which is how this was found. List the current ones from `browser-colors.css` and the
rest of `browser/omni.ja` (`unzip -p ... '*.css' | grep -o -- '--toolbar-[a-z-]*'`)
before adding one. Firefox reads userChrome only at start; autostart runs
`theme.sh --firefox` so a profile made since the last switch is themed by
the next login.

Check it headless through Marionette, which can run script in the browser
window itself (a screenshot of `browser.xhtml` in a tab does not get
userChrome): `firefox --headless --marionette -remote-allow-system-access
--profile DIR`, then over its TCP protocol `WebDriver:NewSession`,
`Marionette:SetContext {"value":"chrome"}` and `WebDriver:ExecuteScript`
with `getComputedStyle(document.getElementById("nav-bar")).backgroundColor`.
Use a scratch profile and a non-default `marionette.port`, and stop it by
matching that profile path, never by name.

**foot's colour section depends on its version.** 1.26 renamed `[colors]` to
`[colors-dark]` and `[colors-light]`, and 1.28 removed the old name; Ubuntu
26.04 ships 1.25 and Fedora 43 1.24. `theme.sh` asks `foot --version`. Check a
rendered config with `foot --check-config -c FILE`, which exits non-zero on
any unknown key or section.

## Traps that cost a day each

**The wallpaper is swaybg now, and that was the fix.** hyprpaper's apply is an
IPC call that answers "ok" whether or not it has a surface to paint on, and
0.8.4 has no verb to ask what it is showing — so a bare desktop could not be
told from a working one, and three rounds of timeout tuning chased a race that
may never have been the problem.

swaybg takes the image as an argument. No daemon, no socket, no ordering —
`autostart.lua` calls `wallpaper.sh --restore` and nothing has to be waited
for. Changing wallpaper replaces the process: start the new one, then kill the
old, so the bare compositor never shows between them.

Two things from that episode are worth keeping. `wallpaper.sh` still writes a
line to `$XDG_RUNTIME_DIR/lucent-wallpaper.log`, because a wallpaper that does not appear leaves no
other trace on the machine it happened on. And a VM cannot test any of this:
`-vga std` gives no usable GL, so hyprpaper could not paint there by any route,
and I read its "no target" message as a config mismatch when it meant "no
surface" — then built a fix on that reading. Wallpaper behaviour is judged on
real hardware or not at all.

**A KVM switched away kills hyprlock, and it looked random.** Seen on 0.57 with
hyprlock 0.9.7: the machine wakes with its only monitor on another computer,
Hyprland swaps in a `FALLBACK` output, drops clients with `unknown object (N),
message attach` in the session's journal, and hyprlock aborts on losing its
connection. Wakes with the KVM on this machine never did it. The session stays
locked with nothing to unlock it, so it took a reboot over ssh. Which side of that
race is at fault is not established. `lock.sh` therefore stays running and starts
hyprlock again for as long as `hyprctl locked` says `true`, which needs
`misc.allow_session_lock_restore`. It asks Hyprland rather than reading the exit
status, because hyprlock exiting without an unlock is the same problem however it
exits, and it pauses first because an unlock may not be handled yet when hyprlock
exits. No answer is not "unlocked": it asks again for as long as the compositor
lives. hyprlock also fades out for some seconds after an unlock, so `locked` goes
`false` while it is still running, and a lock asked for in that time waits for it
to finish rather than being dropped.

hypridle's `inhibit_sleep = 3` holds a sleep until the session is locked. Its
default does that only when `lock_cmd` contains the word "hyprlock", which it no
longer does. `pidof hyprlock` is not the test to put back: it sees other users'.

Test against a nested compositor, which leaves your own session alone: run
`Hyprland -c FILE` from a session, point `HYPRLAND_INSTANCE_SIGNATURE` and
`WAYLAND_DISPLAY` at the new instance (`hyprctl -j instances`), and run `lock.sh`.
`kill -ABRT` is the crash and `kill -USR1` a real unlock. Restarts are logged under
`journalctl -t lucent-lock`.

**A hyprlock that ends without a password counts as a failed login.** It
starts `pam_authenticate` as it locks, and when it goes for any other reason
than a correct password — unlocked by `SIGUSR1`, or refused because the session
is already locked — PAM records the abandoned conversation as a failure
(`conversation failed`). On Arch hyprlock's stack is `login` → `system-auth`,
whose `pam_faillock` (defaults: 3 within 15 minutes locks for 10) is shared with
`sudo`, so three of those lock you out of both, the lock screen included, with
the right password. A hyprlock that is killed or crashes records nothing.

That is what happened on 2026-11-03: after the KVM crash above, hypridle started
hyprlock three times over the dead lock, each was refused and counted, and the
account locked. `misc.allow_session_lock_restore` lets a new hyprlock take the
lock over instead, which a nested test confirmed adds no failure, so this path
is closed. Do not reopen it: nothing in lucent should unlock hyprlock by signal,
or start a second one alongside it (`lock.sh` holds a lock file for that). The
lock screen keeps `pam_faillock` deliberately; exempting it would end these
lockouts and allow unlimited guessing. Ubuntu's default PAM has no faillock.

The way out of a lockout needs no root: the tally is a file the user owns, so
`faillock --user $USER --reset` clears it, over ssh too. Test anything that
touches this in a nested compositor, check `faillock --user $USER` before and
after, and reset it afterwards: the tally is the real account's.

## Broadcom: check the kernel's table, not a datasheet

`WL_IDS` in `lib/broadcom-ids.sh` is the list of cards the
in-kernel drivers *cannot* drive. Two were wrong — 43ba (BCM43602) and 43a3
(BCM4350) — and brcmfmac claims both outright and ships their firmware, so
listing them blacklisted the driver that works and loaded `wl`, which cannot
bind them. A 2013 15" MacBook Pro had no wireless at all as a result. Before
adding an id:

    modinfo brcmfmac | grep -oiE 'd0000[0-9A-F]{4}'

If brcmfmac claims it, `wl` is the wrong answer. And `wl` matches on PCI
*class*, not device id, so it is autoloaded for cards it cannot drive and
races the right driver — which is why a card that is not on the list now gets
`blacklist wl` written for it rather than nothing.

## Parallels on a Mac: the display and the cursor

Fedora aarch64 under Parallels, virtio-gpu (vendor 0x1af4, so `gpu_has
virtual`), `systemd-detect-virt` says `parallels`. GNOME looks right there out
of the box; Hyprland did not, in four ways.

**Black bars left and right, cursor still visible in them.** `monitors.lua`
said `highrr`, and a virtual display advertises thirty-odd modes all near
60Hz, so that picked 1600x1200 for a 2936x1846 window and the host
pillarboxed the 4:3 frame. The Mac draws the cursor, which is why it could go
into the bars. `install.sh` writes `preferred`, the mode it works the scale out
from. Not `highrr` on real hardware either: it sorts by refresh rate first, so a
4K 60Hz monitor that also lists 1024x768 at 75Hz starts in that.

**Two cursors, and a pointer that never changed shape.** virtio-gpu only
exposes a cursor plane to an *atomic* client that sets the hotspot client cap.
mutter does; aquamarine never does — not 0.15.1, not master as of 2026-10-17,
and its atomic path never writes the hotspot properties either, so an upgrade
will not help. Under atomic, Hyprland can only draw a software cursor, and
Parallels draws the Mac's over it. The first answer was `cursor.invisible`,
which left the Mac's pointer: one cursor, but never a resize arrow.

What works is `AQ_NO_ATOMIC=1`, aquamarine's legacy DRM path, plus
`no_hardware_cursors = 1`. On that path the Mac's pointer stays hidden behind
Hyprland's software cursor, which changes shape properly. That was found by
testing, not derived; the legacy path sets cursors through
`DRM_IOCTL_MODE_CURSOR2`, which carries a hotspot, and is the likely reason.
`gpu.lua` sets both when `systemd-detect-virt` says `parallels`, `qemu`,
`apple` or `vmware`; the user confirmed one pointer under VMware Fusion on
2026-11-01. The last two are UTM on a Mac (QEMU under Hypervisor.framework, and
Apple's Virtualization framework), added on 2026-10-26 by analogy and not yet
confirmed there. QEMU on a Linux host says `kvm` and hides its own pointer: a
virtio-vga-gl VM with a USB tablet showed one pointer without the fix. On
2026-10-26 the user confirmed one pointer in UTM (`qemu`). UTM also cut rounded
window corners off and left them black; of shadow, blur, `rounding_power` and
`rounding`, only `rounding = 0` fixed it, so `gpu.lua` sets that for `qemu`
and `apple`, and loads after `theme.lua` so it wins. `hl.env` in the config is early enough for `AQ_` variables: the log
shows the config read well before aquamarine opens the GPU. But it only takes
effect **at login**, never on reload.

The hardware plane does show up on the legacy path (planes of type 2 in the
log), and it is the wrong answer. Rendered on the GPU its buffer came out
blank, so the pointer vanished whenever it fitted in the 64x64 plane; with
`use_cpu_buffer = 1` it flickered and hid itself.

**Judge any of this from a fresh login, not from `hyprctl eval`.** Switching
to the software cursor at runtime left the old hardware image on the plane,
which hid the Mac's pointer and made it look as if the software cursor alone
did that. The next config reload cleared the plane and the second pointer came
back. The same thing happened in reverse when a rollback was copied over
`gpu.lua` just before a login: the test that was meant to run never did. Check
`AQ_NO_ATOMIC enabled, using the legacy drm iface` in `hyprland.log` before
believing a result.

**Cursor size is the default 24.** Hyprland's cursor is scaled by the monitor
scale like everything else, so 24 at 1.6 is about the Mac's size. `gpu.lua`
used to set 48, for the Mac's pointer, which showed the guest's image
unscaled; with Hyprland's own cursor that came out double. One fix from that
time still matters: **a reload puts the cursor back to the size Hyprland
launched with**, so `setcursor` reads `$XCURSOR_SIZE` and runs at the top
level of `autostart.lua` as well as in the start handler.

**VMware's SVGA graphics: GPU-drawn clients die on their first frame.** Seen
on Fusion on Apple silicon (Fedora 44 aarch64, `vmwgfx`, Hyprland 0.57,
aquamarine 0.15.1, Mesa 26.0). The client sends `create_immed` for a dmabuf
(AR24, implicit modifier) and then `wl_surface.attach`, and Hyprland ends the
connection with `invalid arguments for wl_surface#N.attach`: GTK 4 says only
"Lost connection to Wayland compositor", and Quickshell loads its config and
exits 255, so there is no bar or dock and nothing on screen says why. `bar.sh`
sends the shell's output to /dev/null, so run `qs -p ~/.config/lucent-shell` by
hand to see it. Why Hyprland rejects the buffer is not established.
CPU-drawn clients are fine. `gpu.lua` sets `GSK_RENDERER=cairo` and
`QT_QUICK_BACKEND=software` under `vmware`, tested one at a time on each client;
`LIBGL_ALWAYS_SOFTWARE=1` also worked on both but was not chosen, because an
`hl.env` reaches Hyprland's own renderer too. hyprlock needs its own treatment,
in `scripts/lock.sh`, which the lock key and hypridle's `lock_cmd` call: its
default `screencopy_mode` aborts on the same rejection before it locks, leaving
the desktop open, and with CPU screencopy alone it takes the lock and then dies,
leaving "the lockscreen died". CPU screencopy plus `LIBGL_ALWAYS_SOFTWARE=1` was
confirmed to lock and unlock. Not covered: mpv needs `vo=wlshm`.

**Option+I "stopped working" after picking 200%.** The window was floating at
x=1843 on a desktop now 1468 wide; lucent-config is single-instance, so the
bind re-presented a window nobody could see. lucent-config now centres its own
window, by pid, after any display change. Option+Ctrl+C does it by hand.

Still open, as of 2026-10-18:

- **Two pointers again along the top edge, on a notched MacBook in full
  screen.** The strip level with the notch is the Mac's menu-bar area: the
  moment the pointer enters it anywhere, the Mac draws its own pointer over
  Hyprland's, and it stays until the pointer goes up to the menu bar and back.
  The workspace numbers sit in that strip, so clicking them is the usual way
  to set it off — which made it look like the fix above coming and going.
  Nothing in the guest changes it. "Optimize for games" does not help, and
  Finder's "Scale to fit below built-in camera" is not offered for Parallels.
  What works is a 16:10 resolution on the Mac (1512x945 rather than 1512x982
  on a 14"), which keeps the whole desktop below the notch — for every Mac
  app too, which is why it is not a default.
- **GNOME left `gsettings` cursor-size at 48.** Everything lucent sets says
  24 and nothing has shown a big cursor since, but if a GTK app ever does,
  that is the first place to look — the settings portal can hand it to GTK.
- **Only 100% and 200% are offered at 2936x1846.** Not a bug: 1846 = 2·13·71,
  so no fraction of 1/120 between 1 and 2 divides both axes. A fixed
  resolution in Parallels (2880x1800 or 2560x1600) gives many more. GNOME
  offered the same two for the same reason. 2560x1600 at 1.6, picked in
  lucent-config, looks sharp on the machine this was worked out on.
- **`prlcc` does not run under Hyprland** — it is Parallels Tools' X11 session
  helper — so clipboard sharing with the Mac probably does not work. Untested.
- A mode picked in lucent-config is an explicit one such as `2936x1846@59.98`,
  which stops following the host window if it is resized. Changing only the
  scale leaves `preferred` in place.

## Tests

`tests/run`, which GitHub runs on every push with shellcheck. They use scratch
directories and stand-ins and leave the session alone; `test-shell-dock` runs the
real shell offscreen. What they cannot see is a real screen, a suspend, PAM, or
anything on Fedora and Ubuntu.

## Releases

Handled as in starch, whose CLAUDE.md ("Publishing") has the whole procedure.
`RELEASE` holds the release `main` is working towards, and lucent-config's
About page shows it. It moves together with starch's: `build.sh` there stops
when the two differ. A published release is tagged in both repos without the
century (`26.12` for `2026.12`), and is patched on a branch cut from that tag
(`2026-12`, with `2026.12.1` in `RELEASE`). The post-commit hook leaves such a
branch alone, so starch's is bumped by hand.

## Install the hooks on a fresh clone

`.git/hooks` is not tracked, so a clone has none — and starch's CLAUDE.md says
the submodule pin is automated. On a clone that has not run this, that
statement is false, which is worse than no automation: the next session will
trust it and ship an ISO missing the fix it was built for, which is what
happened twice before the hook existed.

    ./tools/git-hooks/install

`tools/git-hooks/post-commit` is the tracked copy. It finds starch as a sibling
of this repo, from a worktree too; set `STARCH_REPO` if they are not side by side. It acts only when
both repos are on `main`.

## Do not run sudo from a tool call

There is no TTY, so sudo cannot prompt, and PAM counts each failure. With
`deny=3` three calls in one chain lock the user out of sudo for ten minutes.
Hand them the command — `./install.sh --configs-only` makes several.
