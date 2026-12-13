"""Idle — four timeouts, and what closing the lid does."""

import os
import subprocess
import time

from .. import generate, paths, proc, readback
from ..widgets import Page, Row, dropdown

# Offered timeouts, in seconds. None is "Never".
STEPS = [None, 30, 60, 120, 180, 300, 600, 900, 1200, 1800, 2700, 3600]

LID_ACTIONS = [
    ("suspend", "Suspend"),
    ("lock", "Lock only"),
    ("ignore", "Do nothing"),
]


def _label(seconds):
    return "Never" if seconds is None else generate.duration(seconds)


def _closest(seconds):
    """Index of the offered step nearest an arbitrary value in the file."""
    if seconds is None:
        return 0
    return min(range(1, len(STEPS)), key=lambda i: abs(STEPS[i] - seconds))


def build(window):
    page = Page("Idle", "What happens when you stop using the machine.")
    state = _IdleState(window)

    card = page.section("Screen")
    card.add(Row("Dim the screen after", state.control("dim"),
                 "A warning that the screen is about to go dark."))
    card.add(Row("Turn the screen off after", state.control("blank")))
    card.add(Row("Lock after", state.control("lock")))

    card = page.section("Power")
    card.add(Row("Suspend after", state.control("suspend"),
                 "Applies to desktops too. Set it to Never on a machine that "
                 "should stay up."))

    if readback.has_battery():
        card = page.section("Lid")
        card.add(Row("Closing the lid", state.lid_control(),
                     "Ignored while an external monitor is connected."))

    state.warning = page.note("")
    state.warning.add_css_class("sc-warn")
    state.check()
    page.note(
        "The session is always locked before the machine sleeps, whatever is "
        "set here. Applying rewrites hypr/hypridle.conf and restarts hypridle. "
        "The lid setting is system-wide and will ask for your password."
    )
    return page


class _IdleState:
    def __init__(self, window):
        self.window = window
        self.values = readback.hypridle_timeouts()
        self.lid = readback.lid_action()

    def control(self, key):
        return dropdown([_label(s) for s in STEPS], _closest(self.values[key]),
                        lambda i: self._set(key, i))

    def lid_control(self):
        actions = [action for action, _text in LID_ACTIONS]
        return dropdown([text for _action, text in LID_ACTIONS],
                        actions.index(self.lid), lambda i: self._set_lid(actions[i]))

    # Both compare with the files as they are now: the page stays open after an
    # Apply. The timeouts compare as the menu shows them, so a hand-written 450
    # seconds moved away and back is not a change.
    def _set(self, key, index):
        self.values[key] = STEPS[index]
        self.check()
        on_disk = readback.hypridle_timeouts()
        if all(_closest(self.values[k]) == _closest(on_disk[k]) for k in on_disk):
            self.window.unstage("idle")
        else:
            self.window.stage("idle", self._apply, "idle timeouts")

    def _set_lid(self, action):
        self.lid = action
        if action == readback.lid_action():
            self.window.unstage("idle:lid")
        else:
            self.window.stage("idle:lid", lambda: _write_lid(action), "lid action")

    def check(self):
        dim, blank = self.values["dim"], self.values["blank"]
        never_dims = dim and blank and dim > blank
        self.warning.set_text(
            "Careful: the screen goes dark before it dims, so the dim never shows."
            if never_dims else "")

    def _apply(self):
        generate.write(paths.HYPRIDLE_CONF, generate.hypridle_conf(**self.values))
        _restart_hypridle()


def _restart_hypridle():
    """hypridle reads its config only at start. It runs even with every timeout
    off: it is also what locks before a sleep and what `loginctl lock-session`
    reaches."""
    proc.run(["pkill", "-u", str(os.getuid()), "-x", "hypridle"], check=False)
    try:
        started = subprocess.Popen(
            ["hypridle"],
            start_new_session=True,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )
    except OSError as exc:
        raise RuntimeError(f"could not start hypridle: {exc.strerror}") from exc
    time.sleep(0.5)
    if started.poll() is not None:
        raise RuntimeError("hypridle stopped as soon as it started")


LID_TEMPLATE = """# {banner}. Edits here are overwritten.
[Login]
HandleLidSwitch={action}
HandleLidSwitchExternalPower={action}
# With an external monitor, closing the lid is just closing the lid.
HandleLidSwitchDocked=ignore
"""


def _write_lid(action: str):
    """The one setting outside the home directory.

    The command run as root is fixed text, and the new contents reach it on
    stdin. logind is reloaded: restarting it would end the session.
    """
    proc.run(
        [
            "pkexec", "/bin/sh", "-c",
            f"mkdir -p {readback.LID_CONF.parent} && "
            f"cat > {readback.LID_CONF} && "
            f"rm -f {readback.OLD_LID_CONF} && "
            "systemctl reload systemd-logind",
        ],
        input=LID_TEMPLATE.format(banner=generate.BANNER, action=action),
        timeout=None,
    )
