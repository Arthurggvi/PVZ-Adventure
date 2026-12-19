"""Build a whitelist source snapshot with QA metadata from source_whitelist.json."""
import argparse
from datetime import datetime, timezone
import fnmatch
import hashlib
import json
import os
from pathlib import Path
import re
import tempfile
import zipfile

CODE_SUFFIXES = {".gd", ".gdshader", ".gdshaderinc", ".py"}  # 限制的是源码，不是JSON或设计文档。


def collect(root, patterns, excluded):
    selected = {}  # 相对路径去重；只收白名单实际命中的文件。
    for pattern in patterns:
        for path in root.glob(pattern):
            if not path.is_file():
                continue
            relative = path.relative_to(root).as_posix()
            if path.is_symlink() or root.resolve() not in path.resolve().parents:
                raise ValueError(f"Refuse linked or escaping file: {path}")
            if not any(fnmatch.fnmatchcase(relative, rule) for rule in excluded):
                selected[relative] = path
    for relative, path in list(selected.items()):
        uid = Path(str(path) + ".uid")  # 只保留已选源码的对应UID，不拷贝导入缓存。
        if path.suffix in {".gd", ".gdshader"} and uid.is_file():
            selected[relative + ".uid"] = uid
    return selected


def require_names(selected, expected, label):
    missing = sorted(set(expected) - set(selected))
    if missing:
        raise ValueError(f"Missing {label}: {missing}")


def runtime_assets(root):
    bank = json.loads((root / "assets/pose_meshes.json").read_text(encoding="utf-8"))
    fragments = json.loads((root / "fragments/fragment_manifest.json").read_text(encoding="utf-8"))
    names = []  # 动态文件名来自真正的pose/fragment清单，避免漏掉额外依赖。
    for pose in bank["poses"]:
        index = int(pose["id"])
        names.extend(["assets/" + pose["file"], f"assets/render_regions_{index:02d}.png"])
        names.extend(f"assets/skin_pack_{index:02d}_{pack}.png" for pack in range(4))
    names.extend("fragments/" + part["tight_file"] for part in fragments["parts"])
    return names


def check_references(root, selected):
    external = set()  # 原工程依赖只记录，不把生产实现复制成另一套。
    for relative, path in selected.items():
        if path.suffix not in {".gd", ".gdshader", ".gdshaderinc"}:
            continue
        text = path.read_text(encoding="utf-8")
        for match in re.finditer(r'(?:preload|load|#include)\s*\(?\s*"([^"]+)"', text):
            reference = match[1]
            if reference.startswith("res://"):
                external.add(reference)
            else:
                dependency = (path.parent / reference).resolve().relative_to(root.resolve()).as_posix()
                if dependency not in selected:
                    raise ValueError(f"Unpackaged dependency: {relative} -> {dependency}")
    return sorted(external)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", type=Path, default=Path(__file__).resolve().parents[1])
    parser.add_argument("--source-assets", type=Path, help="Separate original-source archive folder")
    parser.add_argument("--output-dir", type=Path)
    parser.add_argument("--name", default="joe_death_reconstruction_source")
    parser.add_argument("--force", action="store_true")
    args = parser.parse_args()
    root = args.root.resolve(); archive = (args.source_assets or root / "source_assets").resolve()
    output = (args.output_dir or root / "delivery").resolve()
    if not args.name or Path(args.name).name != args.name or args.name in (".", ".."):
        raise ValueError("Name must be a simple file stem")
    policy = json.loads((root / "tools/source_whitelist.json").read_text(encoding="utf-8"))
    install = collect(root, policy["install"], policy["exclude"])
    originals = collect(archive, policy["source_assets"], policy["exclude"])
    required = sorted(set(policy["required_install"] + runtime_assets(root)))
    require_names(install, required, "install files")
    require_names(originals, policy["required_source_assets"], "source images")
    external = check_references(root, install)
    output.mkdir(parents=True, exist_ok=True)
    names = [args.name + ".zip", args.name + "_manifest.json", args.name + "_summary.json"]
    if not args.force and any((output / name).exists() for name in names):
        raise FileExistsError("Source package exists; pass --force only when intentionally refreshing it")
    records, payload, source_paths = [], {}, {}  # 在内存中冻结本次字节，清单和ZIP始终对应同一份数据。
    groups = [("install", install, policy["install_prefix"]), ("source_assets", originals, "source_assets")]
    for category, files, prefix in groups:
        for relative, path in sorted(files.items()):
            data = path.read_bytes(); destination = prefix + "/" + relative
            row = {"path": destination, "category": category, "bytes": len(data),
                   "sha256": hashlib.sha256(data).hexdigest()}
            if path.suffix in CODE_SUFFIXES:
                row["source_lines"] = len(data.decode("utf-8").splitlines())
                if row["source_lines"] > 200:
                    raise ValueError(f"Source exceeds 200 lines: {relative} ({row['source_lines']})")
            records.append(row); payload[destination] = data; source_paths[destination] = path
    manifest = {"snapshot_utc": datetime.now(timezone.utc).isoformat(), "qa_status": policy["qa_status"],
                "preview_only": True, "production_death_hook_connected": False,
                "engine_dependency": "Original PVZ-Adventure project, Godot 4.7.2",
                "runtime_surface": "canonical pose04; rigid arms/legs/boots; rig_hinges.json",
                "material_count": 13, "receiver_groups": [8, 5],
                "render_acceptance": policy["qa_summary"], "qa_notes": policy["qa_notes"],
                "external_project_references": external, "required_install_count": len(required),
                "counts": {"install": len(install), "source_assets": len(originals),
                           "code_files": sum("source_lines" in row for row in records)},
                "excluded_patterns": policy["exclude"], "files": records}
    manifest_bytes = json.dumps(manifest, ensure_ascii=False, indent=2).encode("utf-8")
    package_readme = ("# Joe reconstruction source snapshot\n\n"
        f"QA: {policy['qa_status']}\n{policy['qa_summary']}\n\n"
        "Copy install/tests/adventure/joe_death_reconstruction into the matching original project folder.\n"
        "This archive deliberately excludes project.godot and generated review/import caches.\n"
        "source_assets is a separate authoring archive; do not copy it into the runtime folder.\n"
        "Read the installed README.md, SOURCE_MANIFEST_notes.md and docs/REBUILD.md before rebuilding.\n"
        "The D1 blueprint is historical design intent; current implementation is documented separately.\n"
        "SOURCE_MANIFEST.json hashes every included source/asset; the companion summary hashes this ZIP.\n")
    with tempfile.TemporaryDirectory(prefix=".source_package_", dir=output) as temp:
        work = Path(temp); archive_file = work / names[0]
        with zipfile.ZipFile(archive_file, "w", zipfile.ZIP_DEFLATED, compresslevel=9) as bundle:
            for destination, data in sorted(payload.items()):
                bundle.writestr(destination, data)
            bundle.writestr("SOURCE_MANIFEST.json", manifest_bytes)
            bundle.writestr("PACKAGE_README.md", package_readme.encode("utf-8"))
        # 并行制作期间若有源文件被改写，本次包停止发布，等待以最新树重新打包。
        changed = [name for name, path in source_paths.items() if path.read_bytes() != payload[name]]
        if changed:
            raise RuntimeError(f"Files changed during packaging; rerun after edits settle: {changed}")
        with zipfile.ZipFile(archive_file) as bundle:
            if bundle.testzip() is not None:
                raise RuntimeError("ZIP CRC verification failed")
            for row in records:
                if hashlib.sha256(bundle.read(row["path"])).hexdigest() != row["sha256"]:
                    raise RuntimeError("ZIP member hash mismatch")
        (work / names[1]).write_bytes(manifest_bytes)
        summary = {"qa_status": policy["qa_status"], "zip": names[0], "zip_bytes": archive_file.stat().st_size,
                   "zip_sha256": hashlib.sha256(archive_file.read_bytes()).hexdigest(),
                   "manifest": names[1], "counts": manifest["counts"], "required_install_count": len(required),
                   "max_source_lines": max(row.get("source_lines", 0) for row in records)}
        (work / names[2]).write_text(json.dumps(summary, indent=2), encoding="utf-8")
        for name in names:
            os.replace(work / name, output / name)
    print(json.dumps(summary, indent=2))


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, RuntimeError) as error:
        raise SystemExit(f"Source packaging failed: {error}")
