# Brotato Bot — Linux launcher

Open `Abrir-Bot.sh` with Steam signed in, or run `python3 launch.py` from this directory. The launcher uses your existing Brotato installation (tested with 1.1.15.4). Python 3 and Linux are required for this launcher.

F6 opens the control menu, F7 opens the developer view, and F8 pauses/resumes the bot. Choose a character, difficulty and objective, then press **Start run**. Starting replaces the current run in that window. **Stop bot** restores manual movement and normal speed.

The control menu and diagnostics use the installed game's fonts, theme, panels and buttons. Bot text, character names and objective descriptions use English in this game session.

Requested speed ranges from 0.5× to 30×. The measured speed depends on CPU capacity, enemy count and the number of simultaneous windows. Movement planning runs every 0.05 simulated seconds after its movement controller has been installed. Render FPS is capped according to the selected speed to avoid unlimited rendering.

The bot accounts for character bonuses and penalties, stat gains and caps, healing restrictions, weapon scaling and item synergy. It moves, purchases, chooses upgrades and navigates menus. The game evaluates achievement conditions normally; the bot does not directly unlock achievements.

Select an objective or enable **Pursue pending achievements**. Automatic character selection picks a suitable unlocked character. The campaign moves to another loaded objective after completion and retries failed runs. Character/difficulty unlocks can require prerequisite runs. Uninstalled DLC objectives are unavailable. These strategies do not guarantee every Steam achievement or victory with every character.

## Independent windows

Use **Open windows** to launch extra runs. The total limit is four windows. New processes use silent audio, and the launcher also attempts to mute existing Brotato audio streams through PulseAudio/PipeWire.

Each worker gets a copy of the original save in `runs/<batch>/worker-N/data/Brotato/`. Workers do not overwrite the original save and do not merge their local progress back into it. Steam achievement updates still depend on Steam being connected. Preserve a worker directory if you want its local unlock progress.

To continue a stopped worker's local progress:

```bash
python3 launch.py --resume-worker /path/to/runs/batch/worker-1 --campaign --autostart
```

The launcher refuses to copy a worker it identifies as still running. Additional windows copy the original save rather than a live worker's save. Campaign goals are reserved between workers through `coordinate.py`.

Workshop mods are disabled in launcher sessions to avoid competing movement and speed controls. The launcher does not modify game installation files or Steam launch options.

## Diagnostics

F7 shows the current objective and progress, collision outlines, clearance margins, enemy/projectile predictions, candidate movements and the chosen direction. Intentional damage objectives display their own strategy. Shapes and candidate display data are constructed only while diagnostics are open.

The graph summarizes recorded starts, deaths and observed objective completions. Waves and hourglass resumes do not count as separate runs. `telemetry.py` incrementally reads worker logs, with results in `telemetry.json`. New test sessions are excluded; older sessions without test metadata may remain. Achievements earned before the available history have no retrospective attempt count.

Logs are stored in `runs/<batch>/worker-N/bot.log`.

## Workshop edition

`build_workshop.py` builds the separate native mod into `../brotato-workshop/Patolizo-BrotatoBot-0.1.0.zip`. Its clean allowlist excludes launcher tools, logs, saves, account details and extracted game resources. The Workshop edition requires no Python and uses Brotato's normal save behavior. Multiple isolated windows are available through this Linux launcher only.

See the Workshop README for installation, publishing and release limitations.

## Validation

```bash
python3 launch.py --validate-profiles --test-seconds 10 --wait
```

Release tests cover the actual Workshop ZIP loading through ModLoader, five character profiles, sixteen objective strategies, F6/F7/F8, native history persistence, duplicate-event handling, live objective previews, menu bounds and short accelerated gameplay. These tests do not establish every achievement or compatibility with other mods. The game's existing cleanup warnings also occur on timed test shutdowns; release gameplay checks inspect script errors separately.
