"""Windows — which workspaces tile and which float.

The setting is floatall.lua's file, which SUPER+SHIFT+V changes too. Apply goes
through floatall.lua in the running compositor, so that open windows float or
tile at once.
"""

from .. import generate, hypr, paths, readback
from ..watch import watch
from ..widgets import Page, Row, switch

# The workspaces the keys reach. A named one in the file is kept.
WORKSPACES = [str(i) for i in range(1, 11)]


def _floating():
    """The names of the workspaces that float, read as floatall.lua does."""
    try:
        text = paths.FLOAT_WORKSPACES.read_text()
    except FileNotFoundError:
        return set(WORKSPACES) if paths.FLOAT_ALL.exists() else set()
    return {line.strip() for line in text.splitlines() if line.strip()}


def build(window):
    page = Page("Windows", "How windows are arranged on the screen.")
    key = readback.modifier()

    # Laid over the file as it is when compared or applied: the key may have
    # changed other workspaces meanwhile.
    touched = {}
    switches = {}
    syncing = False

    def restage():
        current = _floating()
        if all((n in current) == on for n, on in touched.items()):
            window.unstage("windows:float")
            return
        want = _wanted(touched)
        window.stage("windows:float", lambda: _apply(dict(touched)),
                     "windows: " + (_describe(want) if want else "every workspace tiles"))

    def on_switch(name, value):
        if syncing:
            return
        touched[name] = bool(value)
        restage()

    # A switch nobody touched follows the file; a touched one keeps the edit
    # until the file agrees with it, which is also how an Apply settles.
    def sync():
        nonlocal syncing
        if page.get_root() is None:
            return  # Revert has put a new page in this one's place
        current = _floating()
        for name in [n for n, on in touched.items() if (n in current) == on]:
            del touched[name]
        syncing = True
        try:
            for name, widget in switches.items():
                if name not in touched and widget.get_active() != (name in current):
                    widget.set_active(name in current)
        finally:
            syncing = False
        restage()

    card = page.section("Floating workspaces")
    card.add(Row(
        "How it works",
        None,
        "On a floating workspace every window floats, and so does every one "
        "that opens there or is moved there, like a stacking desktop. The rest "
        "tile. Dialogs and other windows a rule floats stay floating either "
        f"way. {key}+SHIFT+V switches the workspace in front of you, and this "
        "follows the key.",
    ))
    floating = _floating()
    for name in WORKSPACES:
        switches[name] = switch(name in floating,
                                on_change=lambda v, n=name: on_switch(n, v))
        card.add(Row(f"Workspace {name}", switches[name]))

    page.monitor = watch(
        paths.LUCENT, {paths.FLOAT_WORKSPACES.name, paths.FLOAT_ALL.name}, sync)

    card = page.section("Moving a floating window")
    card.add(Row(
        "No title bars",
        None,
        f"There are no title bars to drag: {key}+drag moves a window, "
        f"{key}+right-drag or its border resizes it.",
    ))

    page.note(
        "Applying takes effect at once, and is remembered across logins in "
        "~/.config/lucent/float-workspaces."
    )
    return page


def _wanted(touched):
    want = _floating()
    for name, on in touched.items():
        if on:
            want.add(name)
        else:
            want.discard(name)
    return want


def _sort_key(name):
    return (0, int(name), "") if name.isdigit() else (1, 0, name)


def _describe(names):
    return "float " + ", ".join(sorted(names, key=_sort_key))


def _apply(touched):
    want = _wanted(touched)
    names = ", ".join(generate.lua_string(n) for n in sorted(want, key=_sort_key))
    reply = hypr.eval_lua(
        f'require("floatall").set_workspaces({{ {names} }}, "{readback.modifier()}") return "ok"'
    )
    if "ok" not in reply or _floating() != want:
        raise RuntimeError(reply or "Hyprland did not answer")
