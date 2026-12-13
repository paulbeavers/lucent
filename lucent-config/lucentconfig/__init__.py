"""lucent-config: a settings app for the lucent Hyprland desktop."""

from pathlib import Path


def _release() -> str:
    """The RELEASE file: install.sh puts a copy beside this module, and in a
    checkout it is at the top of the repo."""
    here = Path(__file__).resolve().parent
    for path in (here / "RELEASE", here.parent.parent / "RELEASE"):
        try:
            return path.read_text().strip()
        except OSError:
            continue
    return "unknown"


__version__ = _release()
