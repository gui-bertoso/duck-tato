#!/usr/bin/env python3
"""Assign campaign objectives to live workers under an exclusive lock."""
import argparse
import fcntl
import json
import os
from pathlib import Path
import re

ROOT = Path(__file__).resolve().parent

def live_owner(path):
    try:
        pid = int(path.read_text())
        command = Path(f'/proc/{pid}/cmdline').read_bytes()
        return pid if str(ROOT / 'bootstrap.gd').encode() in command else None
    except (OSError, ValueError):
        return None

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('action', choices=['claim', 'release', 'busy', 'list'])
    parser.add_argument('objective')
    parser.add_argument('pid', type=int)
    args = parser.parse_args()
    if not re.fullmatch(r'chal_[a-z0-9_]+', args.objective):
        parser.error('Invalid objective identifier')
    parent = ROOT / 'goal-claims'
    parent.mkdir(exist_ok=True)
    with (parent / '.lock').open('a') as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        if args.action == 'list':
            busy = []
            for entry in parent.glob('chal_*/pid'):
                owner = live_owner(entry)
                if owner is not None and owner != args.pid:
                    busy.append(entry.parent.name)
            print(json.dumps(busy))
            return 0
        folder = parent / args.objective
        path = folder / 'pid'
        owner = live_owner(path)
        if args.action == 'busy':
            return 0 if owner is not None and owner != args.pid else 1
        if args.action == 'claim':
            if owner is not None and owner != args.pid:
                return 1
            folder.mkdir(exist_ok=True)
            temporary = folder / f'pid.{os.getpid()}'
            temporary.write_text(str(args.pid))
            temporary.replace(path)
            return 0
        if owner not in (None, args.pid):
            return 1
        path.unlink(missing_ok=True)
        try:
            folder.rmdir()
        except FileNotFoundError:
            pass
    return 0

if __name__ == '__main__':
    raise SystemExit(main())
