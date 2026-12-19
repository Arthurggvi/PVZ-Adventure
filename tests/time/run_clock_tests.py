"""复制权威脚本到最小隔离工程，执行时钟矩阵与真实磁盘故障测试。"""
import argparse
from pathlib import Path
import sys
import shutil
import tempfile
import time

# 支持直接运行本文件，各入口共用同一套隔离目录和超时管理。
sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "tools"))
from isolated_godot import run_isolated

# 只复制被测实现及其已有依赖，绝不载入正式资源与玩家档案。
FILES = (
    "scripts/time/game_time_source.gd",
    "scripts/time/game_time_model.gd",
    "scripts/autoload/game_time_service.gd",
    "scripts/persistence/local_writer_gate.gd",
    "scripts/persistence/recoverable_file_swap.gd",
    "scripts/autoload/global/save_profile_identity.gd",
    "tests/support/save_disk_fault.gd",
    "scripts/autoload/global/save_file_store.gd",
    "tests/time/game_time_model_cases.gd",
    "tests/time/test_game_time_service.gd",
)


def main():
    """解析引擎路径；隔离运行并输出可复核结果，成功后清理临时工程。"""
    parser = argparse.ArgumentParser()
    parser.add_argument("--godot", required=True, type=Path)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--ladder", action="store_true",
                      help="Run the real-project ladder migration test with isolated user data")
    mode.add_argument("--growth", action="store_true",
                      help="Run the existing character growth and crystal exchange regression")
    mode.add_argument("--economy", action="store_true", help="Run all migrated economy domains")
    mode.add_argument("--quest", action="store_true", help="Run existing quest UI/claim regression")
    args = parser.parse_args()
    root = Path(__file__).resolve().parents[2]
    review = root.parent / "_review"
    review.mkdir(exist_ok=True)
    prefix = "pvz-clock-test-growth-policy-user-" if args.growth else (
        "pvz-clock-test-adventure-persist-test-" if args.quest else "pvz-clock-test-")
    work = Path(tempfile.mkdtemp(prefix=prefix, dir=review))
    if not (args.ladder or args.growth or args.economy or args.quest):
        for name in FILES:
            dest = work / name
            dest.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(root / name, dest)
        (work / "project.godot").write_text(
            'config_version=5\n[application]\nconfig/name="ClockTest"\n',
            encoding="utf-8",
        )
    project = root if args.ladder or args.growth or args.economy or args.quest else work
    if args.growth:
        target = ["res://tests/adventure/test_character_growth_policy.tscn"]
        marker = "GROWTH POLICY PASS"
    elif args.ladder:
        target = ["res://tests/time/test_ladder_clock_migration.tscn"]
        marker = "LADDER_CLOCK_RESULT"
    elif args.economy:
        target = ["res://tests/time/test_economy_clock_migration.tscn"]
        marker = "ECONOMY_CLOCK_RESULT"
    elif args.quest:
        target = ["res://tests/adventure/test_quest_claim_refresh.tscn"]
        marker = "PASS: atomic reward, duplicate prevention, rollback"
    else:
        target = ["--script", "res://tests/time/test_game_time_service.gd"]
        marker = "CLOCK_RESULT"
    timeout = 75 if args.growth or args.economy or args.quest else 30
    log, engine = work / "console.log", work / "engine.log"
    start = time.monotonic()
    command = [str(args.godot.resolve()), "--headless", "--path", str(project),
               "--log-file", str(engine), *target]  # 最小工程和主工程共享隔离约束。
    code, aborted = run_isolated(command, work, log, engine, timeout)
    data = engine.read_text(encoding="utf-8", errors="replace") if engine.exists() else ""
    console = log.read_text(encoding="utf-8", errors="replace")
    result = data if marker in data else console
    print(result[-24000:])
    # 故障通过真实备份目标返回错误，日志中不允许额外引擎错误。
    errors = [line for line in result.splitlines() if "ERROR:" in line]
    ok = (not aborted and code == 0 and marker in result
          and (args.growth or args.quest or "failed=0" in result)
          and not errors and "FAIL " not in result)
    print(f"CLOCK_TEST_EXIT={code} success={ok} duration={time.monotonic()-start:.3f}s")
    if ok:
        shutil.rmtree(work)
    else:
        print(f"FAILURE_EVIDENCE={work}")
    return 0 if ok else 1


if __name__ == "__main__":
    raise SystemExit(main())
