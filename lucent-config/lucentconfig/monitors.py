"""Connected displays, and editing the rules for them in monitors.lua.

The file is edited in place: install.sh, nwg-displays and people write it too,
and a rule for a display that is not plugged in must outlive a change made
without it.
"""

import re
from dataclasses import dataclass

from . import generate, scales

HEADER = f"""-- {generate.BANNER}, which changes mode, scale and position in the rules
-- below and keeps everything else. nwg-displays writes this file too.
--
-- RESOLUTION / SCALE has to be a whole number both ways, and the scale a
-- multiple of 1/120. Hyprland silently snaps any other to the nearest legal one.

"""

# For a display with no rule of its own.
CATCH_ALL = ('\nhl.monitor({ output = "", mode = "preferred", '
             'position = "auto", scale = "auto" })\n')


@dataclass
class Output:
    """One entry of `hyprctl monitors all -j`."""

    name: str
    description: str
    resolution: tuple
    refresh: float
    scale: float
    position: tuple
    transform: int
    disabled: bool
    mirrored: bool
    modes: dict

    @classmethod
    def read(cls, data):
        resolution = (int(data.get("width") or 0), int(data.get("height") or 0))
        refresh = round(float(data.get("refreshRate") or 60), 2)
        modes = _parse_modes(data.get("availableModes") or [])
        rates = modes.setdefault(resolution, [refresh])
        return cls(
            name=data["name"],
            description=data.get("description", ""),
            resolution=resolution,
            refresh=scales.nearest(refresh, rates),
            # The exact one: hyprctl may report it rounded.
            scale=scales.nearest(float(data.get("scale") or 1),
                                 scales.legal(*resolution, 0.25, 10.0)),
            position=(int(data.get("x") or 0), int(data.get("y") or 0)),
            transform=int(data.get("transform") or 0),
            disabled=bool(data.get("disabled")),
            mirrored=data.get("mirrorOf", "none") != "none",
            modes=modes,
        )

    def is_named_by(self, rule_output: str) -> bool:
        if rule_output.startswith("desc:"):
            return self.description.startswith(rule_output[5:])
        return rule_output == self.name


@dataclass
class Change:
    """What the Display page chose for one output."""

    resolution: tuple
    refresh: float
    scale: float


def _parse_modes(modes):
    """"5120x2160@120.00Hz" strings into {(w, h): [rates]}, fastest first."""
    out = {}
    for text in modes:
        match = re.fullmatch(r"(\d+)x(\d+)@([\d.]+)Hz", text)
        if match:
            size = (int(match[1]), int(match[2]))
            out.setdefault(size, set()).add(round(float(match[3]), 2))
    return {size: sorted(rates, reverse=True) for size, rates in out.items()}


# ── the file ─────────────────────────────────────────────────────────────────

_TOKEN = re.compile(
    r"""--\[\[.*?\]\] | --[^\n]* | "(?:\\.|[^"\\])*" | '(?:\\.|[^'\\])*'
        | hl\.monitor\b | [(){}]""",
    re.S | re.X,
)
_OUTPUT = re.compile(r"""\boutput\s*=\s*(["'])(.*?)\1""")


def find_rules(text: str):
    """(start, end, output) of every hl.monitor call that is not commented out.
    nwg-displays spreads one over several lines."""
    found, start, depth = [], None, 0
    for match in _TOKEN.finditer(text):
        token = match[0]
        if start is None:
            if token == "hl.monitor":
                start, depth = match.start(), 0
        elif token in "({":
            depth += 1
        elif token in ")}":
            depth -= 1
            if depth == 0:
                named = _OUTPUT.search(text, start, match.end())
                if named:
                    found.append((start, match.end(), named[2]))
                start = None
    return found


def _field(rule: str, key: str):
    return re.search(rf"""(?<![\w.]){key}\s*=\s*("[^"]*"|'[^']*'|[^,;}}\s]+)""", rule)


def _with_fields(rule: str, fields: dict) -> str:
    """`rule` with each field set to a Lua literal, its other fields kept."""
    for key, value in fields.items():
        match = _field(rule, key)
        if match:
            rule = rule[:match.start(1)] + value + rule[match.end(1):]
        else:
            rule = rule.replace("{", f"{{ {key} = {value},", 1)
    return rule


def rewrite(text: str, outputs, changes: dict) -> str:
    """monitors.lua with `changes`, {output name: Change}, made in it."""
    positions = arrange(outputs, changes)
    rules = find_rules(text)
    edited = text
    added = ""

    # From the end, so that the positions found stay valid.
    for start, end, named in reversed(rules):
        out = next((o for o in outputs if o.is_named_by(named)), None)
        if out is None or out.name not in positions:
            continue
        rule = text[start:end]
        change = changes.get(out.name)
        fields = _changed_fields(out, change) if change else {}
        placed = _field(rule, "position")
        # An automatic position is worked out by Hyprland on every reload.
        if placed and re.fullmatch(r"""["']-?\d+x-?\d+["']""", placed[1]):
            fields["position"] = _position(positions[out.name])
        edited = edited[:start] + _with_fields(rule, fields) + edited[end:]

    for out in outputs:
        if out.name in changes and not any(out.is_named_by(r[2]) for r in rules):
            change = changes[out.name]
            fields = {
                "output": generate.lua_string(out.name),
                "mode": _mode(change),
                "position": _position(positions[out.name]),
                "scale": generate.scale_str(change.scale),
            }
            if out.transform:
                fields["transform"] = str(out.transform)
            added += "hl.monitor({ %s })\n" % ", ".join(
                f"{key} = {value}" for key, value in fields.items())

    if added and edited and not edited.endswith("\n"):
        edited += "\n"
    edited += added
    if not any(named == "" for _start, _end, named in rules):
        edited += CATCH_ALL
    return HEADER + _without_header(edited)


def _changed_fields(out, change) -> dict:
    """Only what differs: a rule's "preferred" follows a VM's window size, and
    changing the scale must not pin it to today's."""
    fields = {}
    if (change.resolution, change.refresh) != (out.resolution, out.refresh):
        fields["mode"] = _mode(change)
    if change.scale != out.scale:
        fields["scale"] = generate.scale_str(change.scale)
    return fields


def _mode(change) -> str:
    return '"{}x{}@{:.2f}"'.format(*change.resolution, change.refresh)


def _position(position) -> str:
    return '"{}x{}"'.format(*position)


def _without_header(text: str) -> str:
    """Without the comment this app put at the top, in this form or an older one."""
    if not text.startswith("-- " + generate.BANNER):
        return text
    return re.sub(r"\A(--[^\n]*\n)+\n*", "", text)


# ── the arrangement ──────────────────────────────────────────────────────────


def arrange(outputs, changes: dict) -> dict:
    """{name: (x, y)} once `changes` have altered how big the displays are.

    Positions are in scaled pixels, so an output that was beside or below
    another is moved to touch it again. Left alone, one that shrinks leaves a
    gap the pointer cannot cross, and one that grows overlaps its neighbour.
    """
    shown = [o for o in outputs if not o.disabled and not o.mirrored]
    old = {o.name: _size(o.resolution, o.scale, o.transform) for o in shown}
    new = dict(old)
    for out in shown:
        if out.name in changes:
            change = changes[out.name]
            new[out.name] = _size(change.resolution, change.scale, out.transform)
    across, down = (_along(axis, shown, old, new) for axis in (0, 1))
    return {o.name: (across[o.name], down[o.name]) for o in shown}


def _size(resolution, scale, transform):
    """Scaled pixels as laid out: an odd transform is a quarter turn."""
    size = tuple(round(side / scale) for side in resolution)
    return size[::-1] if transform % 2 else size


def _along(axis, outputs, old, new):
    """Each output's coordinate on one axis, 0 for x and 1 for y."""
    def span(out, on):
        return out.position[on], out.position[on] + old[out.name][on]

    placed = {}
    for out in sorted(outputs, key=lambda o: o.position[axis]):
        start, _end = span(out, axis)
        low, high = span(out, 1 - axis)
        beside = [
            o.name for o in outputs
            if o.name in placed and span(o, axis)[1] <= start
            and span(o, 1 - axis)[0] < high and low < span(o, 1 - axis)[1]
        ]
        placed[out.name] = max(
            (placed[name] + new[name][axis] for name in beside), default=start)
    return placed
