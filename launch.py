#!/usr/bin/env python3
"""Launch independent Brotato bot processes on Linux without modifying the Steam installation."""

import argparse
import fcntl
import json
import os
from pathlib import Path
import shutil
import subprocess
import time
from typing import List, Optional
import uuid

import telemetry

ROOT = Path(__file__).resolve().parent
DEFAULT_GAME = Path.home() / ".local/share/Steam/steamapps/common/Brotato"


def mute_existing_windows() -> None:
    """Mute existing Brotato PulseAudio/PipeWire audio streams.
    
    New worker instances use the Godot dummy audio driver to operate silently.
    """
    if not shutil.which("pactl"):
        return

    try:
        result = subprocess.run(
            ["pactl", "-f", "json", "list", "sink-inputs"],
            capture_output=True,
            text=True,
            timeout=3,
            check=True
        )

        for stream in json.loads(result.stdout):
            props = stream.get("properties", {})
            if props.get("application.process.binary") != "Brotato.x86_64":
                continue

            subprocess.run(
                ["pactl", "set-sink-input-mute", str(stream["index"]), "1"],
                capture_output=True,
                timeout=3,
                check=True
            )
            print(f"Brotato audio muted on sink-input {stream['index']}", flush=True)

    except (OSError, subprocess.SubprocessError, ValueError) as error:
        print(f"Could not mute an existing audio stream: {error}", flush=True)


def parse_arguments() -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description=__doc__,
        formatter_class=argparse.ArgumentDefaultsHelpFormatter
    )

    parser.add_argument(
        "--game-dir",
        type=Path,
        default=DEFAULT_GAME,
        help="Path to the installed Brotato game directory"
    )
    parser.add_argument(
        "--instances",
        type=int,
        choices=range(1, 5),
        default=1,
        help="Number of parallel bot windows to launch (1 to 4)"
    )
    parser.add_argument(
        "--character-id",
        default="",
        help="Specific character identifier to select"
    )
    parser.add_argument(
        "--objective-id",
        default="",
        help="Specific achievement or challenge identifier"
    )
    parser.add_argument(
        "--difficulty",
        type=int,
        choices=range(7),
        default=0,
        help="Danger level (0 to 5) or Nightmare (6)"
    )
    parser.add_argument(
        "--speed",
        type=float,
        default=1.0,
        help="Game simulation speed multiplier (0.5 to 30.0)"
    )
    parser.add_argument(
        "--mute-existing",
        action="store_true",
        help="Mute running Brotato audio streams and exit"
    )
    parser.add_argument(
        "--autostart",
        action="store_true",
        help="Start gameplay immediately upon launch"
    )
    parser.add_argument(
        "--campaign",
        action="store_true",
        help="Enable automatic progression through pending achievements"
    )
    parser.add_argument(
        "--developer",
        action="store_true",
        help="Open the real-time F7 developer view on startup"
    )
    parser.add_argument(
        "--test-seconds",
        type=float,
        default=0.0,
        help="Automatically exit after this duration in seconds (for validation tests)"
    )
    parser.add_argument(
        "--wait",
        action="store_true",
        help="Block until all spawned processes terminate"
    )
    parser.add_argument(
        "--screenshot",
        type=Path,
        help="Capture and save an in-game screenshot to this path"
    )
    parser.add_argument(
        "--validate-profiles",
        action="store_true",
        help="Run self-tests verifying character build weights and shortcut toggles"
    )
    parser.add_argument(
        "--resume-worker",
        type=Path,
        help="Continue using an existing worker data directory"
    )
    parser.add_argument(
        "--replay-objective",
        action="store_true",
        help="Replay an already completed objective for testing"
    )

    return parser.parse_args()


def main() -> int:
    args = parse_arguments()

    mute_existing_windows()
    if args.mute_existing:
        return 0

    if not (0.5 <= args.speed <= 30.0):
        raise SystemExit("Error: --speed must be between 0.5 and 30.0")

    game = args.game_dir.resolve()
    game_executable = game / "Brotato.x86_64"
    if not game_executable.is_file():
        raise SystemExit(f"Error: Brotato executable missing at {game_executable}")

    # Acquire launcher lock to ensure safe worker count tracking
    lock_file = (ROOT / ".launch.lock").open("w")
    fcntl.flock(lock_file, fcntl.LOCK_EX)

    active_count = 0
    for pid_file in (ROOT / "runs").glob("*/worker-*/pid"):
        try:
            pid = int(pid_file.read_text().strip())
            cmdline = Path(f"/proc/{pid}/cmdline").read_bytes()
            if str(ROOT / "bootstrap.gd").encode() in cmdline:
                active_count += 1
        except (OSError, ValueError):
            pass

    if active_count + args.instances > 4:
        fcntl.flock(lock_file, fcntl.LOCK_UN)
        lock_file.close()
        raise SystemExit(
            f"Error: {active_count} bot windows are already active. Total allowed limit is 4."
        )

    # Prepare batch run directory
    timestamp = time.strftime("%Y%m%d-%H%M%S")
    batch = ROOT / "runs" / f"{timestamp}-{uuid.uuid4().hex[:6]}"
    batch.mkdir(parents=True, exist_ok=True)

    default_data_home = Path(os.environ.get("XDG_DATA_HOME", str(Path.home() / ".local/share")))
    source_save = default_data_home / "Brotato"

    if os.environ.get("BROTATO_ORIGINAL_SAVE"):
        source_save = Path(os.environ["BROTATO_ORIGINAL_SAVE"])

    if args.resume_worker:
        worker_dir = args.resume_worker.resolve()
        worker_save = worker_dir / "data" / "Brotato"
        if not worker_save.is_dir():
            raise SystemExit(f"Error: --resume-worker must point to a worker folder containing data/Brotato: {worker_dir}")

        try:
            previous_pid = int((worker_dir / "pid").read_text().strip())
            cmd = Path(f"/proc/{previous_pid}/cmdline").read_bytes()
            if str(ROOT / "bootstrap.gd").encode() in cmd:
                raise SystemExit("Error: Cannot copy a live worker save; stop that window first.")
        except (OSError, ValueError):
            pass

        source_save = worker_save

    telemetry.update(ROOT)

    children: List[subprocess.Popen] = []

    for i in range(args.instances):
        worker_folder = batch / f"worker-{i + 1}"
        worker_data = worker_folder / "data"
        worker_data.mkdir(parents=True, exist_ok=True)

        if source_save.is_dir():
            shutil.copytree(
                source_save,
                worker_data / "Brotato",
                ignore=shutil.ignore_patterns("logs", "shader_cache")
            )

        env = os.environ.copy()
        env.update(
            XDG_DATA_HOME=str(worker_data),
            SteamAppId="1942280",
            SteamGameId="1942280",
            BROTATO_BOT_ROOT=str(ROOT),
            BROTATO_WORKER=str(i + 1),
            BROTATO_CHARACTER=str(i),
            BROTATO_CHARACTER_ID=args.character_id,
            BROTATO_OBJECTIVE_ID=args.objective_id,
            BROTATO_DIFFICULTY=str(args.difficulty),
            BROTATO_SPEED=str(args.speed),
            BROTATO_TEST_SECONDS=str(args.test_seconds),
            BROTATO_AUTOSTART="1" if args.autostart else "0",
            BROTATO_ORIGINAL_SAVE=str(source_save),
            BROTATO_SCREENSHOT=str(args.screenshot.resolve()) if args.screenshot else "",
            BROTATO_VALIDATE="1" if args.validate_profiles else "0",
            BROTATO_REPLAY_OBJECTIVE="1" if args.replay_objective else "0",
            BROTATO_CAMPAIGN="1" if args.campaign else "0",
            BROTATO_DEVELOPER="1" if args.developer else "0"
        )

        # Build game execution command with line-buffering and silent audio driver
        command = [
            "stdbuf", "-oL", "-eL",
            str(game / "Brotato.x86_64"),
            "--main-pack", str(game / "Brotato.pck"),
            "--script", str(ROOT / "bootstrap.gd"),
            "--windowed",
            "--resolution", "1100x760",
            "--position", f"{40 + i * 70},{50 + i * 60}",
            "--disable-mods",
            "--audio-driver", "Dummy"
        ]

        launch_meta = {
            "test_seconds": args.test_seconds,
            "replay_objective": args.replay_objective,
            "campaign": args.campaign
        }
        (worker_folder / "launch.json").write_text(json.dumps(launch_meta, indent=2))

        log_path = worker_folder / "bot.log"
        with log_path.open("w") as log_file:
            child = subprocess.Popen(
                command,
                cwd=game,
                env=env,
                stdout=log_file,
                stderr=subprocess.STDOUT,
                start_new_session=True
            )

        (worker_folder / "pid").write_text(str(child.pid))
        children.append(child)
        print(f"Window {i + 1}: PID {child.pid}, log -> {log_path}", flush=True)

    fcntl.flock(lock_file, fcntl.LOCK_UN)
    lock_file.close()

    if args.wait:
        return max(child.wait() for child in children)

    return 0


if __name__ == "__main__":
    raise SystemExit(main())
