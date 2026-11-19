#!/usr/bin/env python3
"""Incrementally summarize observed bot events, without changing game saves."""
import fcntl
import json
from pathlib import Path
import re
import time

ROOT = Path(__file__).resolve().parent
START = re.compile(r'BOT_OBJECTIVE_START (.*?) character=(\S+) difficulty=(\d+)')

def update(root=ROOT):
    target = root / 'telemetry.json'
    with (root / '.telemetry.lock').open('a') as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        try:
            state = json.loads(target.read_text())
        except (OSError, ValueError):
            state = {'version': 2, 'goals': {}, 'logs': {}}
        if state.get('version') != 2:
            state = {'version': 2, 'goals': {}, 'logs': {}}
        for path in sorted((root / 'runs').glob('*/worker-*/bot.log')):
            key = str(path.relative_to(root))
            try:
                config = json.loads((path.parent / 'launch.json').read_text())
            except (OSError, ValueError):
                config = {}
            if config.get('test_seconds', 0) or config.get('replay_objective', False):
                continue
            cursor = state['logs'].setdefault(key, {'offset': 0, 'goal': None, 'closed': True})
            with path.open('rb') as log:
                if path.stat().st_size < cursor['offset']:
                    # Rotated logs are distinct sessions; don't interpret partial lines.
                    cursor.update(offset=0, goal=None, closed=True)
                log.seek(cursor['offset'])
                while True:
                    line = log.readline()
                    if not line or not line.endswith(b'\n'):
                        break
                    cursor['offset'] = log.tell()
                    text = line.decode('utf-8', errors='replace').strip()
                    match = START.search(text)
                    if match:
                        goal_id = match[1] or 'win_' + match[2]
                        goal = state['goals'].setdefault(goal_id, {'id': goal_id, 'attempts': 0, 'failed': 0, 'wins': 0, 'completions': 0, 'completion_attempts': [], 'max_wave': 0})
                        cursor.update(goal=goal_id, closed=True, pending_start=True, completed=False)
                    goal = state['goals'].get(cursor['goal'])
                    if not goal:
                        continue
                    if text == 'BOT_SCENE res://main.tscn' and cursor.get('pending_start'):
                        goal['attempts'] += 1
                        cursor.update(closed=False, pending_start=False)
                    wave = re.search(r'(?:BOT_TICK|BOT_HIT|BOT_RESTART).*?wave=(\d+)', text)
                    if wave:
                        goal['max_wave'] = max(goal['max_wave'], int(wave[1]))
                    if 'BOT_RESTART failed' in text and not cursor['closed']:
                        goal['failed'] += 1
                        cursor['closed'] = True
                    elif text.startswith('BOT_RUN_WIN') and not cursor['closed']:
                        goal['wins'] += 1
                        cursor['closed'] = True
                    elif text.startswith('BOT_OBJECTIVE_COMPLETED '):
                        completed = text.split(' ', 1)[1]
                        if completed == cursor['goal'] and not cursor.get('pending_start') and not cursor.get('completed', False):
                            goal['completions'] += 1
                            goal['completion_attempts'].append(goal['attempts'])
                            cursor.update(closed=True, completed=True)
        state['updated_at'] = time.time()
        temporary = target.with_suffix('.tmp')
        temporary.write_text(json.dumps(state, ensure_ascii=False))
        temporary.replace(target)
        return state

if __name__ == '__main__':
    update()
