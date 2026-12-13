"""Look — theme, wallpaper, window opacity, cursor and font size.

Themes and wallpapers are theme.sh's and wallpaper.sh's work; this page runs them.
"""

import subprocess

from gi.repository import Gtk

from .. import generate, hypr, paths, proc, readback
from ..widgets import Page, Row, button, dropdown, percent_slider

CURSOR_SIZES = [16, 20, 24, 32, 40, 48, 64]
FONT_SIZES = [9, 10, 11, 12, 13, 14, 16]
DEFAULT_FONT = "Noto Sans 11"

# The least the sliders offer, in percent. Below this a window is hard to find.
LOWEST_OPACITY = 30

INTERFACE = "org.gnome.desktop.interface"


def _gsettings(key, default):
    try:
        return proc.run(["gsettings", "get", INTERFACE, key]).strip().strip("'") or default
    except proc.Failed:
        return default


def _set_gsettings(key, value):
    proc.run(["gsettings", "set", INTERFACE, key, str(value)])


def _themes():
    """(slug, display name) for every installed theme."""
    try:
        listed = proc.run([paths.THEME_SH, "--list"])
    except proc.Failed:
        return []
    return [tuple(line.split("\t", 1)) for line in listed.splitlines()]


def _active(path):
    """What theme.sh or wallpaper.sh recorded as in use."""
    try:
        return path.read_text().strip()
    except OSError:
        return ""


def build(window):
    page = Page("Look", "Theme, wallpaper and the size of things.")
    state = _LookState(window)

    themes = _themes()
    if themes:
        card = page.section("Theme")
        card.add(Row("Colour theme", state.theme_control(themes),
                     "Applies everywhere at once — the bar, the terminal, "
                     "notifications, the launcher, the lock screen and this "
                     "window."))
    else:
        page.note(f"No themes found. Expected {paths.THEME_SH} to answer --list.")

    card = page.section("Wallpaper")
    wallpaper = _active(paths.ACTIVE_WALLPAPER)
    current = Gtk.Label(label=wallpaper.rsplit("/", 1)[-1] or "—")
    current.add_css_class("sc-dim")
    card.add(Row("Current", current, wallpaper or "Nothing recorded yet."))
    card.add(Row("Choose", button("Pick a wallpaper…", _wallpaper),
                 f"Opens the same picker as {readback.modifier()}+W."))
    card.add(Row("Random", button("Surprise me", lambda: _wallpaper("--random"))))

    if state.read_opacity():
        card = page.section("Window opacity")
        card.add(Row("Active window", state.opacity_control("active"),
                     "The window you are working in. 100% is solid."))
        card.add(Row("Inactive windows", state.opacity_control("inactive"),
                     "Every other window."))
        card.add(Row("Use the theme's own",
                     button("Reset", state.reset_opacity),
                     "Goes back to what the theme sets, where the terminal and "
                     "the file manager have values of their own."))
        page.note("What you choose here is kept when the theme changes and "
                  "when lucent is updated. Videos, images and this window are "
                  "always solid.")
    else:
        page.note("No compositor answered, so window opacity is not shown.")

    card = page.section("Size")
    card.add(Row("Cursor size", state.cursor_control(),
                 "Sets the size GTK applications use. The desktop's own "
                 "pointer changes too, but only until Hyprland next reloads "
                 "or you log in again, which put it back to the session's "
                 "size (24)."))
    card.add(Row("Interface font size", state.font_control(),
                 "Applies to GTK applications. Display scale is on the "
                 "Display page and moves everything, not just text."))

    page.note(
        "Theme and size changes are applied when you press Apply. The "
        "wallpaper buttons act immediately, because the picker is a window of "
        "its own."
    )
    return page


class _LookState:
    def __init__(self, window):
        self.window = window
        self.opacity = {}           # what the compositor is using, in percent
        self.opacity_touched = {}   # what has been moved and not applied
        self.opacity_sliders = {}
        self.syncing = False

    def _menu(self, key, options, label, read, apply, describe, done=None):
        """A dropdown that stages `apply(option)` unless it is already in use."""
        def choose(index):
            option = options[index]
            if option == read():
                self.window.unstage(key)
            else:
                self.window.stage(key, lambda: apply(option), describe(option), done)

        return dropdown([label(option) for option in options],
                        options.index(read()), choose)

    # ── theme ────────────────────────────────────────────────────────────────
    def theme_control(self, themes):
        names = dict(themes)
        active = _active(paths.ACTIVE_THEME)
        if active not in names:
            names = {active: "—", **names}
        return self._menu(
            "look:theme", list(names), names.get,
            read=lambda: _active(paths.ACTIVE_THEME),
            apply=lambda slug: proc.run([paths.THEME_SH, "--set", slug], timeout=60),
            describe=lambda slug: f"theme → {names[slug]}",
            # Light and dark themes have opacities of their own.
            done=self._sync_opacity)

    # ── opacity ──────────────────────────────────────────────────────────────
    def read_opacity(self):
        """Ask the compositor, which knows the theme's values as well as ours."""
        for which in ("active", "inactive"):
            value = hypr.get_option(f"decoration:{which}_opacity")
            if value is None:
                return False
            self.opacity[which] = round(float(value) * 100)
        return True

    def opacity_control(self, which):
        slider = percent_slider(self.opacity[which], LOWEST_OPACITY,
                                lambda percent: self._set_opacity(which, percent))
        self.opacity_sliders[which] = slider
        return slider

    def _set_opacity(self, which, percent):
        if self.syncing:
            return
        self.opacity_touched[which] = percent
        self.window.stage("look:opacity", self._apply_opacity, "window opacity",
                          self._opacity_applied)

    def _apply_opacity(self):
        # A slider never moved stays out of the file, so it follows the theme.
        touched = {which: percent / 100 for which, percent in self.opacity_touched.items()}
        generate.write(paths.OPACITY_LUA,
                       generate.opacity_lua({**readback.opacity(), **touched}))
        hypr.reload()

    def _opacity_applied(self):
        self.opacity_touched.clear()
        self._sync_opacity()

    def reset_opacity(self):
        self.opacity_touched.clear()
        self._sync_opacity()
        if paths.OPACITY_LUA.exists():
            self.window.stage("look:opacity", self._apply_opacity_reset,
                              "window opacity → the theme's own", self._opacity_applied)
        else:
            self.window.unstage("look:opacity")

    def _apply_opacity_reset(self):
        paths.OPACITY_LUA.unlink(missing_ok=True)
        hypr.reload()

    def _sync_opacity(self):
        """Move the sliders to what is in use, leaving any not yet applied."""
        if not self.read_opacity():
            return
        self.syncing = True
        for which, slider in self.opacity_sliders.items():
            if which not in self.opacity_touched:
                slider.set_value(self.opacity[which])
        self.syncing = False

    # ── sizes ────────────────────────────────────────────────────────────────
    def cursor_control(self):
        def read():
            return int(_gsettings("cursor-size", "24"))

        return self._menu(
            "look:cursor", sorted({*CURSOR_SIZES, read()}), lambda size: f"{size} px",
            read, _apply_cursor, lambda size: f"cursor → {size}px")

    def font_control(self):
        def read():
            return _split_font(_gsettings("font-name", DEFAULT_FONT))[1]

        return self._menu(
            "look:font", sorted({*FONT_SIZES, read()}), lambda size: f"{size:g} pt",
            read, _apply_font, lambda size: f"font → {size:g}pt")


def _apply_cursor(size):
    _set_gsettings("cursor-size", size)
    # For this session only: autostart.lua puts the size from env.lua back on
    # every reload, and settings.lua loads too late to change that.
    hypr.set_cursor(_gsettings("cursor-theme", "Adwaita"), size)


def _apply_font(size):
    # The family is the theme's, so it is read now: a theme applied in the same
    # batch may have just changed it.
    family, _size = _split_font(_gsettings("font-name", DEFAULT_FONT))
    _set_gsettings("font-name", f"{family} {size:g}")


def _split_font(name: str):
    """"Noto Sans 10.5" -> ("Noto Sans", 10.5). A font with no size has 11."""
    family, _, size = name.rpartition(" ")
    try:
        return family, float(size)
    except ValueError:
        return name, 11.0


def _wallpaper(*args):
    """wallpaper.sh, not waited for: its picker stays open until a choice is made."""
    try:
        subprocess.Popen([paths.WALLPAPER_SH, *args], start_new_session=True,
                         stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    except OSError:
        pass  # wallpaper.sh is only there once lucent is installed
