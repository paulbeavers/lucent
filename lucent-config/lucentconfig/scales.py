"""Which scales a display can use.

A scale is legal when it is a multiple of 1/120, the Wayland fractional-scale
step, and divides the resolution into whole pixels both ways. Hyprland silently
snaps anything else to the nearest legal one, so the app offers only these.
"""

STEP = 1 / 120
EPSILON = 1e-6


def legal(width: int, height: int, lo: float = 1.0, hi: float = 3.0):
    """Every legal scale for this resolution, ascending."""
    out = []
    for n in range(round(lo * 120), round(hi * 120) + 1):
        scale = n * STEP
        if _whole(width / scale) and _whole(height / scale):
            out.append(round(scale, 7))
    return out


def _whole(value: float) -> bool:
    return abs(value - round(value)) < EPSILON


def nearest(scale: float, options) -> float:
    return min(options, key=lambda s: abs(s - scale))


def menu(width: int, height: int, current: float):
    """The scales to offer. One already in use outside the usual range is
    included, so that opening the page does not change it."""
    options = legal(width, height)
    in_use = nearest(current, legal(width, height, 0.25, 10.0))
    return sorted({*options, in_use})


def label(scale: float) -> str:
    return f"{round(scale * 100)}%"
