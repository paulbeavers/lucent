"""Display — resolution, refresh rate and scale, per connected output."""

import os

from gi.repository import Gtk

from .. import generate, hypr, monitors, paths, scales
from ..widgets import Page, Row, dropdown


def build(window):
    page = Page("Display", "Resolution, refresh rate and scale for each screen.")

    outputs = [monitors.Output.read(m) for m in hypr.monitors()]
    if not outputs:
        page.note(
            "No compositor answered, so there is nothing to read. Start "
            "Hyprland and reopen lucent-config."
        )
        return page

    controls = []

    def restage():
        changes = {c.out.name: c.chosen() for c in controls if c.chosen() != c.applied}
        if not changes:
            window.unstage("display")
            return
        what = ", ".join(
            "{} → {}×{} at {}".format(name, *change.resolution, scales.label(change.scale))
            for name, change in changes.items())
        window.stage("display", lambda: _apply(changes), what, done=applied)

    def applied():
        for control in controls:
            control.applied = control.chosen()

    for out in outputs:
        title = f"{out.name} — {out.description}" if out.description else out.name
        card = page.section(title)
        if out.disabled:
            card.add(Row("Turned off", None,
                         "nwg-displays can turn it back on."))
        else:
            controls.append(_Controls(out, card, restage))

    page.note(
        "Applying changes the mode, scale and position of these screens in "
        "hypr/monitors.lua and reloads Hyprland. Screens that sit side by "
        "side or above each other are kept touching. Everything else in that "
        "file stays, including screens that are not connected now."
    )
    return page


class _Controls:
    """The three menus for one output. They depend on each other: a resolution
    has its own refresh rates and its own legal scales."""

    def __init__(self, out, card, on_change):
        self.out = out
        self.on_change = on_change
        self.resolution = out.resolution
        self.refresh = out.refresh
        self.scale = out.scale
        self.applied = self.chosen()

        self.resolutions = sorted(
            out.modes, key=lambda size: (size[0] * size[1], size), reverse=True)
        card.add(Row("Resolution", dropdown(
            [f"{w} × {h}" for w, h in self.resolutions],
            self.resolutions.index(self.resolution), self._on_resolution)))
        self.rate_row = card.add(Row("Refresh rate", self._rate_menu()))
        self.scale_row = card.add(Row(
            "Scale", self._scale_menu(),
            "Only scales that divide the resolution into whole pixels."))

    def chosen(self):
        return monitors.Change(self.resolution, self.refresh, self.scale)

    def _rate_menu(self):
        rates = self.out.modes[self.resolution]

        def choose(index):
            self.refresh = rates[index]
            self.on_change()

        return dropdown([f"{rate:g} Hz" for rate in rates],
                        rates.index(self.refresh), choose)

    def _scale_menu(self):
        options = scales.menu(*self.resolution, self.scale)

        def choose(index):
            self.scale = options[index]
            self.on_change()

        return dropdown([scales.label(scale) for scale in options],
                        options.index(self.scale), choose)

    def _on_resolution(self, index):
        self.resolution = self.resolutions[index]
        self.refresh = scales.nearest(self.refresh, self.out.modes[self.resolution])
        self.scale = scales.nearest(self.scale, scales.legal(*self.resolution))
        _replace_control(self.rate_row, self._rate_menu())
        _replace_control(self.scale_row, self._scale_menu())
        self.on_change()


def _replace_control(row, control):
    row.remove(row.control)
    row.control = control
    control.set_valign(Gtk.Align.CENTER)
    row.append(control)


def _apply(changes):
    # Asked again: screens may have come, gone or moved since the page was drawn.
    outputs = [monitors.Output.read(m) for m in hypr.monitors()]
    gone = changes.keys() - {out.name for out in outputs}
    if gone:
        raise RuntimeError(f"{', '.join(sorted(gone))} is not connected any more")
    try:
        text = paths.MONITORS_LUA.read_text()
    except FileNotFoundError:
        text = ""
    generate.write(paths.MONITORS_LUA, monitors.rewrite(text, outputs, changes))
    try:
        hypr.reload()
    finally:
        # A desktop that got smaller can leave this window outside it.
        hypr.center_window(os.getpid())
