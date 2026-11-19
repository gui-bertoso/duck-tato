#!/usr/bin/env python3
"""Build a clean Workshop package from an explicit source allowlist."""
from pathlib import Path
import json
import shutil
import zipfile

ROOT = Path(__file__).resolve().parent
DEST = ROOT / 'dist'
MOD_ID = 'Patolizo-BrotatoBot'
FILES = (
    'mod_main.gd',
    'bot.gd',
    'ui.gd',
    'movement.gd',
    'planner.gd',
    'objectives.gd',
    'developer.gd',
    'debug_world.gd',
    'debug_chart.gd',
    'history.gd',
)

def main():
    folder = DEST / 'mods-unpacked' / MOD_ID
    folder.mkdir(parents=True, exist_ok=True)
    for name in FILES:
        shutil.copy2(ROOT / name, folder / name)
    manifest_src = ROOT / 'manifest.json'
    if manifest_src.exists():
        shutil.copy2(manifest_src, folder / 'manifest.json')
    archive = DEST / f'{MOD_ID}-0.1.0.zip'
    with zipfile.ZipFile(archive, 'w', zipfile.ZIP_DEFLATED) as package:
        for name in (*FILES, 'manifest.json'):
            path = folder / name
            package.write(path, path.relative_to(DEST))
    print(f"Package built: {archive}")

if __name__ == '__main__':
    main()
