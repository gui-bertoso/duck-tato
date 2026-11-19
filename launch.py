#!/usr/bin/env python3
"""Launch independent Brotato bot processes without editing the Steam installation."""
import argparse
import fcntl
import json
import os
from pathlib import Path
import shutil
import subprocess
import time
import uuid
import telemetry

ROOT = Path(__file__).resolve().parent
DEFAULT_GAME = Path.home() / '.local/share/Steam/steamapps/common/Brotato'

def mute_existing_windows():
    """Mute Brotato streams only; new workers use the silent audio driver."""
    if not shutil.which('pactl'):
        return
    try:
        result = subprocess.run(['pactl', '-f', 'json', 'list', 'sink-inputs'],
                                capture_output=True, text=True, timeout=3, check=True)
        for stream in json.loads(result.stdout):
            props = stream.get('properties', {})
            if props.get('application.process.binary') != 'Brotato.x86_64':
                continue
            subprocess.run(['pactl', 'set-sink-input-mute', str(stream['index']), '1'],
                           capture_output=True, timeout=3, check=True)
            print(f"Brotato audio muted on stream {stream['index']}", flush=True)
    except (OSError, subprocess.SubprocessError, ValueError) as error:
        print(f'Could not mute an existing audio stream: {error}', flush=True)

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--game-dir', type=Path, default=DEFAULT_GAME)
    parser.add_argument('--instances', type=int, choices=range(1, 5), default=1)
    parser.add_argument('--character-id', default='')
    parser.add_argument('--objective-id', default='')
    parser.add_argument('--difficulty', type=int, choices=range(7), default=0)
    parser.add_argument('--speed', type=float, default=1.0)
    parser.add_argument('--mute-existing', action='store_true')
    parser.add_argument('--autostart', action='store_true')
    parser.add_argument('--test-seconds', type=float, default=0)
    parser.add_argument('--wait', action='store_true')
    parser.add_argument('--screenshot', type=Path)
    parser.add_argument('--validate-profiles', action='store_true')
    parser.add_argument('--campaign', action='store_true')
    parser.add_argument('--developer', action='store_true')
    parser.add_argument('--resume-worker', type=Path, help='Continue using a stopped worker data directory')
    parser.add_argument('--replay-objective', action='store_true', help='Replay an already completed objective for strategy testing')
    args = parser.parse_args()
    mute_existing_windows()
    if args.mute_existing:
        return 0
    if not 0.5 <= args.speed <= 30:
        parser.error('--speed must be between 0.5 and 30')
    game = args.game_dir.resolve()
    if not (game / 'Brotato.x86_64').is_file():
        parser.error(f'Brotato executable missing: {game}')
    lock = (ROOT / '.launch.lock').open('w')
    fcntl.flock(lock, fcntl.LOCK_EX)
    active = 0
    for pid_file in (ROOT / 'runs').glob('*/worker-*/pid'):
        try:
            pid = int(pid_file.read_text())
            cmdline = Path(f'/proc/{pid}/cmdline').read_bytes()
            if str(ROOT / 'bootstrap.gd').encode() in cmdline:
                active += 1
        except (OSError, ValueError):
            pass
    if active + args.instances > 4:
        parser.error(f'{active} bot windows already open; the total limit is 4')
    # Every invocation gets fresh data folders; completed workers remain available.
    batch = ROOT / 'runs' / (time.strftime('%Y%m%d-%H%M%S') + '-' + uuid.uuid4().hex[:6])
    batch.mkdir(parents=True)
    source = Path(os.environ.get('XDG_DATA_HOME', str(Path.home() / '.local/share'))) / 'Brotato'
    # Do not seed additional windows from another worker's live save.
    if os.environ.get('BROTATO_ORIGINAL_SAVE'):
        source = Path(os.environ['BROTATO_ORIGINAL_SAVE'])
    if args.resume_worker:
        worker = args.resume_worker.resolve()
        if not (worker / "data" / "Brotato").is_dir():
            parser.error("--resume-worker must point to a worker-N folder with data/Brotato")
        try:
            previous_pid = int((worker / "pid").read_text())
            if str(ROOT / "bootstrap.gd").encode() in Path(f"/proc/{previous_pid}/cmdline").read_bytes():
                parser.error("Cannot copy a live worker save; stop that window first")
        except (OSError, ValueError):
            pass
        source = worker / "data" / "Brotato"
    telemetry.update(ROOT)
    children = []
    for i in range(args.instances):
        folder = batch / f'worker-{i + 1}'
        data = folder / 'data'
        data.mkdir(parents=True)
        if source.is_dir():
            shutil.copytree(source, data / 'Brotato', ignore=shutil.ignore_patterns('logs', 'shader_cache'))
        env = os.environ.copy()
        env.update(XDG_DATA_HOME=str(data), SteamAppId='1942280', SteamGameId='1942280',
                   BROTATO_BOT_ROOT=str(ROOT), BROTATO_WORKER=str(i + 1),
                   BROTATO_CHARACTER=str(i), BROTATO_CHARACTER_ID=args.character_id, BROTATO_OBJECTIVE_ID=args.objective_id,
                   BROTATO_DIFFICULTY=str(args.difficulty), BROTATO_SPEED=str(args.speed),
                   BROTATO_TEST_SECONDS=str(args.test_seconds),
                   BROTATO_AUTOSTART='1' if args.autostart else '0',
                   BROTATO_ORIGINAL_SAVE=str(source),
                   BROTATO_SCREENSHOT=str(args.screenshot.resolve()) if args.screenshot else '',
                   BROTATO_VALIDATE='1' if args.validate_profiles else '0',
                   BROTATO_REPLAY_OBJECTIVE='1' if args.replay_objective else '0',
                   BROTATO_CAMPAIGN='1' if args.campaign else '0',
                   BROTATO_DEVELOPER='1' if args.developer else '0')
        # Run the installed executable so its native library and Workshop paths stay valid.
        command = ['stdbuf', '-oL', '-eL', str(game / 'Brotato.x86_64'), '--main-pack', str(game / 'Brotato.pck'),
                   '--script', str(ROOT / 'bootstrap.gd'), '--windowed', '--resolution', '1100x760',
                   '--position', f'{40 + i * 70},{50 + i * 60}', '--disable-mods', '--audio-driver', 'Dummy']
        (folder / "launch.json").write_text(json.dumps({"test_seconds":args.test_seconds,"replay_objective":args.replay_objective,"campaign":args.campaign}))
        log_path = folder / 'bot.log'
        with log_path.open('w') as log:
            child = subprocess.Popen(command, cwd=game, env=env, stdout=log, stderr=subprocess.STDOUT, start_new_session=True)
        (folder / "pid").write_text(str(child.pid))
        children.append(child)
        print(f'Window {i + 1}: PID {child.pid}, log {log_path}', flush=True)
    fcntl.flock(lock, fcntl.LOCK_UN)
    lock.close()
    if args.wait:
        return max(child.wait() for child in children)
    return 0

if __name__ == '__main__':
    raise SystemExit(main())
