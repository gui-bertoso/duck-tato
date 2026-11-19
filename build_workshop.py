#!/usr/bin/env python3
"""Build a clean Workshop package from an explicit source allowlist."""

from pathlib import Path
import shutil
import zipfile

ROOT = Path(__file__).resolve().parent
DEST = ROOT / "dist"
MOD_ID = "Patolizo-BrotatoBot"

# Consolidated mod scripts included in the standalone Workshop ZIP
FILES = (
    "mod_main.gd",
    "bot.gd",
    "ui.gd",
    "i18n.gd",
    "movement.gd",
    "objectives.gd",
    "developer.gd",
    "history.gd",
)


def build_package() -> Path:
    """Copies allowlisted mod files and packages them into a ModLoader-compatible ZIP."""
    folder = DEST / "mods-unpacked" / MOD_ID
    folder.mkdir(parents=True, exist_ok=True)

    for name in FILES:
        src = ROOT / name
        if src.exists():
            shutil.copy2(src, folder / name)

    manifest_src = ROOT / "manifest.json"
    if manifest_src.exists():
        shutil.copy2(manifest_src, folder / "manifest.json")

    archive = DEST / f"{MOD_ID}-0.1.0.zip"
    with zipfile.ZipFile(archive, "w", zipfile.ZIP_DEFLATED) as package:
        for name in (*FILES, "manifest.json"):
            path = folder / name
            if path.exists():
                package.write(path, path.relative_to(DEST))

    print(f"Package built: {archive}")
    return archive


def main() -> None:
    build_package()


if __name__ == "__main__":
    main()
