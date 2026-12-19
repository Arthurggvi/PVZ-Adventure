"""制作一次共享的录制快照。所有运行资源均为独立副本，不链接正式文件。"""
from pathlib import Path
from concurrent.futures import ThreadPoolExecutor
import argparse
import hashlib
import json
import os
import shutil
import subprocess
import uuid

from artifact import atomic_json
from owned_process import run_owned
from recording_profile import private_profile

# 只排除开发工具及历史临时产物；未跟踪但已实装的 assets 同样复制。
EXCLUDED = {".git", ".agents", ".godot", "_review", "test", "tests", "docs",
            "readme_show", "tools", "android", ".vscode"}
CACHE_FILES = ("global_script_class_cache.cfg", "uid_cache.bin", "scene_groups_cache.cfg")


def entries(source: Path):
    """枚举独立快照所需文件和已有导入缓存。拒绝跨目录链接。"""
    for current, dirs, files in os.walk(source, followlinks=False):
        base = Path(current)
        rel = base.relative_to(source)
        if rel == Path("."):
            dirs[:] = [d for d in dirs if d not in EXCLUDED]
        for d in dirs:
            child = base / d
            if child.is_symlink() or os.path.isjunction(child):
                raise ValueError(f"linked source directory: {child}")
        for name in files:
            path = base / name
            if path.is_symlink():
                raise ValueError(f"linked source file: {path}")
            st = path.stat()
            yield (path.relative_to(source).as_posix(), st.st_size, st.st_mtime_ns)
    cache = source / ".godot"
    for name in CACHE_FILES:
        p = cache / name
        if p.is_file():
            st = p.stat()
            yield (p.relative_to(source).as_posix(), st.st_size, st.st_mtime_ns)
    imported = cache / "imported"
    if imported.is_dir():
        for p in imported.rglob("*"):
            if p.is_file():
                st = p.stat()
                yield (p.relative_to(source).as_posix(), st.st_size, st.st_mtime_ns)


def copy_entry(source, target, entry):
    """复制后核对源元数据，拒绝正在被编辑器重写的文件。"""
    rel, size, mtime = entry
    src, dst = source / rel, target / rel
    dst.parent.mkdir(parents=True, exist_ok=True)
    shutil.copy2(src, dst)
    st = src.stat()
    if (st.st_size, st.st_mtime_ns) != (size, mtime):
        raise RuntimeError(f"source changed during snapshot: {src}")


def prepare(source: Path, workspace: Path, overlay: Path | None, engine: Path | None):
    """单次复制，封存后才发布快照；不覆盖已有快照。"""
    source = source.resolve(strict=True)
    workspace = workspace.resolve()
    if workspace.is_relative_to(source) or source.is_relative_to(workspace):
        raise ValueError("recording workspace must be outside source project")
    if not (source / "project.godot").is_file():
        raise FileNotFoundError("project.godot")
    workspace.mkdir(parents=True, exist_ok=True)
    dest = workspace / "game"
    if dest.exists():
        raise FileExistsError("use a new workspace for a new source snapshot")
    files = sorted(entries(source))
    estimate = sum(x[1] for x in files)
    if shutil.disk_usage(workspace).free < estimate + 20 * 1024**3:
        raise RuntimeError("insufficient disk space for a private snapshot and reserve")
    temp = workspace / ("snapshot-" + uuid.uuid4().hex)
    temp.mkdir()
    try:
        # 单次复制一次；不会为每个录制进程复制贴图、音频及导入缓存。
        with ThreadPoolExecutor(max_workers=8) as pool:
            list(pool.map(lambda item: copy_entry(source, temp, item), files))
        if sorted(entries(source)) != files:
            raise RuntimeError("source changed; rebuild the snapshot")
        # 导演脚本只能添加到 film 目录，禁止通过 overlay 替换正式脚本。
        if overlay:
            shutil.copytree(overlay.resolve(strict=True), temp / "film", dirs_exist_ok=False)
        gate = temp / "scripts/persistence/local_writer_gate.gd"
        if not gate.is_file():
            raise RuntimeError("recording writer adapter is incompatible with this project")
        shutil.copy2(Path(__file__).with_name("recording_gate.gd"), gate)
        if engine:
            # 可选导入仅在新快照中发生；先完成再启动并行录制。
            _, env = private_profile(workspace, "import")
            run_owned([engine, "--headless", "--path", temp, "--editor", "--import"],
                      workspace / "logs/import.log", 1800, env=env,
                      log_limit=32*1024**2)
        head = subprocess.check_output(["git", "-C", str(source), "rev-parse", "HEAD"],
                                       text=True).strip()
        identity = hashlib.sha256(json.dumps(files, separators=(",", ":")).encode()).hexdigest()
        report = {"schema": 1, "source": str(source), "git_head": head,
                  "source_identity": identity, "files": len(files), "source_bytes": estimate,
                  "recording_gate_sha256": hashlib.sha256(gate.read_bytes()).hexdigest()}
        atomic_json(temp / ".recording_snapshot.json", report)
        os.replace(temp, dest)
        atomic_json(workspace / "snapshot.json", report)
        print(json.dumps(report), flush=True)
    except BaseException:
        # 仅清理由本次调用创建的未发布快照，不触碰正式项目和既有录像。
        if temp.exists():
            shutil.rmtree(temp)
        raise


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    parser.add_argument("workspace", type=Path)
    parser.add_argument("--overlay", type=Path)
    parser.add_argument("--engine", type=Path)
    args = parser.parse_args()
    prepare(args.source, args.workspace, args.overlay, args.engine)
