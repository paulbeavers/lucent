"""The window: a sidebar, a stack of pages, and a footer with Apply.

Changes are staged until Apply, because a mis-click on display scale can leave
a screen too hard to read to undo it.
"""

import threading
from typing import Callable, NamedTuple

import gi

gi.require_version("Gtk", "4.0")
gi.require_version("Gdk", "4.0")
from gi.repository import Gdk, Gio, GLib, Gtk, Pango  # noqa: E402

from . import hypr, state, theme  # noqa: E402
from .pages import welcome as welcome_page  # noqa: E402
from .pages import display as display_page  # noqa: E402
from .pages import idle as idle_page  # noqa: E402
from .pages import input as input_page  # noqa: E402
from .pages import look as look_page  # noqa: E402
from .pages import windows as windows_page  # noqa: E402
from .pages import dock as dock_page  # noqa: E402
from .pages import about as about_page  # noqa: E402

APP_ID = "dev.lucent.config"

# icon, label, module
SECTIONS = [
    ("\U000f02d1", "Welcome", welcome_page),
    ("\U000f0369", "Display", display_page),
    ("\U000f04b2", "Idle", idle_page),
    ("\U000f030c", "Input", input_page),
    ("\U000f05b2", "Windows", windows_page),
    ("\U000f03d8", "Look", look_page),
    ("\U000f10a9", "Dock", dock_page),
    ("\U000f02fc", "About", about_page),
]


class Step(NamedTuple):
    """A staged change. `apply` runs on a worker thread, so it must not touch a
    widget; `done` runs on the main one once the change is made."""

    apply: Callable[[], None]
    description: str
    done: Callable[[], None] | None


class Window(Gtk.ApplicationWindow):
    def __init__(self, app, start_page=None):
        super().__init__(application=app, title="lucent-config")
        self.start_page = start_page

        # Hyprland draws the border and the rounding; the title bar is below.
        self.set_decorated(False)
        self.set_default_size(880, 620)

        shell = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        shell.add_css_class("sc-shell")
        self.set_child(shell)

        shell.append(self._titlebar())

        body = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL)
        body.set_vexpand(True)
        shell.append(body)

        self.stack = Gtk.Stack()
        self.stack.set_transition_type(Gtk.StackTransitionType.CROSSFADE)
        self.stack.set_transition_duration(120)
        self.stack.set_hexpand(True)

        body.append(self._sidebar())

        pane = self._scrolled(self.stack)
        pane.add_css_class("sc-content-pane")
        body.append(pane)

        self.footer = self._footer()
        shell.append(self.footer)

        self._pending = {}
        self._applying = False
        self._closing = False
        self.connect("close-request", self._on_close)
        self._refresh_footer()

    # ── chrome ───────────────────────────────────────────────────────────────
    def _titlebar(self):
        bar = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=8)
        bar.add_css_class("sc-titlebar")

        name = Gtk.Label(label="lucent")
        name.add_css_class("sc-app-title")

        accent = Gtk.Label(label="config")
        accent.add_css_class("sc-app-title-accent")

        bar.append(name)
        bar.append(accent)

        spacer = Gtk.Box()
        spacer.set_hexpand(True)
        bar.append(spacer)

        close = Gtk.Button(label="✕")
        close.add_css_class("sc-window-close")
        close.connect("clicked", lambda _b: self.close())
        bar.append(close)

        handle = Gtk.WindowHandle()
        handle.set_child(bar)
        return handle

    def _sidebar(self):
        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        box.add_css_class("sc-sidebar")

        self.nav = Gtk.ListBox()
        self.nav.set_selection_mode(Gtk.SelectionMode.SINGLE)
        self.nav.connect("row-selected", self._on_nav)

        for icon, label, module in SECTIONS:
            row = Gtk.ListBoxRow()
            line = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=10)
            glyph = Gtk.Label(label=icon)
            glyph.add_css_class("sc-nav-icon")
            line.append(glyph)
            line.append(Gtk.Label(label=label, xalign=0.0))
            row.set_child(line)
            row.page_name = label
            self.nav.append(row)

            self.stack.add_named(self._scrolled(module.build(self)), label)

        box.append(self.nav)
        start = 0
        for i, (_icon, label, _module) in enumerate(SECTIONS):
            if label == self.start_page:
                start = i
                break
        self.nav.select_row(self.nav.get_row_at_index(start))
        return box

    @staticmethod
    def _scrolled(child):
        sw = Gtk.ScrolledWindow()
        sw.set_policy(Gtk.PolicyType.NEVER, Gtk.PolicyType.AUTOMATIC)
        sw.set_child(child)
        sw.set_hexpand(True)
        return sw

    def _footer(self):
        bar = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=10)
        bar.add_css_class("sc-footer")

        self.status = Gtk.Label(xalign=0.0)
        self.status.add_css_class("sc-footer-note")
        self.status.set_hexpand(True)
        self.status.set_wrap(True)
        self.status.set_lines(3)
        self.status.set_ellipsize(Pango.EllipsizeMode.END)
        bar.append(self.status)

        self.revert_btn = Gtk.Button(label="Revert")
        self.revert_btn.connect("clicked", lambda _b: self.revert())
        bar.append(self.revert_btn)

        self.apply_btn = Gtk.Button(label="Apply")
        self.apply_btn.add_css_class("sc-accent")
        self.apply_btn.connect("clicked", lambda _b: self.apply())
        bar.append(self.apply_btn)

        return bar

    # ── staged changes ───────────────────────────────────────────────────────
    def stage(self, key, apply, description, done=None):
        """Add a change, in place of an earlier one to the same setting."""
        self._pending[key] = Step(apply, description, done)
        self._refresh_footer()

    def unstage(self, key):
        if self._pending.pop(key, None):
            self._refresh_footer()

    def revert(self):
        self._pending.clear()
        self._reload_pages()
        self._refresh_footer()
        self._say("Reverted.")

    def apply(self):
        # On a thread, because the lid setting waits for a password and a
        # theme takes seconds. The pages are locked until it is done, so the
        # steps can read what the controls were set to.
        self._applying = True
        self._refresh_footer()
        threading.Thread(target=self._work, args=(dict(self._pending),)).start()

    def _work(self, steps):
        outcome = []
        for key, step in steps.items():
            error = None
            try:
                step.apply()
            except Exception as exc:  # one failure must not stop the rest
                error = exc
            outcome.append((key, step, error))
        GLib.idle_add(self._finish, outcome)

    def _finish(self, outcome):
        self._applying = False
        if self._closing:
            self.destroy()
            return
        errors = []
        for key, step, error in outcome:
            if error:
                errors.append(f"{step.description}: {error}")
            # A failed change stays staged. With a config error it was made.
            if error is None or isinstance(error, hypr.ConfigError):
                if self._pending.get(key) is step:
                    del self._pending[key]
                if step.done:
                    step.done()
        self._refresh_footer()
        if errors:
            self._say(" · ".join(errors), warn=True)
        else:
            self._say("Applied.")

    def _on_close(self, _window):
        # Hidden rather than closed while applying: the application would
        # leave the main loop and stop answering the Settings key.
        if not self._applying:
            return False
        self._closing = True
        self.set_visible(False)
        return True

    def reopen(self):
        self._closing = False
        self.present()

    def _reload_pages(self):
        for _icon, label, module in SECTIONS:
            page = self.stack.get_child_by_name(label)
            if page is not None:
                self.stack.remove(page)
            self.stack.add_named(self._scrolled(module.build(self)), label)
        row = self.nav.get_selected_row()
        if row is not None:
            self.stack.set_visible_child_name(row.page_name)

    def _refresh_footer(self):
        n = len(self._pending)
        self.stack.set_sensitive(not self._applying)
        self.apply_btn.set_sensitive(n > 0 and not self._applying)
        self.revert_btn.set_sensitive(n > 0 and not self._applying)
        if self._applying:
            self._say("Applying…")
        elif n:
            what = next(iter(self._pending.values())).description if n == 1 else f"{n} changes"
            self._say(f"{what} — not applied yet")
        else:
            self._say("")

    def _say(self, text, warn=False):
        self.status.set_text(text)
        self.status.set_tooltip_text(text if warn else None)
        if warn:
            self.status.add_css_class("sc-warn")
        else:
            self.status.remove_css_class("sc-warn")

    # ── nav ──────────────────────────────────────────────────────────────────
    def _on_nav(self, _listbox, row):
        if row is not None:
            self.stack.set_visible_child_name(row.page_name)


class Application(Gtk.Application):
    def __init__(self):
        super().__init__(application_id=APP_ID, flags=Gio.ApplicationFlags.FLAGS_NONE)
        self._theme = None
        self.start_page = None

    def _sync_theme_class(self):
        """Light and dark palettes need different alphas; the class picks."""
        for win in self.get_windows():
            if self._theme and self._theme.light:
                win.add_css_class("sc-light")
            else:
                win.remove_css_class("sc-light")

    def do_activate(self):
        if self._theme is None:
            self._theme = theme.Theme(Gdk.Display.get_default())
            self._theme.on_change = self._sync_theme_class
        # Not active_window, which a hidden window may not be.
        windows = self.get_windows()
        win = windows[0] if windows else Window(self, self.start_page)
        self._sync_theme_class()
        win.reopen()


def main(argv):
    """--welcome is how the desktop starts this at login. It opens the welcome
    page, or nothing if that page's switch is off."""
    at_login = "--welcome" in argv
    if at_login and not state.get("show_at_login"):
        return 0

    app = Application()
    if at_login:
        app.start_page = "Welcome"
    # GTK refuses to start on arguments it does not know.
    return app.run([argv[0]])
