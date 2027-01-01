#!/usr/bin/env python3
"""Persist the locked state across shell reloads.

A Quickshell reload destroys the WlSessionLock object; without a
record that the session was locked, the new instance starts
unlocked and the compositor keeps the session in its crashed-lock
screen. The flag stores the boot id so a stale flag from a previous
boot never locks a fresh login.
"""
import os
import sys
from pathlib import Path


def state_path():
    override = os.environ.get("SIRIUS_LOCK_STATE")
    if override:
        return Path(override)
    return Path.home() / ".local/state/sirius-shell/locked"


def boot_id():
    override = os.environ.get("SIRIUS_BOOT_ID")
    if override:
        return override
    try:
        return Path("/proc/sys/kernel/random/boot_id").read_text().strip()
    except OSError:
        return ""


def main(argv):
    if len(argv) != 2 or argv[1] not in ("set", "clear", "check"):
        return 2
    path = state_path()
    if argv[1] == "set":
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(boot_id() + "\n")
        return 0
    if argv[1] == "clear":
        path.unlink(missing_ok=True)
        return 0
    try:
        return 0 if path.read_text().strip() == boot_id() and boot_id() else 1
    except OSError:
        return 1


if __name__ == "__main__":
    sys.exit(main(sys.argv))
