#!/usr/bin/env python3
"""Assign campaign objectives to live workers under an exclusive lock."""

import argparse
import fcntl
import json
import os
from pathlib import Path
import re
from typing import Optional

ROOT = Path(__file__).resolve().parent


def live_owner(path: Path) -> Optional[int]:
    """Checks whether the process ID recorded in path is currently running the bot."""
    try:
        pid = int(path.read_text().strip())
        command = Path(f"/proc/{pid}/cmdline").read_bytes()
        return pid if str(ROOT / "bootstrap.gd").encode() in command else None
    except (OSError, ValueError):
        return None


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=["claim", "release", "busy", "list"])
    parser.add_argument("objective", help="Objective identifier (e.g. chal_hoarder)")
    parser.add_argument("pid", type=int, help="Caller process ID")
    args = parser.parse_args()

    if not re.fullmatch(r"chal_[a-z0-9_]+", args.objective):
        parser.error(f"Invalid objective identifier: {args.objective}")

    parent = ROOT / "goal-claims"
    parent.mkdir(exist_ok=True)

    with (parent / ".lock").open("a") as lock_file:
        fcntl.flock(lock_file, fcntl.LOCK_EX)

        if args.action == "list":
            busy_goals = []
            for entry in parent.glob("chal_*/pid"):
                owner = live_owner(entry)
                if owner is not None and owner != args.pid:
                    busy_goals.append(entry.parent.name)
            print(json.dumps(busy_goals))
            return 0

        folder = parent / args.objective
        pid_file = folder / "pid"
        owner = live_owner(pid_file)

        if args.action == "busy":
            return 0 if (owner is not None and owner != args.pid) else 1

        if args.action == "claim":
            if owner is not None and owner != args.pid:
                return 1
            folder.mkdir(exist_ok=True)
            temporary = folder / f"pid.{os.getpid()}"
            temporary.write_text(str(args.pid))
            temporary.replace(pid_file)
            return 0

        # Action: release
        if owner not in (None, args.pid):
            return 1

        pid_file.unlink(missing_ok=True)
        try:
            folder.rmdir()
        except OSError:
            pass

    return 0


if __name__ == "__main__":
    raise SystemExit(main())
