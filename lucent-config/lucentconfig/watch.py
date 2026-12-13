"""Following files that other programs rewrite."""

from pathlib import Path

from gi.repository import Gio

_EVENTS = {
    Gio.FileMonitorEvent.CHANGES_DONE_HINT,
    Gio.FileMonitorEvent.CREATED,
    Gio.FileMonitorEvent.DELETED,
    Gio.FileMonitorEvent.MOVED_IN,
    Gio.FileMonitorEvent.MOVED_OUT,
    Gio.FileMonitorEvent.RENAMED,
}


def watch(directory: Path, names: set, on_change):
    """Call on_change when one of `names` in `directory` changes.

    The directory is watched, not the files: they are replaced by rename, and
    a watch on a file ends with the old one. Keep the returned monitor alive.
    """
    directory.mkdir(parents=True, exist_ok=True)
    monitor = Gio.File.new_for_path(str(directory)).monitor_directory(
        Gio.FileMonitorFlags.WATCH_MOVES, None)

    def changed(_monitor, file, other, event):
        touched = {f.get_basename() for f in (file, other) if f is not None}
        if event in _EVENTS and touched & names:
            on_change()

    monitor.connect("changed", changed)
    return monitor
