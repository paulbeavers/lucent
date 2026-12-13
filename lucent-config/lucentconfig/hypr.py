"""Talking to the running compositor, through hyprctl.

Hyprland evaluates whatever follows `dispatch` as Lua, so everything sent from
here is Lua. The older `dispatch dpms off` form is an error that only shows in
the reply.
"""

import json

from . import proc


class NotRunning(Exception):
    """No compositor answered. The app still works on the files it owns."""


class ConfigError(RuntimeError):
    """The files are written, but Hyprland found an error in its config."""


def _run(args, *, check=True):
    try:
        return proc.run(["hyprctl", *args], timeout=5, check=check)
    except proc.Failed as exc:
        raise NotRunning(str(exc)) from exc


def available() -> bool:
    try:
        _run(["version"])
        return True
    except NotRunning:
        return False


def version() -> str:
    return _run(["version"]).strip()


def monitors():
    """Every connected output, disabled ones included, with its modes."""
    try:
        return json.loads(_run(["monitors", "all", "-j"]))
    except (NotRunning, json.JSONDecodeError):
        return []


def eval_lua(expr: str) -> str:
    """Evaluate Lua in the compositor and return the reply, errors included."""
    return _run(["repl", expr], check=False).strip()


def _ok(args, what: str):
    """Run a command that answers "ok". hyprctl exits 0 on most errors, with
    the error as its reply, so the exit status is not enough."""
    reply = _run(args).strip()
    if reply and reply != "ok":
        raise RuntimeError(f"{what}: {reply}")


def reload():
    """Reload the config. `reload` answers "ok" whatever is in it, so the
    errors are asked for separately."""
    _ok(["reload"], "hyprctl reload")
    errors = " ".join(_run(["configerrors"]).split())
    if errors:
        raise ConfigError(f"Hyprland's config has an error: {errors}")


def set_cursor(theme: str, size: int):
    _ok(["setcursor", theme, str(size)], "hyprctl setcursor")


def center_window(pid: int):
    """Centre this app's floating window on its monitor."""
    try:
        _ok(["dispatch", f'hl.dsp.window.center({{ window = "pid:{pid}" }})'],
            "centring the window")
    except RuntimeError as exc:
        # A window the user has tiled has nothing to centre.
        if "No floating window found" not in str(exc):
            raise


def get_option(name: str):
    """One config value, or None if there is no compositor or no such option."""
    try:
        data = json.loads(_run(["getoption", name, "-j"], check=False))
    except (NotRunning, json.JSONDecodeError):
        return None
    for key in ("int", "bool", "float", "str"):
        if key in data:
            return data[key]
    return None


def has_touchpad() -> bool:
    """Asked of udev, which Hyprland's input library goes by too. Names do not
    say: a MacBook's trackpad is called "bcm5974"."""
    try:
        return "ID_INPUT_TOUCHPAD=1" in proc.run(["udevadm", "info", "--export-db"])
    except proc.Failed:
        return False
