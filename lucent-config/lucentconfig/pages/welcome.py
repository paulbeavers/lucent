"""Welcome — what the desktop opens at login, until it is turned off here."""

from gi.repository import Gtk

from .. import hypr, readback, state
from ..widgets import Page, Row, switch

INTRO = (
    "Everything here writes a plain file you can read, edit or delete. "
    "Nothing runs in the background to keep it that way."
)

TOUR = [
    ("\U000f0369", "Display",
     "Resolution, refresh rate, and a scale menu that only offers the values "
     "your screen can actually use."),
    ("\U000f04b2", "Idle",
     "When the screen dims, blanks and locks, when the machine suspends, and "
     "what closing the lid does."),
    ("\U000f030c", "Input",
     "Which key every shortcut starts with (Alt/Option suits a VM on a "
     "Mac), keyboard layout, what Caps Lock does, key repeat, and the "
     "touchpad."),
    ("\U000f05b2", "Windows",
     "Tiled or floating like a stacking desktop, workspace by workspace."),
    ("\U000f03d8", "Look",
     "Theme, wallpaper, cursor and font size. The theme applies everywhere at "
     "once, including this window."),
    ("\U000f10a9", "Dock",
     "Whether the dock shows at login, at the bottom or the top, whether it "
     "floats or is a panel that takes the top bar's place, which apps it lists "
     "and whether it hides itself."),
]


def build(window):
    page = Page("Welcome", INTRO)

    card = page.section("What is here")
    for icon, name, what in TOUR:
        row = Row(name, subtitle=what)
        glyph = Gtk.Label(label=icon)
        glyph.add_css_class("sc-nav-icon")
        glyph.set_valign(Gtk.Align.CENTER)
        row.prepend(glyph)
        card.add(row)

    card = page.section("At login")
    card.add(Row(
        "Show this at login",
        switch(state.get("show_at_login"), on_change=_set_show_at_login),
        "Turn this off and lucent-config stays out of the way until you open "
        f"it yourself, with {readback.modifier()}+I.",
    ))

    if not hypr.available():
        page.note("No compositor answered, so the other pages have nothing to "
                  "read. Start Hyprland and reopen lucent-config.")
    return page


def _set_show_at_login(value):
    # At once, not staged: nobody should have to press Apply to dismiss this.
    state.set("show_at_login", bool(value))

