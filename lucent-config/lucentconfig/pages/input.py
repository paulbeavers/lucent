"""Input — the shortcut modifier, keyboard, mouse and touchpad.

Values are read from the compositor, which knows what every module and
keyboard.lua add up to, except those settings.lua already overrides: see
readback.settings. Only what is changed here is written there.
"""

from .. import generate, hypr, paths, readback
from ..widgets import Page, Row, dropdown, switch

MODIFIERS = [
    ("SUPER", "Super / Command"),
    ("ALT", "Alt / Option"),
]

# xkb layouts. Any other one in use is added to the menu.
LAYOUTS = [
    ("us", "English (US)"),
    ("gb", "English (UK)"),
    ("de", "German"),
    ("fr", "French"),
    ("es", "Spanish"),
    ("it", "Italian"),
    ("se", "Swedish"),
    ("no", "Norwegian"),
    ("dk", "Danish"),
    ("fi", "Finnish"),
    ("pt", "Portuguese"),
    ("br", "Portuguese (Brazil)"),
    ("ru", "Russian"),
    ("pl", "Polish"),
    ("cz", "Czech"),
    ("tr", "Turkish"),
    ("jp", "Japanese"),
]

# Hyprland's input:sensitivity, where 0 is the hardware's own speed.
SPEEDS = [-0.6, -0.4, -0.2, -0.1, 0.0, 0.1, 0.2, 0.3, 0.4, 0.6, 0.8, 1.0]

DELAYS = [200, 250, 300, 400, 500, 600, 750, 1000]
RATES = [15, 20, 25, 30, 40, 50, 60, 75]

# The caps: entry of kb_options. Any others there are kept.
CAPS = [
    ("", "Caps Lock"),
    ("caps:escape", "Escape"),
    ("caps:ctrl_modifier", "Control"),
    ("caps:none", "Nothing"),
]


def build(window):
    page = Page("Input", "Keyboard, mouse and touchpad.")

    # Before the compositor check: this one is a file, and it is what someone
    # whose modifier key never reaches the desktop needs.
    card = page.section("Shortcuts")
    card.add(Row("Primary modifier", _modifier_control(window),
                 "The key every shortcut starts with. Alt/Option is the one "
                 "to pick in a virtual machine on a Mac, where the host keeps "
                 "Command for itself. The handful of shortcuts that use Alt "
                 "today move to Control, not Command — nothing in that layout "
                 "needs a key macOS intercepts."))

    if not hypr.available():
        page.note("No compositor answered, so the keyboard, mouse and touchpad "
                  "settings are not shown. The modifier above is read from "
                  "the config file, so it can still be changed.")
        return page

    state = _InputState(window)

    card = page.section("Keyboard")
    card.add(Row("Layout", state.layout_control()))
    card.add(Row("Caps Lock acts as", state.caps_control(),
                 "Remapping it to Escape or Control is common; the key is "
                 "well placed and rarely wanted for what it does."))
    card.add(Row("Repeat delay", state.delay_control(),
                 "How long a key waits before it starts repeating."))
    card.add(Row("Repeat rate", state.rate_control(),
                 "How fast it repeats once it starts."))
    card.add(Row("Num Lock on at startup",
                 state.switch_control("numlock_by_default")))

    card = page.section("Mouse")
    card.add(Row("Pointer speed", state.speed_control(),
                 "Applies to the mouse and the touchpad. Standard is the "
                 "hardware's own speed."))

    if hypr.has_touchpad():
        card = page.section("Touchpad")
        card.add(Row("Natural scrolling",
                     state.switch_control("touchpad.natural_scroll"),
                     "Content follows your fingers, the way it does on a phone."))
        card.add(Row("Tap to click",
                     state.switch_control("touchpad.tap_to_click")))
        card.add(Row("Ignore the touchpad while typing",
                     state.switch_control("touchpad.disable_while_typing")))
    else:
        page.note("No touchpad found, so those settings are not shown.")

    page.note(
        "Applying writes hypr/settings.lua, which is loaded after the rest "
        "of the config so it wins. Deleting it goes back to input.lua, with "
        "the keyboard layout and options from keyboard.lua, the system "
        "setting install.sh copied in."
    )
    return page


def _modifier_control(window):
    codes = [code for code, _name in MODIFIERS]

    def choose(index):
        chosen = codes[index]
        if chosen == readback.modifier():
            window.unstage("modifier")
        else:
            window.stage("modifier", lambda: _apply_modifier(chosen), "modifier key")

    return dropdown([name for _code, name in MODIFIERS],
                    codes.index(readback.modifier()), choose)


def _apply_modifier(chosen):
    generate.write(paths.KEYS_LUA, generate.keys_lua(chosen))
    try:
        hypr.reload()
    except hypr.NotRunning:
        pass  # read at the next login


class _InputState:
    """The values on this page, keyed by their path under `input`."""

    def __init__(self, window):
        self.window = window
        self.saved = readback.settings().get("input", {})
        self.current = {}
        self.changed = {}

    def _read(self, key, default):
        value = self.saved
        for part in key.split("."):
            value = value.get(part) if isinstance(value, dict) else None
        if value is None:
            value = hypr.get_option("input:" + key.replace(".", ":"))
        self.current[key] = default if value is None else value
        return self.current[key]

    # ── controls ─────────────────────────────────────────────────────────────
    def layout_control(self):
        current = self._read("kb_layout", "us") or "us"
        variant = self._read("kb_variant", "")
        options = _with_current(LAYOUTS, current)

        def choose(index):
            # A variant belongs to its layout ("dvorak" to "us").
            code = options[index][0]
            self._set(kb_layout=code, kb_variant=variant if code == current else "")

        return _menu(options, current, choose)

    def caps_control(self):
        others, caps = _split_caps(self._read("kb_options", ""))
        options = _with_current(CAPS, caps)

        def choose(index):
            code = options[index][0]
            self._set(kb_options=",".join(others + ([code] if code else [])))

        return _menu(options, caps, choose)

    def delay_control(self):
        return self._number_control("repeat_delay", DELAYS, 400, lambda v: f"{v} ms")

    def rate_control(self):
        return self._number_control("repeat_rate", RATES, 40, lambda v: f"{v} / second")

    def speed_control(self):
        def label(value):
            if value == 0:
                return "Standard"
            return f"{value:+.1f}" if round(value, 1) == value else f"{value:+.2f}"

        return self._number_control("sensitivity", SPEEDS, 0.0, label)

    def _number_control(self, key, steps, default, label):
        current = round(self._read(key, default), 2)
        self.current[key] = current
        options = sorted({*steps, current})
        return dropdown([label(v) for v in options], options.index(current),
                        lambda i: self._set(**{key: options[i]}))

    def switch_control(self, key):
        return switch(self._read(key, False), lambda on: self._set(**{key: on}))

    # ── staging ──────────────────────────────────────────────────────────────
    def _set(self, **values):
        for key, value in values.items():
            if value == self.current[key]:
                self.changed.pop(key, None)
            else:
                self.changed[key] = value
        if self.changed:
            self.window.stage("input", self._apply, "input settings", self._applied)
        else:
            self.window.unstage("input")

    def _apply(self):
        config = readback.settings()
        for key, value in self.changed.items():
            table = config.setdefault("input", {})
            *parents, leaf = key.split(".")
            for part in parents:
                table = table.setdefault(part, {})
            table[leaf] = value
        generate.write(paths.SETTINGS_LUA, generate.settings_lua(config))
        hypr.reload()

    def _applied(self):
        self.current.update(self.changed)
        self.changed.clear()


def _with_current(options, code):
    """`options`, led by the code in use if it is not one of them."""
    return options if code in dict(options) else [(code, code), *options]


def _menu(options, code, on_change):
    return dropdown([name for _code, name in options],
                    [c for c, _name in options].index(code), on_change)


def _split_caps(options: str):
    """"grp:alt_shift_toggle,caps:escape" -> (["grp:alt_shift_toggle"], "caps:escape")."""
    entries = [o.strip() for o in options.split(",") if o.strip()]
    caps = next((o for o in entries if o.startswith("caps:")), "")
    return [o for o in entries if not o.startswith("caps:")], caps
