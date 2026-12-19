"""Run inventory regression gates in disposable profiles; any engine error fails."""
import argparse
from concurrent.futures import ThreadPoolExecutor
from dataclasses import dataclass
from pathlib import Path
import re
import sys
import tempfile

# 支持直接运行本文件，各入口共用同一套隔离目录和超时管理。
sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "tools"))
from isolated_godot import run_isolated

ROOT = Path(__file__).resolve().parents[2]
NORMAL = r"passed=(\d+) failed=(\d+)"
ENGINE_ERROR = re.compile(r"(?m)^\s*(?:SCRIPT ERROR|ERROR|FATAL ERROR|Parse Error|Assertion failed):")

@dataclass(frozen=True)
class Case:
    name: str
    scene: str
    marker: str
    profile: str = "pvz-rift-inventory-r5-audit"
    result: str = NORMAL
    args: tuple = ()
    native: bool = False

R5 = (
    Case("controller", "test_inventory_r5_controller", "R5_CONTROLLER_RESULT"),
    Case("picker", "test_inventory_r5_picker", "R5_PICKER_RESULT"),
    Case("picker_edges", "test_inventory_r5_picker_edges", "R5_PICKER_EDGES_RESULT"),
    Case("followup", "test_inventory_r5_followup", "R5_FOLLOWUP_RESULT"),
)
FULL = (
    Case("snapshot", "test_inventory_snapshot", "RIFT_INVENTORY_RESULT", "pvz-rift-inventory-test"),
    Case("gesture", "test_inventory_gesture_commit", "RIFT_GESTURE_RESULT", "pvz-rift-inventory-test"),
    Case("r3_actions", "test_inventory_r3_audit", "RIFT_R3_RESULT", "pvz-rift-inventory-r3-audit"),
    Case("r3_close", "test_inventory_r3_audit", "RIFT_R3_RESULT", "pvz-rift-inventory-r3-audit", args=("--close-only",)),
    Case("r3_early", "test_inventory_r3_audit", "RIFT_R3_RESULT", "pvz-rift-inventory-r3-audit", args=("--close-only", "--early-detach")),
    Case("r3_handoff", "test_inventory_r3_handoff", "RIFT_R3_HANDOFF_RESULT", "pvz-rift-inventory-r3-audit"),
    Case("r4_audit", "test_inventory_r4_audit", "RIFT_R4_RESULT", "pvz-rift-inventory-r4-audit"),
    Case("r4_lifecycle", "test_inventory_r4_lifecycle", "R4_LIFECYCLE_RESULT", "pvz-rift-inventory-r4-audit"),
    Case("adversarial", "test_inventory_adversarial", "RIFT_INVENTORY_ADVERSARIAL_RESULT", "pvz-rift-inventory-adversarial"),
    Case("events", "test_event_rework", "EVENT_TESTS", "rift-event-audit", r"(\d+) PASS (\d+) FAIL"),
    Case("event_edges", "test_event_edges", "EDGE_AUDIT", "rift-event-audit", r"passed=(\d+) failures=(\d+)"),
    Case("recovery", "test_checkpoint_recovery", "RIFT_RECOVERY_RESULT", "pvz-rift-recovery-test"),
    Case("draw_release_contract", "test_draw_release_contract", "DRAW_CONTRACT_RESULT"),
    Case("route_projection", "test_route_shadow_projection", "ROUTE_PROJECTION_RESULT"),
    Case("commerce_v4", "test_commerce_persistence_v4", "PERSIST RESULT"),
    Case("commerce_v4_adversarial", "test_v4_commerce_adversarial", "V4 AUDIT RESULT"),
    Case("legacy_event", "test_legacy_event_exchange", "LEGACY_EVENT_RESULT"),
    Case("affix_identity", "test_affix_identity_merge", "AFFIX_IDENTITY_RESULT"),
    Case("derived_route", "test_derived_route_contract", "ROUTE_CONTRACT_RESULT"),
    Case("magazine", "test_magazine_books", "RIFT_MAGAZINE_RESULT"),
    Case("magazine_native", "test_magazine_native", "RIFT_MAG_NATIVE_RESULT", "rift-magazine-native"),
    Case("magazine_adversarial", "test_magazine_adversarial", "ADV RESULT", "rift-magazine-adversarial", r"checks=(\d+) failed=(\d+)"),
    Case("magazine_third_audit", "test_magazine_third_audit", "AUDIT RESULT"),
    Case("tutorial", "test_tutorial_visual", "RIFT_TUTORIAL_VISUAL", "rift-tutorial-audit", r"pages=(\d+) failures=(\d+)"),
)
GRAPHICS = Case("commerce", "test_inventory_r4_commerce", "R4_COMMERCE_RESULT", "pvz-rift-inventory-r4-audit", native=True)

def evaluate(log: Path, output: Path, case: Case, code: int) -> tuple[bool, int]:
    content = log.read_text(encoding="utf-8", errors="replace") if log.exists() else ""
    process = output.read_text(encoding="utf-8", errors="replace")
    matches = re.findall(re.escape(case.marker) + r"\s+" + case.result, content)
    errors = ENGINE_ERROR.findall(content)
    # Some startup errors exist only in stderr before the engine log is opened.
    error_count = max(len(errors), len(ENGINE_ERROR.findall(process)))
    passed, failed = map(int, matches[0]) if len(matches) == 1 else (0, 0)
    ok = code == 0 and len(matches) == 1 and passed > 0 and failed == 0 and error_count == 0
    print(f"{case.name}: {passed} passed, {failed} failed, {error_count} engine errors, "
          f"exit={code}, {'PASS' if ok else 'FAIL'}", flush=True)
    return ok, passed

def run_case(case: Case, folder: Path, godot: Path) -> tuple[bool, int]:
    directory = folder / case.name / case.profile
    log = directory / "engine.log"
    output = directory / "process.log"
    command = [str(godot.resolve()), "--path", str(ROOT), "--log-file", str(log)]
    command += ["--resolution", "1066x600", "--position", "30,30", "--max-fps", "60"] if case.native else ["--headless"]
    command.append(f"res://tests/rift/{case.scene}.tscn")
    if case.args:
        command += ["--", *case.args]
    code, failure = run_isolated(command, directory, output, log, 125 if case.native else 95)
    if failure:
        print(f"{case.name}: {failure}", flush=True)
        return False, 0
    return evaluate(log, output, case, code)

def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", required=True, type=Path)
    parser.add_argument("--full", action="store_true")
    parser.add_argument("--graphics", action="store_true")
    parser.add_argument("--jobs", type=int, choices=range(1, 7), default=6)
    args = parser.parse_args()
    review = ROOT.parent / "_review"
    review.mkdir(exist_ok=True)
    folder = Path(tempfile.mkdtemp(prefix="pvz-rift-inventory-r5-audit-gate-", dir=review))
    print(f"Logs: {folder}", flush=True)
    cases = R5 + (FULL if args.full else ())
    with ThreadPoolExecutor(max_workers=args.jobs) as pool:
        results = list(pool.map(lambda case: run_case(case, folder, args.godot), cases))
    if args.graphics:
        results.append(run_case(GRAPHICS, folder, args.godot))
    succeeded = sum(ok for ok, _ in results)
    checks = sum(count for _, count in results)
    print(f"RIFT_GATE cases={succeeded}/{len(results)} checks={checks} "
          f"status={'PASS' if succeeded == len(results) else 'FAIL'}", flush=True)
    return 0 if succeeded == len(results) else 1

if __name__ == "__main__":
    sys.exit(main())
