"""Reading the current settings out of the files that hold them.

Files are read as text whoever wrote them: the first run comes before this app
has written any of its own.
"""

import re
from pathlib import Path

from . import paths

LID_CONF = Path("/etc/systemd/logind.conf.d/10-lucent-lid.conf")
# Its name in older installs: read while the new one is absent, and removed when
# that is written.
OLD_LID_CONF = Path("/etc/systemd/logind.conf.d/10-starch-lid.conf")


def hypridle_timeouts():
    """{"dim": secs|None, "blank": ..., "lock": ..., "suspend": ...}, each
    listener known by what it runs."""
    found = {"dim": None, "blank": None, "lock": None, "suspend": None}
    text = _read(paths.HYPRIDLE_CONF)
    # A block ends at a line that is only "}": the commands have braces too.
    for block in re.findall(r"^\s*listener\s*\{(.*?)^\s*\}\s*$", text, re.S | re.M):
        timeout = re.search(r"timeout\s*=\s*(\d+)", block)
        action = re.search(r"on-timeout\s*=\s*(.+)", block)
        if not (timeout and action):
            continue
        seconds, command = int(timeout.group(1)), action.group(1).strip()
        for key, needle in (
            ("dim", "brightnessctl"),
            ("blank", "dpms"),
            ("lock", "lock-session"),
            ("suspend", "suspend"),
        ):
            if needle in command and found[key] is None:
                found[key] = seconds
                break
    return found


# Case-sensitive, like keybinds.lua's own test: "alt" binds with SUPER.
_MODIFIER_RE = re.compile(r"""\bmod\s*=\s*["'](SUPER|ALT)["']""")


def modifier() -> str:
    """"SUPER" or "ALT", the key every keybind starts with. No file means SUPER."""
    match = _MODIFIER_RE.search(_read(paths.KEYS_LUA))
    return match[1] if match else "SUPER"


def opacity() -> dict:
    """What opacity.lua sets: "active" and "inactive", 0 to 1, either may be absent."""
    found = re.findall(r"\b(active|inactive)\s*=\s*([\d.]+)", _read(paths.OPACITY_LUA))
    return {which: float(value) for which, value in found}


_OPENS = re.compile(r"([\w-]+) = \{")
_SETS = re.compile(r"""([\w-]+) = (true|false|-?[\d.]+|"(?:\\.|[^"\\])*"),""")


def settings() -> dict:
    """What settings.lua overrides, as generate.settings_lua takes it.

    From the text rather than the compositor, which ignores a file it cannot
    parse. Older versions of this app could write one, with tap_to_click spelled
    with hyphens, so hyphens are read as underscores.
    """
    config = {}
    tables = [config]
    for line in _read(paths.SETTINGS_LUA).splitlines():
        line = line.strip()
        if match := _OPENS.fullmatch(line):
            tables.append(tables[-1].setdefault(_name(match[1]), {}))
        elif match := _SETS.fullmatch(line):
            tables[-1][_name(match[1])] = _value(match[2])
        elif line == "}," and len(tables) > 1:
            tables.pop()
    return config


def _name(key: str) -> str:
    return key.replace("-", "_")


def _value(text: str):
    if text in ("true", "false"):
        return text == "true"
    if text.startswith('"'):
        return re.sub(r"\\(.)", lambda m: "\n" if m[1] == "n" else m[1], text[1:-1])
    return float(text) if "." in text else int(text)


def _read(path: Path) -> str:
    try:
        return path.read_text()
    except OSError:
        return ""


def lid_action() -> str:
    """"suspend", "lock" or "ignore". Suspend is systemd's own default."""
    text = _read(LID_CONF if LID_CONF.exists() else OLD_LID_CONF)
    match = re.search(r"^\s*HandleLidSwitch\s*=\s*(suspend|lock|ignore)\s*$", text, re.M | re.I)
    return match[1].lower() if match else "suspend"


def has_battery() -> bool:
    """Whether this machine has a lid worth asking about."""
    power = Path("/sys/class/power_supply")
    if not power.is_dir():
        return False
    for entry in power.iterdir():
        try:
            if (entry / "type").read_text().strip() != "Battery":
                continue
        except OSError:
            continue
        # A wireless mouse's battery has scope "Device". The machine's own has
        # "System", or no scope file on older drivers.
        try:
            if (entry / "scope").read_text().strip() == "Device":
                continue
        except OSError:
            pass
        return True
    return False
