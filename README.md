# lucent

Turns a fresh Arch Linux, Fedora or Ubuntu install into a working Hyprland
desktop, and keeps the result editable rather than magic. Fedora includes
aarch64 — Fedora Asahi Remix on Apple silicon is the tested case. Ubuntu means
26.04 LTS or newer, and the Ubuntu-based distributions that keep its
repositories.

## On a new machine

Start from a fresh Arch install with a network connection and an ordinary user
account in `wheel`. Run it as that user, not as root — it calls `sudo` itself,
for the few steps that need it.

```bash
sudo pacman -S --needed git
git clone https://github.com/paulbeavers/lucent.git ~/lucent
cd ~/lucent
./install.sh
sudo reboot
```

That installs the packages, enables the services, writes the config into
`~/.config`, detects the displays and the GPU, and installs `lucent-config`.
It takes a while on a cold pacman cache, and asks for your password once.

`--dry-run` shows what it would do and writes nothing. Re-running afterwards is
safe and cheap — see **Re-running** below.

If you would rather not build a machine by hand, the [starch](https://github.com/paulbeavers/starch)
ISO installs all of this and then removes itself, leaving a plain Arch system
with this desktop on it.

## On Fedora

Fedora 44 or later, any edition, x86_64 or aarch64 — including Fedora Asahi
Remix on Apple silicon. 44 is the first Fedora to package Quickshell, which draws
lucent's bar and dock; on an older release the script stops before changing
anything. The steps are the same:

```bash
sudo dnf install git
git clone https://github.com/paulbeavers/lucent.git ~/lucent
cd ~/lucent
./install.sh
```

What differs from Arch:

- **Hyprland comes from a COPR.** Fedora does not package it. The config is
  Lua, so Hyprland has to be 0.55 or newer. If one that new is already
  installed, or an enabled repository already offers one, that is what gets
  used. Only when nothing does is the
  [`nett00n/hyprland`](https://copr.fedorainfracloud.org/coprs/nett00n/hyprland/)
  COPR enabled, and an older Hyprland already installed is upgraded from it. It
  also supplies `uwsm`, `hyprpolkitagent`, `swayosd` and `cliphist`.
- **Your login screen stays.** Fedora Workstation already has GDM, which lists
  Hyprland's sessions by itself, so greetd is not installed. Pick
  **Hyprland (uwsm-managed)** from the session menu. `--login-manager`
  replaces GDM with greetd + tuigreet instead.
- **It boots to a login screen.** Fedora Server and minimal installs start in
  text mode. Where the script sets up greetd, it makes `graphical.target` the
  default too.
- **Nerd Fonts are downloaded.** Fedora does not package JetBrainsMono Nerd
  Font or the Nerd Font symbols, so they come from a pinned upstream release,
  checked against its checksums, into `/usr/local/share/fonts/nerd-fonts`.
- **No full system upgrade.** Arch runs `pacman -Syu` before installing
  anything, because it does not support partial upgrades. Fedora does, so the
  script only runs `dnf install`.
- **Not packaged, so not installed:** `nwg-look` and `nwg-displays`
  (`lucent-config` covers displays), and `starship`, which nothing here uses.
  Anything no enabled repository offers on this machine, such as Steam away
  from Asahi or the Intel iHD driver without RPM Fusion, is reported and
  skipped.
- **NVIDIA and Broadcom `wl`** drivers live in RPM Fusion. The script says so
  rather than enabling a third-party repository for you.

On Apple silicon the GPU is recognised from its kernel driver (`asahi`) rather
than a PCI ID, and needs no environment variables: Mesa's asahi and Honeykrisp
drivers are picked up on their own.

## On Ubuntu

Ubuntu 26.04 LTS or newer, any edition, amd64. arm64 needs a repository of your
own with Hyprland 0.55 or newer, because the PPA below does not build for it;
without one the script stops and says so. The Ubuntu-based
distributions work too — Linux Mint, Pop!_OS, Zorin, elementary — as long as
26.04 or newer is the archive underneath, which is read from `UBUNTU_CODENAME`
rather than the derivative's own version number.

```bash
sudo apt install git
git clone https://github.com/paulbeavers/lucent.git ~/lucent
cd ~/lucent
./install.sh
```

**26.04 is the floor, and not an arbitrary one.** The config is Lua, which
needs Hyprland 0.55 or newer, and the PPA below only reaches 0.54.3 on 24.04.
24.04 also has no `swayosd`, which is the only thing bound to the volume and
brightness keys, so that desktop would come up with those keys silently dead.
An older release is refused with that explanation rather than half-installed.

What differs from Arch:

- **Hyprland comes from a PPA.** Ubuntu's own is 0.53, too old to read the Lua
  config. If a Hyprland 0.55 or newer is already installed, or an enabled
  repository already offers one, that is what gets used; only when nothing does
  is
  [`ppa:cppiber/hyprland`](https://launchpad.net/~cppiber/+archive/ubuntu/hyprland)
  enabled. It supplies `hyprland` itself plus `hyprlock`, `hypridle`,
  `hyprpicker`, `hyprsunset`, `hyprpolkitagent`, `hyprland-guiutils` and
  `xdg-desktop-portal-hyprland`. A Hyprland from universe is replaced, not
  upgraded in place, because the PPA's packages collide with its files. Everything
  else — `uwsm`, `swaybg`, `swayosd`, `swappy`, `cliphist`, `nwg-look`,
  `nwg-displays`, `tuigreet` — is in Ubuntu's own archive on 26.04. The PPA builds
  for amd64 only, so on arm64 the script stops unless you have enabled a
  repository with Hyprland 0.55 or newer yourself.
- **Quickshell is built.** 26.04 does not package it, so the script builds
  Ubuntu's own package from the next release (with its crash reporter left out,
  because 26.04 lacks one library it needs), installs it as a normal `.deb` and
  removes the compilers afterwards. It takes several minutes, and the machine is
  kept from suspending meanwhile. If the build fails the script stops, and
  running it again retries.
- **universe is enabled if it is not already.** Most of the desktop lives
  there. On Ubuntu Desktop it is on by default; on a minimal image or some
  derivatives it is not, so it is checked rather than assumed.
- **Firefox comes from Mozilla, not Ubuntu.** Ubuntu's `firefox` package is a
  transitional stub that installs snapd and the Firefox snap. The script adds
  [Mozilla's APT repository](https://packages.mozilla.org/apt) and pins it, so
  you get a real `.deb` — the same browser Arch and Fedora install, and one
  that honours the `MOZ_ENABLE_WAYLAND=1` the config already sets. The pin
  matters: Ubuntu's stub carries a higher version number and apt would
  otherwise keep choosing it. On Ubuntu Desktop, which arrives with the snap,
  your Firefox profile is copied across and then the snap is removed; close
  Firefox first, or the script leaves it for the next run.
- **Your login screen stays.** Ubuntu Desktop already has GDM, which lists
  Hyprland's sessions by itself, so greetd is not installed. Pick
  **Hyprland (uwsm-managed)** from the session menu. `--login-manager`
  replaces it with greetd + tuigreet. Ubuntu's greetd runs as `_greetd`, not
  Fedora's `greetd`, and the script also sets
  `/etc/X11/default-display-manager` — Debian and Ubuntu arbitrate through
  that file as well as the systemd alias, and a display manager installed
  later reads it to decide whether to take the alias back.
- **Nerd Fonts are downloaded**, exactly as on Fedora: Ubuntu packages
  JetBrains Mono but not the Nerd Font patched build or the symbols, so they
  come from the same pinned release into `/usr/local/share/fonts/nerd-fonts`.
- **No full system upgrade**, for the same reason as Fedora: apt supports
  partial upgrades, so the script only runs `apt-get install`.
- **NVIDIA is left to `ubuntu-drivers`.** Ubuntu packages several driver
  branches and picking the wrong one costs you the graphical session, so the
  script prints `ubuntu-drivers devices` / `install` rather than guessing —
  including what Secure Boot needs.
- **Broadcom `wl` is handled**, unlike on Fedora: the same proprietary driver
  is packaged as `broadcom-sta-dkms` in `restricted`, so a card that needs it
  gets it, along with the blacklist that keeps the in-kernel drivers off it.
- **`--gaming` enables multiverse and the i386 architecture**, because Steam
  lives in multiverse and is a 32-bit package.
- **Ubuntu's session services are reined in.** Ubuntu's packages start
  `hypridle`, `mako` and others in every graphical session, which gave Hyprland
  a second copy of each and filled the GDM login screen with failures. The
  script masks the ones lucent starts itself or does not use, keeps the polkit
  agent to Hyprland sessions, and tells Apport to ignore the programs that
  abort when a session ends, so logging out no longer leaves crash dialogs for
  the next login.

## What it does not touch

The boot. On any of the three, `install.sh` leaves Plymouth, the initramfs and
the kernel command line as it found them — a desktop has no business rebuilding
them. The starch boot splash belongs to
[starch](https://github.com/paulbeavers/starch), which puts it on the machines
it installs.

## Re-running

The script is meant to be run again whenever you change something in
`config/`. On a second run it works out that packages and services are
already in place and becomes a fast config sync:

```
==> Assessing current state
    packages:  0 of 105 missing
    services:  0 pending
    ✓ system already provisioned — this run only refreshes configs

==> Syncing configuration files
    updated  hypr/theme.lua
    ✓ 0 added, 1 updated, 19 unchanged
```

It compares file by file, so:

- identical files are not touched at all. `hyprlock.conf` and wofi's
  `style.css` count as identical when they differ only by the colours, font
  and wallpaper your theme put there
- only files that actually changed are backed up, into
  `~/.config-backup-<timestamp>/` with their paths preserved
- files that exist only in `~/.config` are never deleted; configs an older
  lucent shipped and this one no longer does (the waybar bar and GTK dock) are
  moved into that backup directory rather than left behind
- **what lucent-config owns is left alone**: `monitors.lua` (a hand-tuned
  layout survives; `--redetect-monitors` rebuilds it), `keys.lua`, and your
  idle timeouts in `hypridle.conf`, which is installed only when it is missing
- root is only asked for when something needs it: an unchanged settings app,
  dconf default or lid setting is left alone
- `gpu.lua` and `keyboard.lua` follow the graphics card and the system's
  keyboard setting, until you edit one: the checksum in its header then no
  longer matches, and a run leaves it alone. Delete it to have it generated
  again

Use `--dry-run` to see what would change without writing anything.

## Options

| Flag | Effect |
| --- | --- |
| `--configs-only` | Never touch packages or services |
| `--packages-only` | Never touch dotfiles |
| `--force-packages` | Re-run the package and service steps even if complete |
| `--redetect-monitors` | Regenerate `monitors.lua` from connected displays |
| `--dry-run` | Show what would change; write nothing |
| `--aur` | Arch only. Also build `paru`, an AUR helper (off by default) |
| `--gaming` | Also install Steam, gamemode, mangohud; on Arch, multilib and 32-bit drivers too; on Ubuntu, multiverse and i386 |
| `--no-bluetooth` | Skip `bluez` / `blueman` |
| `--login-manager` | Install our login manager (SDDM on Arch, greetd on Fedora and Ubuntu) even if another one (GDM) is enabled, or the same one with a configuration of your own, which is otherwise kept. `--greetd` is the old name |
| `--no-login-manager` | No login manager — start Hyprland from a TTY. `--no-greetd` is the old name |

## Graphics drivers

The script reads the PCI vendor ID from `/sys/class/drm/card*/device/vendor`
(no `lspci` dependency) and installs the matching stack:

| Detected | 64-bit | 32-bit (gaming) |
| --- | --- | --- |
| AMD | `vulkan-radeon` | `lib32-vulkan-radeon` |
| Intel | `vulkan-intel`, `intel-media-driver` | `lib32-vulkan-intel` |
| Intel before Broadwell (2014), Cherry Trail, Braswell | `vulkan-intel`, `libva-intel-driver` | `lib32-vulkan-intel` |
| NVIDIA, Turing and newer | `nvidia-open-dkms`, `nvidia-utils`, `egl-wayland`, `libva-nvidia-driver`, kernel headers | `lib32-nvidia-utils` |
| NVIDIA, older | nothing: nouveau and Mesa | — |
| VM | `vulkan-virtio`, `vulkan-swrast` | — |
| Unknown | `vulkan-swrast` (software) | — |

That table is Arch. On Fedora and Ubuntu one package, `mesa-vulkan-drivers`,
carries every Mesa Vulkan driver, so the vendor adds little; Ubuntu also pulls
`va-driver-all` for VA-API rather than naming a per-vendor driver. ARM GPUs have no PCI ID and are
recognised by kernel driver instead: `asahi` (Apple silicon), and `panfrost`,
`panthor`, `msm`, `v3d` and the like (other SoCs). Display-only devices such
as `apple-drm` are not counted as GPUs.

Hybrid systems (Intel iGPU + NVIDIA dGPU) get both, plus a note in
`gpu.lua` about `AQ_DRM_DEVICES` for choosing the render GPU.

The matching environment variables are written to a generated
`~/.config/hypr/gpu.lua` — `AMD_VULKAN_ICD`/`radeonsi` for AMD, `iHD` or
`i965` for Intel, `__GLX_VENDOR_LIBRARY_NAME`/`NVD_BACKEND` for NVIDIA. Nothing
vendor-specific is hardcoded in the shipped configs.

> **NVIDIA caveat:** Arch's driver runs Turing and newer (RTX 20xx / GTX 16xx
> up), and installing it turns nouveau off. So a machine with any older NVIDIA
> card stays on nouveau, and the script names the AUR packages that have
> NVIDIA's legacy drivers. An NVIDIA driver you installed yourself is left
> alone. Early KMS is deliberately *not* configured automatically, since it can
> break resume-from-hibernation.

## In a virtual machine

**Native hardware is the target. A VM is best effort.** Hyprland needs a
working GPU more than most desktops do, and its display backend does not
hand the hypervisor a cursor the way GNOME does — so a VM that runs GNOME
perfectly can come up with two pointers, or with programs that cannot draw.

What has been worked through:

- **On a Mac: Parallels, VMware Fusion and UTM.** lucent switches Hyprland to
  the legacy DRM path and its own cursor, so the Mac's pointer stays hidden.
  Confirmed on Parallels, on Fusion and on UTM's QEMU backend; UTM with
  Apple's Virtualization framework is handled the same way but untested. On
  UTM windows get square corners, because the rounded ones came out black. On
  VMware the bar, the dock and lucent-config draw on the CPU, because Hyprland
  refuses their GPU buffers there.
- **QEMU on a Linux host** needs a virtio-gpu display with GL (virgl) on.
  `-vga std` gives no usable OpenGL at all.

In a VM on a Mac the keys start with Option rather than Command, because the
Mac keeps Command for itself — see [Keys](#keys). VMware Workstation on a
Windows or Linux host cannot be told apart from Fusion, so it starts with
Option too; lucent-config's Input page switches it back.

## What it installs

| Role | Package |
| --- | --- |
| Compositor | `hyprland` (launched through `uwsm`) |
| Login | `sddm`, with a lucent theme and Hyprland drawing it (greetd + tuigreet on Fedora and Ubuntu) |
| Bar and dock | `lucent-shell`, lucent's own, drawn by `quickshell`; `SUPER + D` hides the dock |
| Launcher | `wofi` |
| Notifications | `mako` |
| Terminal | `foot` |
| Browser | `firefox` |
| Editors | `neovim`, `vim` |
| Files | `thunar` + `gvfs` + `udiskie` |
| Lock / idle / wallpaper | `hyprlock`, `hypridle`, `swaybg` |
| Audio | PipeWire + WirePlumber |
| GPU | Mesa + the driver for your detected card (see above) |
| Screenshots | `grim` + `slurp` + `swappy` |
| Clipboard | `wl-clipboard` + `cliphist` |
| OSD | `swayosd` (volume / brightness popups) |

## Layout

The Hyprland configuration is Lua. 0.55 deprecated the hyprlang `.conf`
format and 0.57 removes it; the files that are still `.conf` below belong to
other programs, which have their own formats.

```
config/hypr/
  hyprland.lua     requires everything else, in order
  env.lua          environment variables
  theme.lua        gaps, borders, blur, animations
  input.lua        keyboard, mouse, touchpad, gestures
  keybinds.lua     every shortcut
  rules.lua        window / layer / workspace rules
  autostart.lua    what launches at login
  floatall.lua     floating workspaces (SUPER+SHIFT+V)
  minimize.lua     minimize to the dock (SUPER+M)
  programs.lua     which terminal, browser, editor and launcher to use
  themes/          the palettes SUPER+SHIFT+T switches between
  scripts/         theme, wallpaper, power menu, cheatsheet, clipboard,
                   layout toggle, keyboard backlight, dock

  hyprlock.conf    lock screen        (hyprlock's own format)

defaults/hypr/
  hypridle.conf    idle timeouts      (hypridle's own format), installed only
                   when missing: lucent-config's Idle page owns it after that

generated, never shipped:
  monitors.lua     written at install time from your connected displays
  gpu.lua          written from the card that was detected
  keyboard.lua     written at install time from the system's keyboard layout
  keys.lua         the modifier: written by lucent-config, or at install time
                   in a VM on a Mac
  colors.lua       written by scripts/theme.sh from the active palette
  opacity.lua      window opacity: written by lucent-config's Look page
  settings.lua     written by lucent-config; loaded last, so it wins

install.sh         the options, and the order things happen in
lib/               the steps it runs, and each distribution's package lists
tests/run          the tests; none of them changes this machine
```

Hyprland reloads on save — no restart needed. Check a change with
`hyprctl configerrors`, or before logging in with
`Hyprland --verify-config`.

## Keys

`SUPER + /` shows a live cheatsheet in wofi, read straight from the running
compositor via `hyprctl binds` — so it can never drift out of sync with
`keybinds.lua`. It groups submap binds separately, since those only work
inside that mode.

For a terminal dump instead of the popup:

```bash
~/.config/hypr/scripts/keybinds.sh --print
```

Or straight from Hyprland: `hyprctl binds` (raw), `hyprctl -j binds` (JSON).

**The modifier is configurable.** Every key below starts with `SUPER` —
Command on a Mac keyboard — and lucent-config's **Input → Primary modifier**
switches it to `Alt`/`Option`. That is the setting to reach for when running
this in a VM on a Mac, where the host keeps Command for itself and a desktop
whose every shortcut begins with it is unusable. On Parallels the
installer starts you on `Option` already, since otherwise `SUPER + I` — the
way into that setting — could never be pressed.

Both modifiers move, and where the *secondary* goes is the part that matters.
Eleven binds use both at once (`SUPER + ALT + H`) or `ALT` alone (`ALT + Tab`),
so pointing the primary at Alt and leaving the secondary alone would collapse
`SUPER + ALT + H` into `ALT + H` — already Focus left — eleven collisions
Hyprland reports none of.

The obvious fix is to hand the secondary to Super, and that is wrong for the
one situation this setting exists for: Super is Command, and macOS keeps
`Command + Tab` and friends for itself, so thirteen binds would read as bound
and never fire. Silent, and worse than a collision. **With Alt leading the
secondary is Control instead** — no bind in that layout needs Command at all,
which is checked rather than assumed. The three binds that use the secondary
alone take the primary too, since `Ctrl + Tab` and `Ctrl + [` belong to the
applications running under the compositor.

Read `SUPER` as "the primary modifier" throughout the table below.

The cheatsheet decodes each bind's modmask from the compositor, so it relabels
itself and needs no telling. `tools/keymap-dump.lua` prints the whole keymap
for either layout and exits non-zero on a collision:

```bash
diff <(luajit tools/keymap-dump.lua config/hypr SUPER) \
     <(luajit tools/keymap-dump.lua config/hypr ALT)
```

One consequence worth knowing: the two scrolling-layout binds for
consume/expel column and fit-into-view sit on `X` and `F` rather than `C` and
`V`, because with Control as the secondary those would collide with Centre
window and Toggle floating. They are on the same keys in both layouts, so the
keymap keeps one shape.

| Key | Action |
| --- | --- |
| `SUPER + Return` | Terminal |
| `SUPER + D` | Show / hide the dock |
| `SUPER + SHIFT + D` | App launcher |
| `SUPER + E` | File manager |
| `SUPER + B` | Browser (firefox) |
| `SUPER + N` | Editor (nvim in the terminal) |
| `SUPER + Q` | Close window |
| `SUPER + F` | Fullscreen |
| `SUPER + CTRL + V` | Toggle floating |
| `SUPER + SHIFT + V` | Float this workspace, new windows too (toggle) |
| `SUPER + M` | Minimize window (to the dock) |
| `SUPER + CTRL + M` | Bring back the last minimized window |
| `SUPER + CTRL + C` | Centre window |
| `SUPER + C` / `SUPER + V` | Copy / paste (Mac-style) |
| `SUPER + 1..0` | Switch workspace |
| `SUPER + SHIFT + 1..0` | Move window to workspace |
| `SUPER + Tab` / `SUPER + SHIFT + Tab` | Next / previous workspace (wraps) |
| `SUPER + T` | Toggle dwindle ⇄ scrolling layout |
| `SUPER + -` / `SUPER + =` | Scrolling: narrower / wider column |
| `SUPER + S` | Scratchpad |
| `SUPER + R` | Resize mode (`hjkl`, Escape to exit) |
| `SUPER + X` | Clipboard history |
| `SUPER + SHIFT + S` | Screenshot region → annotate |
| `SUPER + I` | Settings (lucent-config) |
| `SUPER + Escape` | Lock |
| `SUPER + SHIFT + E` | Power menu |
| `SUPER + SHIFT + M` | Exit Hyprland |

## Notes

- **Config syntax targets Hyprland 0.56+.** The window-rule syntax changed in
  0.56 (`windowrulev2` is now a hard error) and gestures changed in 0.51.
  `rules.lua` and `input.lua` use the current forms.
- **Displays start in their own preferred mode.** Some monitors prefer 60Hz and
  can do more: lucent-config's Displays page picks another mode.
- **Default scale is 4/3** (`DEFAULT_SCALE` at the top of `install.sh`). A scale
  is only applied where `RESOLUTION / SCALE` is a whole number, which Hyprland
  requires; on a display it does not divide (1366x768, 1600x900) the script
  falls back to scale 1 for that monitor and says so.
- **The wallpaper is generated, not downloaded.** `wallpapers/` holds two
  designs built around the same mark as the boot splash, with the scripts that
  produced them. *Starch Orbit*, the default, is a cartoon space scene in the
  Neon Blue colours with the mark as a neon mountain on a moon, drawn by
  `neon-scenes.py` at 3840x2160, 5120x2880 and 5120x2160. The starch lattice,
  from `make-wallpaper.sh`, is the quieter one, at 3840x2160 and 5120x2160.
  `install.sh` copies them all into `~/Pictures/wallpapers` and picks a render
  by the panel: the wide one, laid out for the extra width rather than
  stretched, on an ultrawide; the 5K one on a 16:9 panel wider than 4K. The
  `DEFAULT_WALLPAPER` at the top of `install.sh` names the design, not a file.
  There is a light lattice too, `starch-lattice-light`, for light themes:
  while the wallpaper is either lattice, switching between a dark and a
  light theme swaps it for its twin. A wallpaper you picked yourself is
  left alone.
- **The bar and the dock are one program.** `config/lucent-shell/`, drawn by
  Quickshell: the workspaces, the clock with a calendar, the tray and the
  status modules, and the dock. Quickshell is required: Arch and Fedora 44
  package it, and on Ubuntu 26.04, which does not, `install.sh` builds it.
- **A dock, on by default**, along the bottom: one icon per app, pinned apps first, dots for open windows, and the
  app launcher. Click opens the app or focuses it, and clicking again cycles
  its windows; middle-click opens a new window; right-click lists its
  windows and offers New window, Pin / Unpin and Close. Windows tile clear of
  it, and it follows the theme. `SUPER + D` hides it and the choice is
  remembered: hidden, it gives its space back, and
  `~/.config/lucent/dock-hidden` keeps it hidden at the next login. The pins are `~/.config/lucent/dock-pinned`, one desktop file
  ID per line. lucent's own because the packaged docks draw blurred icons on
  a scaled panel.
- **More from the dock.** Drag a pinned app to reorder, up off the dock to
  unpin, or drag a running app in among the pins to pin it there. An app started from the dock pulses until its window
  appears. `SUPER + M` minimizes a window: it waits after the separator,
  and a click brings it back to the workspace you are on (`SUPER + CTRL + M`
  brings back the last one). Apps' own minimize buttons do nothing, because
  Hyprland ignores them.
- **Which apps, and auto-hide.** The Dock page can list only the apps with a
  window on the workspace in front of you (pinned ones and minimized windows
  show either way), and can hide the dock until the pointer reaches the
  edge, giving windows its space; in panel style the whole panel hides.
  `dock.sh --scope workspace` and `dock.sh --autohide on` from a terminal;
  `~/.config/lucent/dock-scope` and `dock-autohide` record them.
- **Dock or panel.** lucent-config's Dock page picks whether the dock shows
  at login and its style. *Dock*, the default, keeps the bar along the top
  and floats the dock, centred, at the bottom. *Panel* is one strip across
  the bottom instead: workspaces on the left with the dock right after them,
  the tray, status and date and time on the right, and the top bar goes away.
  Every module is the same one the top bar has. `dock.sh --mode panel` or
  `--mode dock` switches from a terminal.
- **Workspace overview.** `SUPER + O` shows every workspace as a tile with
  a preview of its windows, over the dimmed desktop. The arrow keys or Tab
  choose one, Enter or a click goes there, and a number key goes straight to
  that workspace. It is part
  of lucent-shell, built on Hyprland's IPC and screen capture, not a
  Hyprland plugin, so a Hyprland update does not break it.
- **System overview.** `SUPER + A`, or a click on the bar's CPU, memory or
  temperature figure, dims the desktop the same way and shows the machine at a glance:
  fastfetch's facts on the left; CPU (with its temperature, where there is a
  sensor), memory and network graphs, the busiest processes as `top` lists
  them, and disk space on the right. Under
  the facts, Health says what needs attention: failed services, a reboot
  after a kernel upgrade, programs killed for lack of memory, an unsynced
  clock, and on Arch, config files to merge and updates waiting. Escape or a
  click outside closes it.
- **Bottom or top.** The same page puts the dock, or the panel, at the
  bottom or the top of the screen. `dock.sh --position top` from a terminal;
  `~/.config/lucent/dock-position` records it.
- **Themes.** `SUPER + SHIFT + T`, or the Look page in lucent-config,
  switches between the palettes in `hypr/themes/`, and everything follows at
  once: the bar, the dock, notifications, the launcher, the lock screen, GTK
  apps and open terminals. A theme is colour roles, and may also name a
  `font`, a `mono` font and `icons`. *Adwaita Light* uses all three for
  GNOME's default look — libadwaita's light colours and blue accent, Adwaita
  Sans and Adwaita Mono, Adwaita icons. Open terminals change colour but keep
  their font until reopened. A first install starts in Neon Blue
  (`DEFAULT_THEME` in `install.sh`): near-black, with the terminal's text, the
  window borders and the highlights in bright electric blue. The login screen
  wears the same colours.
- **Floating workspaces.** Each workspace tiles or floats on its own.
  `SUPER + SHIFT + V` floats every window on the workspace in front of you,
  and every one that opens there or is moved there, for a stacking desktop
  beside tiled ones; pressed again, it tiles them. A window moved to a tiled
  workspace tiles. Windows a rule floats (dialogs, pavucontrol) stay floating.
  Hyprland draws no title bars, so a floating window moves with
  `SUPER + left-drag` and resizes with `SUPER + right-drag` or by its border.
  `floatall.lua` explains the tag it uses to tell them apart; the choice
  survives a reload and a login through `~/.config/lucent/float-workspaces`.
  lucent-config's Windows page has a switch for each workspace.
- **Two tiling layouts.** `theme.lua` sets `general:layout` (dwindle by
  default) and `SUPER + T` flips the running session between dwindle and
  Hyprland's built-in scrolling layout — a PaperWM-style tape of columns.
  Scrolling needs no plugin as of 0.56. The toggle is a runtime
  `hyprctl keyword`, so `hyprctl reload` or a new session returns to the
  `theme.lua` default; change that line to start in scrolling instead.
  `SUPER + ALT + ...` binds drive the tape and do nothing under dwindle.
- **`lucent-config` is the settings app.** `SUPER + I`, or "Settings" in the
  launcher. It also opens on its welcome page at first login, and that page
  has a switch to stop it doing so. It covers display scale, resolution and
  refresh; the idle timeouts and the lid; keyboard, mouse speed, touchpad and
  the modifier key; floating every window; theme, wallpaper, window opacity,
  cursor and font;
  and the dock. Two
  things worth knowing about it. It never edits a hand-written config: it owns
  `monitors.lua`, `hypridle.conf`, `settings.lua`, `keys.lua` and
  `opacity.lua` outright and
  rewrites them whole, keeping the previous version as `.bak`, and
  `settings.lua` is loaded last by `hyprland.lua` so it overrides `input.lua`
  without either file having to know about the other — delete it to go back to
  the defaults. `keys.lua` is the one exception to that ordering: it holds the
  modifier, and `keybinds.lua` reads it before it binds anything, which is why
  it is a file of its own rather than another entry in `settings.lua`. And the scale
  menu offers only scales that are legal for the mode: Hyprland accepts any
  number and then silently snaps to one that divides the resolution into whole
  pixels, so a config can say 1.5 while the session runs at 1.6.
- **`hyprctl dispatch` speaks Lua here, and that breaks other people's tools.**
  With a Lua config Hyprland evaluates everything after `dispatch` as Lua, so
  `hyprctl dispatch workspace 3` is a syntax error, not a workspace switch —
  and a failed dispatch is silent. Every call in this repo uses the Lua form
  (`hyprctl dispatch 'hl.dsp.focus({ workspace = 3 })'`); `hyprctl repl` will
  show you what is available under `hl.dsp`. The catch is third-party programs
  that send the old strings and cannot be told otherwise; Waybar's
  `hyprland/workspaces` is one. lucent-shell sends Lua itself. Anything else
  you add that "does nothing when clicked" is worth checking here first.
- **Mac-style copy and paste.** `SUPER + C` and `SUPER + V` are bound to
  `clipboard.sh`, which looks at the focused window's class and forwards the
  shortcut that application actually understands: `Ctrl+Shift+C/V` in a
  terminal, where `Ctrl+C` is SIGINT, and `Ctrl+C/V` everywhere else. Hyprland
  grabs the keys before the app sees them, so the forwarding is what makes it
  work at all. The window actions that used to sit on those keys moved to
  `SUPER + CTRL + C` and `SUPER + CTRL + V`. A terminal launched with a custom
  `--class` will not be recognised; add it to `TERMINALS` in the script.
- **`monitors.lua` is generated**, not shipped, so the layout matches the
  machine you install on. Re-run the installer after changing monitors, or use
  `nwg-displays` for a GUI.
- **Not every window-rule effect is a boolean.** `idle_inhibit` takes a mode
  (`none| always | focus | fullscreen`), `opacity` takes 1-2 floats, and
  `size`/`move` take a vec2. Writing `idle_inhibit true` is a parse error.
- **Check for mistakes** after editing with `hyprctl configerrors`.
- **Locked out?** `Ctrl + Alt + F2` gets you a TTY.
