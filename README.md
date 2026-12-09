# Five nights at NIULAI

A Godot game combining night-shift survival, multi-floor exploration and an in-game creation engine.

[![Project checks](https://github.com/lrhtom/niulai/actions/workflows/ci.yml/badge.svg)](https://github.com/lrhtom/niulai/actions/workflows/ci.yml)

[Play / download on Game Jolt](https://gamejolt.com/games/five-nights-at-niulai/1096445) · [Issues](https://github.com/lrhtom/niulai/issues) · [Art source archives](https://github.com/lrhtom/niulai/releases)

## Features

- Monitor rooms, manage doors and lights, and survive with limited power.
- Explore multiple floors with maintenance tasks, navigation and distinct encounters.
- Use the NIULAI desktop for accounts, mail, a shop and project documents.
- Create scenes and character behavior in the built-in game editor and export a web game.
- Switch between Chinese and English; maintain five player save slots.

## Open the project

Use **Godot 4.7.1 standard**, **Git**, and **Python 3.11 or newer** for development checks.

```powershell
git clone https://github.com/lrhtom/niulai.git
cd niulai
```

Import `project.godot` in Godot. The entry is `boot.tscn`, followed by the main menu and lobby. Runtime assets are included directly in Git; the large art source archives are optional for playing or checking the game.

```powershell
$env:GODOT_BIN = 'C:\path\to\Godot_v4.7.1-stable_win64.exe'
python -m unittest discover -s tests
python tools/check_project.py
```

The checks isolate their player data, import resources, load scripts and scenes, verify startup, and run the editor undo probe. They do not test visual appearance. The existing headless audio and dummy-renderer shutdown errors are matched narrowly, retained in logs and tracked in [issue #4](https://github.com/lrhtom/niulai/issues/4). Other engine and script errors fail the checks.

## Source map

| Path | Responsibility |
| --- | --- |
| `code/global.gd`, `code/players_data.gd` | Shared gameplay state and persistent player accounts |
| `main.tscn`, `floor_scene/`, `code/floor*/` | Night survival and floor-specific gameplay |
| `code/os/`, `niulai_os.tscn` | In-game desktop applications |
| `code/engine/`, `engine_web/` | Creation tools and exported web-game runtime |
| `2d/`, `3d/`, `audio/`, `i18n/` | Runtime assets and localization |
| `art/script/`, `art/svg/` | Art generation, processing and development probes |
| `tools/`, `.github/` | Repository checks and collaboration workflows |

## Development and releases

See [CONTRIBUTING.md](CONTRIBUTING.md) for the branch and review process, [project management](docs/PROJECT_MANAGEMENT.md) for priorities and acceptance criteria, and [art source recovery](docs/ART_SOURCES.md) for the versioned cloud archives.

Source visibility does not grant a new blanket license to the code or artwork. Existing third-party notices and source restrictions are retained in [NOTICE.md](NOTICE.md), [artwork sources](art/lib/LICENSES.md), and [audio sources](audio/SOURCES.md).
