"""The stylesheet, with the desktop theme's palette in front of it.

theme.sh renders the palette to ~/.config/lucent/colors.css for the bar and the
dock. This app reads the same file, and follows it while it is open.
"""

import re
from pathlib import Path

from gi.repository import Gdk, Gtk

from . import paths
from .watch import watch

# Neon Blue, the default theme, for when theme.sh has not run yet.
FALLBACK = """
@define-color crust     #000306;
@define-color mantle    #03070c;
@define-color base      #070c12;
@define-color surface0  #1c4f86;
@define-color surface1  #245f9e;
@define-color overlay   #3d7fc4;
@define-color subtext   #66cfff;
@define-color text      #80e8ff;
@define-color rosewater #ff9a1f;
@define-color red       #ff1f4f;
@define-color peach     #ff8c00;
@define-color yellow    #ffe814;
@define-color green     #39ff14;
@define-color teal      #00ffd5;
@define-color sapphire  #00d4ff;
@define-color blue      #5c9fff;
@define-color lavender  #ff9a1f;
@define-color mauve     #66f5ff;
@define-color pink      #ff44cc;
"""


def palette_css() -> str:
    try:
        text = paths.COLORS_CSS.read_text()
    except OSError:
        return FALLBACK
    return text if "@define-color" in text else FALLBACK


def font_css() -> str:
    """The theme's font. It goes after style.css so that it wins over the one there."""
    try:
        return paths.FONT_CSS.read_text()
    except OSError:
        return ""


def _css() -> str:
    style = (Path(__file__).parent / "style.css").read_text()
    return "\n".join((palette_css(), style, font_css()))


def is_light(palette: str) -> bool:
    """Whether @base is light. The stylesheet has a second set of alphas for
    that: a translucent light surface turns grey and swallows its dark text."""
    match = re.search(r"@define-color\s+base\s+#([0-9a-fA-F]{6})", palette)
    if not match:
        return False
    r, g, b = bytes.fromhex(match[1])
    return (0.299 * r + 0.587 * g + 0.114 * b) / 255 > 0.5


class Theme:
    """Applies the stylesheet to `display` and reloads it on a theme switch."""

    def __init__(self, display: Gdk.Display):
        self.on_change = None
        self.light = is_light(palette_css())
        self.provider = Gtk.CssProvider()
        self.provider.load_from_string(_css())
        Gtk.StyleContext.add_provider_for_display(
            display, self.provider, Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION
        )
        self._monitor = watch(paths.LUCENT, {paths.COLORS_CSS.name, paths.FONT_CSS.name},
                              self.reload)

    def reload(self):
        self.light = is_light(palette_css())
        self.provider.load_from_string(_css())
        if self.on_change:
            self.on_change()
