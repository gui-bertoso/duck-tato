# Brotato Bot — Autonomous Automation & Auto-Achievement

A complete autonomous bot for **Brotato** (tested with version 1.1.15.4 / 1.2.0.3 and Godot 3.5). The bot automatically navigates runs, avoids enemy threats and projectiles, purchases optimized items and weapons from the shop, selects level-up upgrades, and unlocks Steam achievements autonomously.

Available both as a native **Steam Workshop Mod (ModLoader)** and as an **Isolated Multi-Instance Linux Launcher**.

---

## Key Features

- **In-Game Control Menu (`F6`):** Select character, difficulty (Danger 0 to 5, Nightmare), simulation speed (0.5× to 30×), and target objectives.
- **Automated Campaign (*Pursue pending achievements*):** Automatically detects incomplete Steam achievements, chooses compatible characters, and sequences objectives until completion.
- **Steam ↔ Game Save Synchronization:** Syncs unlocked Steam achievements with the local profile so unlocked characters and items become immediately available in-game.
- **High-Speed Simulation (0.5× to 30×):** Accelerates game physics and time scale to complete entire 20-wave runs in minutes.
- **Real-Time Developer Diagnostics (`F7`):** Displays vector prediction overlays, threat hitboxes, clearance margins, candidate trajectories, and an in-game telemetry attempt chart.
- **Quick Pause / Resume (`F8`):** Instantly toggles bot execution and game pause.
- **Multi-Instance Linux Runner (`launch.py`):** Runs up to 4 parallel game windows with isolated saves, audio muting, and inter-process objective coordination.

---

## Quick Start

### Option 1: Linux Multi-Window Launcher

With Steam running and signed in, launch the bot using:

```bash
./launch-bot.sh
```

*(Note: `Abrir-Bot.sh` is provided as a backwards-compatible alias.)*

You can also run directly with custom parameters via Python:

```bash
# Launch a campaign run at 20× speed
python3 launch.py --campaign --autostart --speed 20.0

# Launch 4 parallel worker instances
python3 launch.py --instances 4 --campaign --autostart
```

### Option 2: Steam Workshop / ModLoader Mod

1. Build the standalone package:
   ```bash
   python3 build_workshop.py
   ```
2. The package will be created at `dist/Patolizo-BrotatoBot-0.1.0.zip`.
3. Place the ZIP in your Brotato mods directory or Steam Workshop content folder:
   `~/.local/share/Steam/steamapps/workshop/content/1942280/<id>/`
4. Launch Brotato normally via Steam.
5. Press **F6** to open the menu, check **"Pursue pending achievements"**, and click **Start run**.

---

## Keyboard Shortcuts

| Shortcut | Description |
|---|---|
| **F6** | Open or close the Brotato Bot control menu |
| **F7** | Toggle the real-time vector developer diagnostics and history chart |
| **F8** | Pause or resume bot control during gameplay |

---

## Architecture & Codebase Structure

The codebase is consolidated into modular, highly legible, well-documented scripts:

### GDScript Core Modules

- **[`bot.gd`](file:///home/patolizo/Documents/GitHub/brotato-bot/bot.gd):** Core orchestrator handling the game loop, state transitions, build prioritization, shop AI, and menu automation.
- **[`movement.gd`](file:///home/patolizo/Documents/GitHub/brotato-bot/movement.gd):** Consolidated movement actuator and multi-threat vector trajectory planner. Evaluates 360-degree radial candidates with predictive collision margins.
- **[`objectives.gd`](file:///home/patolizo/Documents/GitHub/brotato-bot/objectives.gd):** Achievement catalog criteria, progress monitors, and special game-action strategies (e.g. deliberate damage, tree avoidance, weapon recycling/combining).
- **[`ui.gd`](file:///home/patolizo/Documents/GitHub/brotato-bot/ui.gd):** In-game control menu (F6) built with the game's native UI themes, fonts, and controls.
- **[`developer.gd`](file:///home/patolizo/Documents/GitHub/brotato-bot/developer.gd):** Developer HUD panel (F7), collision/trajectory visualizer overlay (`DebugWorldOverlay`), and run history bar chart (`DebugChartControl`).
- **[`history.gd`](file:///home/patolizo/Documents/GitHub/brotato-bot/history.gd):** Local metrics persistence tracking attempts, wins, and completions without external dependencies.
- **[`mod_main.gd`](file:///home/patolizo/Documents/GitHub/brotato-bot/mod_main.gd):** Brotato ModLoader integration hook.
- **[`bootstrap.gd`](file:///home/patolizo/Documents/GitHub/brotato-bot/bootstrap.gd):** Standalone SceneTree bootstrapper for CLI worker processes.

### Python Launcher & Coordination

- **[`launch.py`](file:///home/patolizo/Documents/GitHub/brotato-bot/launch.py):** Linux multi-instance process launcher with isolated save sandboxing and audio stream muting.
- **[`coordinate.py`](file:///home/patolizo/Documents/GitHub/brotato-bot/coordinate.py):** Inter-process lock manager assigning non-overlapping campaign goals across active workers.
- **[`telemetry.py`](file:///home/patolizo/Documents/GitHub/brotato-bot/telemetry.py):** Incremental log parser aggregating statistics into `telemetry.json`.
- **[`build_workshop.py`](file:///home/patolizo/Documents/GitHub/brotato-bot/build_workshop.py):** Packager creating the clean Workshop release ZIP.

---

## Validation & Verification

Run the built-in test suite to verify profile weights, keyboard shortcuts, audio control, and objective strategies:

```bash
python3 launch.py --validate-profiles --test-seconds 10 --wait
```
