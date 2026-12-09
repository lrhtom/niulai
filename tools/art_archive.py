"""Create or restore versioned art-source ZIP volumes without moving originals."""

import argparse
import hashlib
import json
from pathlib import Path
import re
import shutil
import sys
import zipfile


PROJECT = Path(__file__).resolve().parents[1]
SOURCE_DIRECTORIES = ("art/blend", "art/render", "art/lib")
VOLUME_LIMIT = 1500 * 1024 * 1024
CHUNK_SIZE = 1024 * 1024


def sha256_file(path):
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        for chunk in iter(lambda: stream.read(CHUNK_SIZE), b""):
            digest.update(chunk)
    return digest.hexdigest()


def checked_destination(relative):
    """Archive entries must stay inside the three source directories."""
    if "\\" in relative or ":" in relative:
        raise ValueError(f"Invalid archive path: {relative}")
    project_root = PROJECT.resolve()
    path = (project_root / relative).resolve()
    if not path.is_relative_to(project_root):
        raise ValueError(f"Archive path escapes project: {relative}")
    if not any(path.is_relative_to(project_root / folder) for folder in SOURCE_DIRECTORIES):
        raise ValueError(f"Unexpected source directory: {relative}")
    return path


def source_files():
    result = []
    for folder in SOURCE_DIRECTORIES:
        directory = PROJECT / folder
        if not directory.is_dir():
            raise ValueError(f"Missing source directory: {folder}")
        for path in sorted(directory.rglob("*")):
            if path.is_symlink():
                raise ValueError(f"Source symlinks are not supported: {path}")
            if (path.is_file() and "__pycache__" not in path.parts
                    and path.suffix not in {".pyc", ".pyo"}
                    and not re.search(r"\.blend\d+$", path.name)):
                result.append(path)
    return result


def create_archives(output):
    output = output.resolve()
    if output.exists() and any(output.iterdir()):
        raise ValueError("Output directory must be empty; existing archives are never overwritten.")
    if any(output.is_relative_to(PROJECT.resolve() / folder) for folder in SOURCE_DIRECTORIES):
        raise ValueError("Archive output cannot be inside an art-source directory.")
    output.mkdir(parents=True, exist_ok=True)
    groups = [[]]
    group_size = 0
    for path in source_files():
        size = path.stat().st_size
        if size > VOLUME_LIMIT:
            raise ValueError(f"Single file exceeds the volume limit: {path}")
        if groups[-1] and group_size + size > VOLUME_LIMIT:
            groups.append([])
            group_size = 0
        groups[-1].append(path)
        group_size += size

    manifest = {"format_version": 1, "source_directories": SOURCE_DIRECTORIES,
                "files": [], "volumes": []}
    for number, group in enumerate(groups, start=1):
        filename = f"niulai-art-source-{number:02d}.zip"
        volume = output / filename
        print(f"Creating {filename}: {len(group)} files", flush=True)
        with zipfile.ZipFile(volume, "w", zipfile.ZIP_DEFLATED, compresslevel=1,
                             allowZip64=True) as archive:
            for path in group:
                before = path.stat()
                relative = path.relative_to(PROJECT).as_posix()
                digest = hashlib.sha256()
                size = 0
                info = zipfile.ZipInfo.from_file(path, relative)
                info.compress_type = zipfile.ZIP_DEFLATED
                with path.open("rb") as source, archive.open(info, "w", force_zip64=True) as target:
                    for chunk in iter(lambda: source.read(CHUNK_SIZE), b""):
                        digest.update(chunk)
                        target.write(chunk)
                        size += len(chunk)
                after = path.stat()
                if (before.st_size, before.st_mtime_ns) != (after.st_size, after.st_mtime_ns):
                    raise ValueError(f"Source changed during packaging: {relative}")
                manifest["files"].append({"path": relative, "bytes": size,
                                          "sha256": digest.hexdigest(), "volume": filename})
        manifest["volumes"].append({"file": filename, "bytes": volume.stat().st_size,
                                    "sha256": sha256_file(volume)})
        print(f"Finished {filename}: {volume.stat().st_size / 1024**2:.1f} MiB", flush=True)
    manifest["total_files"] = len(manifest["files"])
    manifest["total_source_bytes"] = sum(item["bytes"] for item in manifest["files"])
    target = output / "art-source-manifest.json"
    target.write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"Manifest: {target}; {manifest['total_files']} source files", flush=True)


def restore_archives(manifest_path, archives):
    manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    if manifest.get("format_version") != 1:
        raise ValueError("Unsupported art-source manifest format.")
    entries = {item["path"]: item for item in manifest["files"]}
    if len(entries) != len(manifest["files"]):
        raise ValueError("Manifest contains duplicate file paths.")
    volume_names = [item["file"] for item in manifest["volumes"]]
    if len(volume_names) != len(set(volume_names)):
        raise ValueError("Manifest contains duplicate archive volumes.")
    if any(item["volume"] not in volume_names for item in entries.values()):
        raise ValueError("Manifest references a missing archive volume.")
    if manifest["total_files"] != len(entries) or manifest["total_source_bytes"] != sum(item["bytes"] for item in entries.values()):
        raise ValueError("Manifest totals do not match its source file entries.")
    for name in entries:
        checked_destination(name)

    # Verify every volume before writing any source file.
    for volume in manifest["volumes"]:
        if Path(volume["file"]).name != volume["file"]:
            raise ValueError("Invalid archive filename.")
        path = archives / volume["file"]
        if path.stat().st_size != volume["bytes"] or sha256_file(path) != volume["sha256"]:
            raise ValueError(f"Archive checksum mismatch: {path}")
        with zipfile.ZipFile(path) as archive:
            names = archive.namelist()
            expected = {name for name, item in entries.items() if item["volume"] == volume["file"]}
            if len(names) != len(set(names)) or set(names) != expected:
                raise ValueError(f"Archive entries do not match the manifest: {path}")
    for name, entry in entries.items():
        destination = checked_destination(name)
        if destination.exists() and (not destination.is_file() or sha256_file(destination) != entry["sha256"]):
            raise ValueError(f"Refusing to overwrite a different local file: {name}")

    for volume in manifest["volumes"]:
        with zipfile.ZipFile(archives / volume["file"]) as archive:
            for info in archive.infolist():
                entry = entries[info.filename]
                destination = checked_destination(info.filename)
                if destination.exists():
                    continue
                if info.file_size != entry["bytes"]:
                    raise ValueError(f"Unexpected source file size: {info.filename}")
                destination.parent.mkdir(parents=True, exist_ok=True)
                temporary = destination.with_name(destination.name + ".niulai-restore")
                if temporary.exists():
                    raise ValueError(f"A previous restore file exists: {temporary}")
                with archive.open(info) as source, temporary.open("xb") as target:
                    shutil.copyfileobj(source, target, CHUNK_SIZE)
                if sha256_file(temporary) != entry["sha256"]:
                    raise ValueError(f"Restored checksum mismatch; temporary file retained: {temporary}")
                temporary.replace(destination)
        print(f"Restored / verified {volume['file']}", flush=True)
    print(f"Verified {len(entries)} art source files.")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="command", required=True)
    create = commands.add_parser("create")
    create.add_argument("--output", type=Path, required=True)
    restore = commands.add_parser("restore")
    restore.add_argument("--manifest", type=Path, required=True)
    restore.add_argument("--archives", type=Path, required=True)
    args = parser.parse_args()
    try:
        if args.command == "create":
            create_archives(args.output)
        else:
            restore_archives(args.manifest, args.archives)
    except (OSError, ValueError, KeyError, zipfile.BadZipFile) as error:
        print(f"Art archive failed: {error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
