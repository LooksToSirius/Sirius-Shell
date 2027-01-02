#!/usr/bin/env python3
"""Session power actions with a visible failure path.

The power menu used to fire bare `systemctl poweroff` style commands
detached and forget them. When logind refuses or needs interactive
authorization and no polkit agent answers, the command exits with an
error nobody ever sees, so the menu looked dead while lock, a plain
IPC call, kept working.

Here every action runs in the foreground of this short script, tries
loginctl first and systemctl second, and reports the real error with
notify-send when both fail. Logout goes through hypr.py so the
Hyprland instance signature is discovered, with the classic dispatch
spelling as fallback.

Usage: power.py suspend|reboot|poweroff|logout [--dry-run]
"""
import os
import subprocess
import sys

ACTIONS = {
    "suspend": [["loginctl", "suspend"], ["systemctl", "suspend"]],
    "reboot": [["loginctl", "reboot"], ["systemctl", "reboot"]],
    "poweroff": [["loginctl", "poweroff"], ["systemctl", "poweroff"]],
}


def logout_commands():
    here = os.path.dirname(os.path.abspath(__file__))
    return [
        ["python3", os.path.join(here, "hypr.py"),
         "dispatch", "hl.dsp.exit()"],
        ["hyprctl", "dispatch", "exit"],
        ["loginctl", "terminate-session", "self"],
    ]


def commands_for(action):
    if action == "logout":
        return logout_commands()
    return ACTIONS.get(action)


def run(action, runner=subprocess.run, dry_run=False):
    commands = commands_for(action)
    if not commands:
        print(f"unknown action: {action}", file=sys.stderr)
        return 2
    errors = []
    for command in commands:
        if dry_run:
            print(" ".join(command))
            return 0
        try:
            result = runner(command, capture_output=True, text=True,
                            timeout=20)
        except (OSError, subprocess.TimeoutExpired) as exc:
            errors.append(f"{command[0]}: {exc}")
            continue
        if result.returncode == 0:
            return 0
        detail = (result.stderr or result.stdout or "").strip()
        errors.append(f"{' '.join(command)}: {detail or result.returncode}")
    message = "; ".join(errors)
    print(message, file=sys.stderr)
    try:
        runner(["notify-send", "Sirius Shell",
                f"Power action failed: {message}"],
               capture_output=True, text=True, timeout=5)
    except (OSError, subprocess.TimeoutExpired):
        pass
    return 1


def main(argv):
    dry_run = "--dry-run" in argv
    args = [a for a in argv[1:] if a != "--dry-run"]
    if len(args) != 1:
        print(__doc__.strip(), file=sys.stderr)
        return 2
    return run(args[0], dry_run=dry_run)


if __name__ == "__main__":
    sys.exit(main(sys.argv))
