"""Run isolated native board-contract regressions; logs, not exit status alone, decide success."""
from __future__ import annotations

import argparse
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
import sys
import re
import tempfile

# 支持直接运行本文件，各入口共用同一套隔离目录和超时管理。
sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "tools"))
from isolated_godot import run_isolated

ROOT = Path(__file__).resolve().parents[2]
CASES = [
    ("lawn", "test_board_contract_legacy", "speed-native-lawn", ["lawn"], r"BOARD_CONTRACT_LEGACY .*failures=0"),
    ("pool", "test_board_contract_legacy", "speed-native-pool", ["pool"], r"BOARD_CONTRACT_LEGACY .*failures=0"),
    ("roof", "test_board_contract_legacy", "speed-native-roof", ["roof"], r"BOARD_CONTRACT_LEGACY .*failures=0"),
    ("air", "test_board_contract_air", "target-scope-test-air", [], r"BOARD_CONTRACT_AIR failures=0"),
    ("phase", "test_board_contract_phase", "target-scope-test-phase", [], r"BOARD_CONTRACT_PHASE failures=0"),
]
BAD = re.compile(r"SCRIPT ERROR|^ERROR:|^WARNING:|^TARGET_SCOPE FAIL|^NATIVE_RELEASE FAIL|TIMEOUT", re.MULTILINE)


def run_case(executable: Path, directory: Path, case: tuple) -> bool:
    name, scene, profile, arguments, success = case
    local = directory / profile
    log = directory / f"{name}.log"
    command = [
        str(executable), "--headless", "--path", str(ROOT), "--fixed-fps", "60",
        "--quit-after", "5000", "--log-file", str(log),
        f"res://tests/adventure/{scene}.tscn",
    ]
    if arguments:
        command += ["--", *arguments]
    console = directory / f"{name}.console.log"  # 记录启动早期未进入引擎日志的错误。
    code, failure = run_isolated(command, local, console, log, 120, cwd=ROOT)
    native = log.read_text(encoding="utf-8", errors="replace") if log.exists() else ""
    combined = native + "\n" + console.read_text(encoding="utf-8", errors="replace")
    passed = not failure and code == 0 and bool(re.search(success, native)) and not BAD.search(combined)
    print(f"{name}: {'PASS' if passed else 'FAIL'} exit={code} {failure} log={log}", flush=True)
    return passed


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", required=True, type=Path)
    parser.add_argument("--output-dir", required=True, type=Path)
    parser.add_argument("--jobs", type=int, default=6)
    args = parser.parse_args()
    args.output_dir.mkdir(parents=True, exist_ok=True)
    directory = Path(tempfile.mkdtemp(prefix="board-contract-", dir=args.output_dir.resolve()))
    print(f"LOG_DIRECTORY={directory}", flush=True)
    with ThreadPoolExecutor(max_workers=max(1, min(len(CASES), args.jobs))) as pool:
        results = list(pool.map(lambda case: run_case(args.godot.resolve(), directory, case), CASES))
    print(f"BOARD_CONTRACT_GATE passed={sum(results)}/{len(results)}", flush=True)
    return int(not all(results))


if __name__ == "__main__":
    raise SystemExit(main())
