"""Check repository assets and run Godot probes with isolated player data."""

import argparse
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile


PROJECT = Path(__file__).resolve().parents[1]
BINARY_EXTENSIONS = {".png", ".jpg", ".jpeg", ".webp", ".gif", ".glb", ".bin",
                     ".wav", ".ogg", ".mp3", ".m4a", ".hdr", ".ttf", ".otf", ".ico"}
SECRET_PATTERNS = [re.compile(r"github_pat_[A-Za-z0-9_]{30,}"),
                   re.compile(r"gh[pousr]_[A-Za-z0-9]{30,}"),
                   re.compile(r"-----BEGIN (?:RSA |EC |OPENSSH )?PRIVATE KEY-----")]
TEXT_EXTENSIONS = {".gd", ".gdshader", ".tscn", ".tres", ".godot", ".cfg", ".json",
                   ".py", ".md", ".yml", ".yaml", ".js", ".html", ".css", ".svg"}


def git(*arguments, input_bytes=None):
    result = subprocess.run(["git", *arguments], cwd=PROJECT, input=input_bytes,
                            capture_output=True, check=True)
    return result.stdout


def check_repository():
    names = sorted(set(name for name in git("ls-files", "--cached", "--others",
                                           "--exclude-standard", "-z").decode("utf-8").split("\0") if name))
    attributes = git("check-attr", "--stdin", "-z", "filter",
                     input_bytes=("\0".join(names) + "\0").encode("utf-8")).decode("utf-8").split("\0")
    filters = {attributes[index]: attributes[index + 2]
               for index in range(0, len(attributes) - 1, 3)}
    errors = []
    asset_bytes = 0
    for name in names:
        path = PROJECT / name
        if not path.is_file():
            errors.append(f"Tracked file missing: {name}")
            continue
        if any(part in {".godot", "__pycache__"} for part in path.relative_to(PROJECT).parts):
            errors.append(f"Generated cache tracked: {name}")
        size = path.stat().st_size
        is_lfs = filters.get(name) == "lfs"
        if path.suffix.lower() in BINARY_EXTENSIONS:
            asset_bytes += size
        if size > 100 * 1024**2 and not is_lfs:
            errors.append(f"Ordinary Git file exceeds 100 MiB: {name}")
        if is_lfs:
            with path.open("rb") as stream:
                if stream.read(80).startswith(b"version https://git-lfs.github.com/spec/v1"):
                    errors.append(f"LFS content missing; run git lfs pull: {name}")
        if path.suffix.lower() in TEXT_EXTENSIONS:
            content = path.read_text(encoding="utf-8-sig", errors="replace")
            if any(pattern.search(content) for pattern in SECRET_PATTERNS):
                errors.append(f"Possible credential in {name}; inspect before publishing")
            if path.suffix in {".tscn", ".tres"} or name == "project.godot":
                for target in re.findall(r'"\*?res://([^"\r\n]+)"', content):
                    if not (PROJECT / target).is_file():
                        errors.append(f"Missing resource in {name}: {target}")
    for error in errors:
        print("[repository] FAIL", error)
    print(f"[repository] files={len(names)} runtime assets={asset_bytes / 1024**3:.3f} GiB errors={len(errors)}")
    return not errors


def run_engine(engine, name, arguments, environment, logs, timeout, expected_marker=None):
    command = [str(engine), "--headless", "--audio-driver", "Dummy", "--path", str(PROJECT), *arguments]
    result = subprocess.run(command, cwd=PROJECT, env=environment, capture_output=True,
                            text=True, encoding="utf-8", errors="replace", timeout=timeout)
    output = result.stdout + "\n" + result.stderr
    (logs / f"{name}.log").write_text(output, encoding="utf-8")
    error_lines = [line for line in output.splitlines()
                   if line.startswith(("ERROR:", "SCRIPT ERROR:"))]
    known_cleanup = False
    known_dummy_cleanup = False
    if name == "startup":
        held_resources = re.findall(r"Resource still in use: (.*?) \(", output)
        known_cleanup = bool(held_resources) and set(held_resources) == {"res://audio/scene_audio/gate.mp3"}
        if known_cleanup:
            error_lines = [line for line in error_lines
                           if not re.match(r"ERROR: 1 resources still in use at exit[.( ]", line)]
        # Godot 4.7.1's headless renderer can report this exact shutdown pair.
        # Match the renderer and its stack location; unrelated null/texture errors still fail.
        dummy_pattern = r"^ERROR: \d+ RID allocations of type 'PN13RendererDummy14TextureStorage12DummyTextureE' were leaked at exit\.$"
        known_dummy_cleanup = ("texture_2d_initialize (./servers/rendering/dummy/storage/texture_storage.h:85)" in output
                               and any(re.match(dummy_pattern, line) for line in error_lines))
        if known_dummy_cleanup:
            error_lines = [line for line in error_lines
                           if line != 'ERROR: Parameter "t" is null.' and not re.match(dummy_pattern, line)]
    passed = result.returncode == 0 and not error_lines
    if expected_marker and expected_marker not in output:
        passed = False
    print(f"[{name}] {'PASS' if passed else 'FAIL'}; log: {logs / (name + '.log')}")
    if known_cleanup:
        print("[startup] KNOWN ISSUE: gate.mp3 remains referenced at process exit; see the audio cleanup issue.")
    if known_dummy_cleanup:
        print("[startup] KNOWN ISSUE: Godot 4.7.1 dummy-renderer exit cleanup; tracked in issue #4.")
    for line in output.splitlines():
        if line.startswith(("[resources]", "[startup]", "[undo] FAIL")):
            print(line)
    if not passed:
        for line in error_lines[:20]:
            print(line)
    return passed


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", default=os.environ.get("GODOT_BIN"))
    parser.add_argument("--static-only", action="store_true")
    parser.add_argument("--skip-import", action="store_true")
    args = parser.parse_args()
    if not check_repository():
        return 1
    if args.static_only:
        return 0
    engine = args.godot or shutil.which("godot") or shutil.which("godot4")
    if not engine or not Path(engine).is_file():
        print("Set GODOT_BIN or --godot to the Godot 4.7.1 executable.", file=sys.stderr)
        return 2
    version = subprocess.run([engine, "--version"], capture_output=True, text=True, check=True).stdout.strip()
    if not version.startswith("4.7.1."):
        print(f"Expected Godot 4.7.1; found {version}", file=sys.stderr)
        return 2
    logs = PROJECT / ".build" / "checks"
    logs.mkdir(parents=True, exist_ok=True)
    stages = []
    if not args.skip_import:
        stages.append(("import", ["--editor", "--import", "--quit"], 600, None))
    stages.extend([
        ("resources", ["--script", "res://tools/ci/resource_check.gd"], 180, "failed=0"),
        ("startup", ["--verbose", "--max-fps", "60", "--script", "res://tools/ci/startup_check.gd"], 60, "[startup] PASS boot -> gate"),
        ("undo", ["--script", "res://art/script/promo/_probe_engine_undo.gd"], 60, "[undo] PASS"),
    ])
    results = {}
    with tempfile.TemporaryDirectory(prefix="niulai-check-") as temporary:
        root = Path(temporary) / "niulai_probe"
        root.mkdir()
        environment = os.environ.copy()
        environment.update({"APPDATA": str(root), "XDG_DATA_HOME": str(root / "data"),
                            "XDG_CONFIG_HOME": str(root / "config"), "XDG_CACHE_HOME": str(root / "cache")})
        for name, arguments, timeout, marker in stages:
            try:
                results[name] = run_engine(engine, name, arguments, environment, logs, timeout, marker)
            except subprocess.TimeoutExpired:
                print(f"[{name}] FAIL timed out after {timeout} seconds")
                results[name] = False
            if not results[name]:
                break
    (logs / "summary.json").write_text(json.dumps(results, indent=2) + "\n", encoding="utf-8")
    return 0 if all(results.values()) else 1


if __name__ == "__main__":
    sys.exit(main())
