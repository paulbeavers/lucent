"""Dock — whether it shows at login, its style and edge, which apps it lists,
and whether it hides itself.

The settings are dock.sh's files, which the page reads back, and all but one
are changed through that script.
"""

from .. import paths, proc, readback
from ..widgets import Page, Row, dropdown, switch

MODES = [("dock", "Dock"), ("panel", "Panel")]
POSITIONS = [("bottom", "Bottom"), ("top", "Top")]
SCOPES = [("all", "All workspaces"), ("workspace", "This workspace only")]


def build(window):
    page = Page("Dock", "The row of apps along the edge of the screen.")
    key = readback.modifier()

    def staged(name, read, apply, describe):
        """An on_change that stages a value unless it is already in effect."""
        def on_change(value):
            if value == read():
                window.unstage(f"dock:{name}")
            else:
                window.stage(f"dock:{name}", lambda: apply(value), describe(value))
        return on_change

    def menu(name, path, choices, what):
        values = [value for value, _text in choices]

        def read():
            return _saved(path, values)

        on_change = staged(name, read,
                           lambda value: proc.run([paths.DOCK_SH, f"--{name}", value]),
                           lambda value: f"{what} → {dict(choices)[value].lower()}")
        return dropdown([text for _value, text in choices], values.index(read()),
                        lambda i: on_change(values[i]))

    card = page.section("At login")
    card.add(Row(
        "Show the dock at login",
        switch(_shown_at_login(), staged(
            "login", _shown_at_login, _set_login,
            lambda on: f"dock {'shown' if on else 'hidden'} at login")),
        f"{key}+D hides and shows it at any time, and that choice is remembered "
        "too, so this switch follows the key.",
    ))

    card = page.section("Style")
    card.add(Row(
        "Style",
        menu("mode", paths.DOCK_MODE, MODES, "dock style"),
        "Dock, the default, keeps the bar at the top and floats the dock, "
        "centred, at the edge chosen below. Panel is one strip along that "
        "edge, with the dock, the workspaces, the date and time and the rest "
        "of the top bar's items, and the top bar goes away.",
    ))
    card.add(Row(
        "Position",
        menu("position", paths.DOCK_POSITION, POSITIONS, "dock position"),
        "The bottom or the top of the screen, for the dock and the panel "
        "alike.",
    ))

    card = page.section("Behaviour")
    card.add(Row(
        "Apps shown",
        menu("scope", paths.DOCK_SCOPE, SCOPES, "dock shows"),
        "This workspace only lists the apps with a window on the workspace in "
        "front of you, and a click on one with none there opens a new window "
        "here. Pinned apps and minimized windows show either way.",
    ))
    card.add(Row(
        "Hide automatically",
        switch(_autohide(), staged(
            "autohide", _autohide,
            lambda on: proc.run([paths.DOCK_SH, "--autohide", "on" if on else "off"]),
            lambda on: f"dock auto-hide {'on' if on else 'off'}")),
        "Slides off the edge and gives windows its space, and comes back when "
        "the pointer reaches that edge. In panel style the whole panel hides, "
        "since the dock is part of it.",
    ))

    card = page.section("Using it")
    card.add(Row(
        "Drag",
        None,
        "Drag a pinned app to reorder, or off the dock to unpin it. Drag a "
        "running app in among the pinned ones to pin it there.",
    ))
    card.add(Row(
        "Minimize",
        None,
        f"{key}+M minimizes the window in front of you; it waits after the "
        f"separator until a click brings it back here. {key}+CTRL+M brings "
        "back the last one.",
    ))

    page.note(
        "Style, position, apps shown and hiding take effect at once when "
        "applied: the bar and the dock restart. Showing at login takes effect "
        "at the next login. The settings are files in ~/.config/lucent — "
        "dock-hidden, dock-mode, dock-position, dock-scope and dock-autohide."
    )
    return page


def _saved(path, values):
    """What the file says, or the first of `values` if it says none of them."""
    try:
        value = path.read_text().strip()
    except OSError:
        return values[0]
    return value if value in values else values[0]


def _autohide():
    return _saved(paths.DOCK_AUTOHIDE, ["off", "on"]) == "on"


def _shown_at_login():
    return not paths.DOCK_HIDDEN.exists()


def _set_login(show):
    # Not through dock.sh, which would hide or show the dock now.
    if show:
        paths.DOCK_HIDDEN.unlink(missing_ok=True)
    else:
        paths.DOCK_HIDDEN.parent.mkdir(parents=True, exist_ok=True)
        paths.DOCK_HIDDEN.touch()
