"""The choices that are about this app itself. Anything that can be read back
from the system is, and must not be copied here."""

import json

from . import paths

DEFAULTS = {
    "show_at_login": True,
}


def load() -> dict:
    values = dict(DEFAULTS)
    source = paths.STATE if paths.STATE.exists() else paths.OLD_STATE
    try:
        stored = json.loads(source.read_text())
    except (OSError, ValueError):
        return values
    if isinstance(stored, dict):
        values.update({k: v for k, v in stored.items() if k in DEFAULTS})
    return values


def get(key):
    return load()[key]


def set(key, value) -> None:  # noqa: A001
    values = load()
    values[key] = value
    paths.STATE.parent.mkdir(parents=True, exist_ok=True)
    tmp = paths.STATE.with_suffix(".json.tmp")
    tmp.write_text(json.dumps(values, indent=2, sort_keys=True) + "\n")
    tmp.replace(paths.STATE)
    try:
        paths.OLD_STATE.unlink(missing_ok=True)
        paths.OLD_STATE.parent.rmdir()
    except OSError:
        pass  # not empty, or never there
