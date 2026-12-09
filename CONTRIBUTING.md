# Contributing

Readable code, safety and maintainability take priority over compact syntax or small performance gains.

1. Open an issue describing the problem or intended behavior, module and acceptance criteria.
2. Create a short-lived branch such as `codex/12-save-recovery` from `main`.
3. Keep each pull request focused on one task. Describe behavior, validation and remaining limitations.
4. Run `python tools/check_project.py` with Godot 4.7.1 before requesting review.
5. Use squash merge after checks pass. Delete the merged feature branch.

Commit source assets together with their `.uid` and `.import` metadata. Keep `.godot/`, player saves, caches, local captures and Blender automatic backups out of Git. Keep text scenes and SVG files as text; keep binary runtime assets below the 100 MiB GitHub file limit and use versioned Release archives for larger source files.

Coordinate ownership before editing the same `.tscn` or `.blend` file. Include screenshots or a short recording when a change affects appearance or interaction.

Never change the project name or user-data location as part of a test. Use `art/script/run_isolated.py` for existing probes and set `GODOT_BIN` when the executable is outside the legacy local path. `NIULAI_TEST_ROOT` selects a dedicated test root for CI.

For a game release, use a `v...` tag matching `application/config/version`. The Windows file and product versions use the same version with a fourth numeric component. Verify the exported game manually before distributing it.
