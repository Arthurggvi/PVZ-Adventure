"""Run real lab and SaveService in a disposable project with its own writer lock and user data."""
import argparse
import os
from pathlib import Path
import sys
import shutil
import subprocess
import tempfile

# 支持直接运行本文件，各入口共用同一套隔离目录和超时管理。
sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "tools"))
from isolated_godot import run_isolated

ROOT = Path(__file__).resolve().parents[2]
RESOURCES = ("assets", "animation", "data", "level_game_para", "resources",
             "scenes", "shaders", "shader_material", "addons", "test", "tools")

def link_directory(source, target):
    """Only link immutable resource directories; never link user data or scripts."""
    if os.name == "nt":
        subprocess.run(["cmd", "/c", "mklink", "/J", str(target), str(source)],
                       check=True, stdout=subprocess.DEVNULL)
    else:
        target.symlink_to(source, target_is_directory=True)

def make_fixture(work):
    """复制代码和类索引，快照与正式工程共用原版写入门。"""
    project = work / "project"
    project.mkdir()
    for name in ("scripts", "tests"):
        shutil.copytree(ROOT / name, project / name)
    for name in RESOURCES:
        if (ROOT / name).is_dir():
            link_directory(ROOT / name, project / name)
    for name in ("project.godot", "default_bus_layout.tres", "icon.svg", "icon.svg.import", "pvz_icon.ico", "pvz_icon.ico.import"):
        if (ROOT / name).is_file():
            shutil.copy2(ROOT / name, project / name)
    cache = project / ".godot"
    cache.mkdir()
    for name in ("global_script_class_cache.cfg", "uid_cache.bin"):
        shutil.copy2(ROOT / ".godot" / name, cache / name)
    link_directory(ROOT / ".godot/imported", cache / "imported")
    return project

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--godot", type=Path, required=True)
    parser.add_argument("--gui", action="store_true")
    parser.add_argument("--persistence-core", action="store_true")
    args = parser.parse_args()
    review = ROOT.parent / "_review"
    review.mkdir(exist_ok=True)
    prefix = "research-async-fixture-adventure-persist-test-" if args.persistence_core else "research-async-fixture-"
    work = Path(tempfile.mkdtemp(prefix=prefix, dir=review))
    project = make_fixture(work)
    log = work / "engine.log"
    target = ("test_adventure_persistence_core.tscn" if args.persistence_core
              else "test_research_async_commit.tscn")
    mode = ["--rendering-method", "gl_compatibility", "--resolution", "1280x720"] if args.gui else ["--headless", "--audio-driver", "Dummy"]
    command = [str(args.godot.resolve()), "--path", str(project), *mode,
               "--log-file", str(log), "res://tests/adventure/" + target]
    print("Isolated fixture:", work, flush=True)
    code, failure = run_isolated(command, work, work / "console.log", log, 120)
    report = log.read_text(encoding="utf-8", errors="replace") if log.exists() else ""
    print(report[-16000:])
    marker = "PASS: adventure global save/load" if args.persistence_core else "RESEARCH_ASYNC_FULL_PASS"
    # Preserve fixtures for diagnosis; do not recursively delete linked resource directories.
    return 0 if not failure and code == 0 and marker in report and "SCRIPT ERROR:" not in report and "ERROR:" not in report else 1

if __name__ == "__main__":
    raise SystemExit(main())
