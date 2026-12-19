"""独立性能基线运行器。串行图形进程、隔离存档、有界日志，不修改游戏资源。"""
import argparse
import hashlib
from itertools import product
import json
from pathlib import Path
import sys
import statistics
import time

# 支持直接运行本文件，各入口共用同一套隔离目录和超时管理。
sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "tools"))
from isolated_godot import run_isolated

# 指纹覆盖运行资源及工具代码；排除可重建的引擎缓存和临时输出。
ROOTS = ("assets", "animation", "resources", "scenes", "scripts", "data",
         "shaders", "addons", "tools/performance")
RESOURCE_EXTS = {".tscn", ".scn", ".tres", ".res", ".png", ".jpg", ".jpeg",
                 ".webp", ".svg", ".exr", ".ogg", ".wav", ".mp3", ".ttf",
                 ".otf", ".gdshader"}
ERROR_MARKERS = ("SCRIPT ERROR:", "ERROR:", "ObjectDB instances were leaked",
                 "resources still in use at exit", "RID allocations", "RIDs of type")

def inventory(project):
    """内容哈希包括未跟踪的实际素材；只读文件，不借 Git HEAD 代替工作区身份。"""
    files = {project / "project.godot"}
    for folder in ROOTS:
        files.update(p for p in (project / folder).rglob("*")
                     if p.is_file() and "__pycache__" not in p.parts)
    manifest = {}
    for path in sorted(files):
        key = path.relative_to(project).as_posix()
        manifest[key] = hashlib.file_digest(path.open("rb"), "sha256").hexdigest()
    digest = hashlib.sha256(json.dumps(manifest, sort_keys=True).encode()).hexdigest()
    paths = ["res://" + key for key in manifest if Path(key).suffix.lower() in RESOURCE_EXTS]
    return digest, manifest, paths

def write_json(path, value):
    """输出独立证据，供后续机器比较及人工复核。"""
    path.write_text(json.dumps(value, ensure_ascii=False, indent=2), encoding="utf-8")

def run_one(args, out, paths, mode, repeat):
    """每组使用新 APPDATA/LOCALAPPDATA；不并发压测、不开真实玩家档。"""
    key = f"{mode}-{repeat:02d}"
    work = out / key
    work.mkdir()
    app = work / "pvz-perf-appdata"
    output = work / "result.json"
    log = work / "console.log"
    engine_log = work / "engine.log"
    command = [str(args.godot), "--path", str(args.project), "--resolution", "1066x600",
               "--audio-driver", "Dummy", "--log-file", str(engine_log)]
    if mode in ("electric", "starfruit"):
        # 正式战斗依赖项目 Autoload。固定步用于逐靶对照，自由帧用于核对物理补步。
        if args.fixed:
            command += ["--fixed-fps", "60"]
        command += ["--minimized", f"res://tools/performance/{mode}_battle_probe.tscn", "--",
                    str(output), str(args.seconds), args.route, str(args.enemies), str(args.speed),
                    "fixed" if args.fixed else "free"]
        if args.wave_interval or args.show_hp or args.project_timing:
            command += [str(args.wave_interval), "hp" if args.show_hp else "hidden"]
        if args.project_timing:
            command.append("project")
    elif mode == "stream":
        # 保持窗口正常绘制；离屏摆放可避免遮挡用户正在操作的窗口。
        if args.fixed:
            command += ["--fixed-fps", "60"]
        command += ["--windowed", "--position", "-5000,-4000",
                    "res://tools/performance/sunlit_stream_probe.tscn", "--",
                    str(output), str(args.seconds), "fixed" if args.fixed else "free"]
    elif mode == "tower":
        # 钟楼的暂停演出按显示帧推进，保持原生视口实际绘制。
        if args.fixed:
            command += ["--fixed-fps", "60"]
        command += ["--minimized", "res://tools/performance/clock_tower_probe.tscn", "--",
                    str(output), str(args.seconds), "fixed" if args.fixed else "free"]
    else:
        command += ["--script", "res://tools/performance/baseline_probe.gd", "--",
                    mode, str(paths), str(output), str(args.seconds), "pvz-perf-appdata"]
    started = time.monotonic()
    code, failure = run_isolated(command, app, log, engine_log, args.timeout)
    diagnostic = (log.read_text(encoding="utf-8", errors="replace") +
                  (engine_log.read_text(encoding="utf-8", errors="replace") if engine_log.exists() else ""))
    errors = sorted({line.strip() for line in diagnostic.splitlines()
                     if any(marker in line for marker in ERROR_MARKERS)})
    ok = (not failure and code == 0 and not errors and output.exists()
          and f"BASELINE_PASS {mode}" in diagnostic)
    result = {"mode": mode, "repeat": repeat, "ok": ok, "exit": code,
              "failure": failure, "diagnostics": errors[:20],
              "wall_seconds": time.monotonic() - started}
    if output.exists():
        result["data"] = json.loads(output.read_text(encoding="utf-8"))
    write_json(work / "run.json", result)
    print(key, "PASS" if ok else "FAIL", failure, errors[:2], flush=True)
    return result

def summarize(runs):
    """仅在同场景的全部重复通过时计算中位分位点和资源峰值。"""
    summary = {}
    for mode in ("menu", "crowd", "electric", "starfruit", "tower", "stream"):
        group = [run for run in runs if run["mode"] == mode]
        if not group or not all(run["ok"] for run in group):
            continue
        labels = [key for key, val in group[0]["data"].items()
                  if isinstance(val, dict) and "frame_ms" in val]
        for label in labels:
            items = [run["data"][label] for run in group]
            row = {"repeats": len(items)}
            for metric in ("frame_ms", "process_ms", "physics_ms", "draw_calls"):
                row[metric] = {q: statistics.median(item[metric][q] for item in items)
                               for q in ("p50", "p95", "p99", "max")}
            row["peak_max"] = {k: max(item["peak"][k] for item in items)
                               for k in items[0]["peak"]}
            summary[label] = row
    return summary

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", type=Path, required=True)
    parser.add_argument("--project", type=Path, required=True)
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument("--repeat", type=int, default=3)
    parser.add_argument("--seconds", type=float, default=5.0)
    parser.add_argument("--timeout", type=float, default=150)
    parser.add_argument("--mode", choices=("all", "menu", "crowd", "electric", "starfruit", "tower", "stream"), default="all",
                        help="all 沿用原菜单和行走压力组合，electric 和 starfruit 运行五列实战，tower 分段测量钟楼，stream 测量浮光空水面与交战")
    parser.add_argument("--fixed", action="store_true", help="战斗专项固定每显示帧推进 1/60 秒")
    # 按一至四转排列，旧的五种预设继续可用。
    books = (("charge_pull", "static_cling"), ("arc_jump", "spread"),
             ("overload", "pulse_split"), ("matrix", "symbiosis"))
    routes = ("matrix", "pull", "stun", "jump", "aura") + tuple("+".join(path) for path in product(*books))
    # 流光以贯穿为前置，其余杨桃路线使用明星。
    star_routes = tuple("+".join(path) for path in product(
        ("aim", "lurk"), ("stellar", "pierce"), ("comet", "refract"), ("celebrity", "stream"))
        if path[3] != "stream" or path[1] == "pierce")
    parser.add_argument("--route", choices=routes + star_routes,
                        help="电球预设或四本技能书，如 aim+stellar+comet+celebrity")
    formation = parser.add_mutually_exclusive_group()
    formation.add_argument("--enemies", type=int, choices=(15, 40, 80), default=80)
    formation.add_argument("--wave-interval", type=int, choices=(2, 4), default=0,
                           help="每隔指定游戏秒追加 15 只正常移动、可死亡的精英，取代定点靶")
    parser.add_argument("--project-timing", action="store_true",
                        help="保留项目的帧率上限和垂直同步设定，限五列自由帧测试")
    parser.add_argument("--show-hp", action="store_true", help="启用原生僵尸血条和血量数字")
    parser.add_argument("--speed", type=int, choices=(1, 2), default=1)
    parser.add_argument("--source", default="", help="原工作区 Git 提交及快照说明")
    args = parser.parse_args()
    args.project = args.project.resolve()
    args.godot = args.godot.resolve()
    out = args.out.resolve()
    if out.is_relative_to(args.project) or not (args.project / "project.godot").is_file():
        parser.error("output must be outside a valid project")
    if not 1 <= args.repeat <= 10 or not 1 <= args.seconds <= 30 or args.timeout <= 0:
        parser.error("invalid repeat, sample duration or timeout")
    # 钟楼避免跨乐章。浮光限制单段时长，保持同一批睡莲和泳队可比。
    if args.mode in ("tower", "stream") and args.seconds > 5:
        parser.error("this mode samples each segment for 1 to 5 seconds")
    if args.mode in ("electric", "starfruit"):
        available = star_routes if args.mode == "starfruit" else routes  # 两种植物的技能书不可混搭。
        args.route = args.route or available[0]
        if args.route not in available:
            parser.error(f"invalid {args.mode} route")
    elif args.route is not None or args.enemies != 80 or args.speed != 1 or args.wave_interval or args.show_hp:
        parser.error("formation and promotion options require --mode electric or starfruit")
    if args.project_timing and (args.mode not in ("electric", "starfruit") or args.fixed):
        parser.error("--project-timing requires --mode electric or starfruit without --fixed")
    if args.fixed and args.mode not in ("electric", "starfruit", "tower", "stream"):
        parser.error("--fixed requires --mode electric, starfruit, tower or stream")
    out.mkdir(parents=True, exist_ok=False)
    digest, manifest, paths = inventory(args.project)
    write_json(out / "source_manifest.json", manifest)
    paths_file = out / "paths.json"
    write_json(paths_file, paths)
    modes = ("menu", "crowd") if args.mode == "all" else (args.mode,)
    runs = []
    for mode in modes:
        for repeat in range(1, args.repeat + 1):
            run = run_one(args, out, paths_file, mode, repeat)
            runs.append(run)
            if not run["ok"]:
                break
    end_digest, _, _ = inventory(args.project)
    expected = len(modes) * args.repeat
    ok = len(runs) == expected and all(run["ok"] for run in runs) and end_digest == digest
    result = {"schema": 1, "source": args.source, "fingerprint": digest,
              "end_fingerprint": end_digest, "paths": len(paths), "expected_runs": expected,
              "ok": ok, "runs": runs, "summary": summarize(runs)}
    write_json(out / "baseline.json", result)
    print("BASELINE_RESULT", ok, len(runs), expected, flush=True)
    return 0 if ok else 1

if __name__ == "__main__":
    raise SystemExit(main())
