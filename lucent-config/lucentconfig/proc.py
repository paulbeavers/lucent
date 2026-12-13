"""Running other programs."""

import subprocess
from pathlib import Path


class Failed(RuntimeError):
    """A program could not be run, ran out of time, or reported failure."""


def run(args, *, timeout=20, input=None, check=True) -> str:
    """What the program printed. `timeout=None` waits for as long as it takes."""
    name = Path(args[0]).name
    try:
        out = subprocess.run([str(a) for a in args], input=input, timeout=timeout,
                             capture_output=True, text=True)
    except subprocess.TimeoutExpired as exc:
        raise Failed(f"{name} did not finish in {timeout} seconds") from exc
    except OSError as exc:
        raise Failed(f"could not run {name}: {exc.strerror}") from exc
    if check and out.returncode != 0:
        lines = out.stderr.strip().splitlines()
        raise Failed(lines[-1] if lines else f"{name} failed")
    return out.stdout
