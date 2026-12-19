#!/usr/bin/env python3
"""只读分析诊断 JSON；按真实事件边界归组，不给阶段虚构独占函数名称。

用法：python native_diagnosis_audit.py path/to/report.json [more/report.json]
可选 --frames 输出每个完整周期；默认只输出汇总。状态读取同目录 status.json。
本脚本只读取输入并写标准输出，不修改输入、工程或远端设备。
"""

from __future__ import annotations

import argparse
from collections import Counter, defaultdict
import hashlib
import json
import math
from pathlib import Path
from typing import Any


PHASES = {0: "physics_frame", 1: "late_physics", 2: "process_frame",
          3: "late_process", 4: "pre_draw", 5: "post_draw"}
# 第二阶段显式累计所有补步 1→0，末阶段允许无物理步的 5→2。
STAGE_EDGES = {
    "0_to_1": {(0, 1)},
    "1_to_0_or_2": {(1, 0), (1, 2)},
    "2_to_3": {(2, 3)},
    "3_to_4": {(3, 4)},
    "4_to_5": {(4, 5)},
    "5_to_0_or_2": {(5, 0), (5, 2)},
}
EDGE_STAGE = {edge: stage for stage, edges in STAGE_EDGES.items() for edge in edges}


def distribution_us(values: list[int]) -> dict[str, Any]:
    """原始微秒整数先累计，最后转换毫秒；分位数采用最近秩。"""
    if not values:
        return {"count": 0, "sum_ms": 0.0, "mean_ms": None,
                "p50_ms": None, "p95_ms": None, "p99_ms": None, "max_ms": None}
    ordered = sorted(values)
    count = len(ordered)
    quantile = lambda q: ordered[max(0, math.ceil(count * q) - 1)] / 1000
    return {"count": count, "sum_ms": sum(values) / 1000,
            "mean_ms": sum(values) / count / 1000,
            "p50_ms": quantile(.5), "p95_ms": quantile(.95),
            "p99_ms": quantile(.99), "max_ms": ordered[-1] / 1000,
            "p99_is_sample_max": math.ceil(.99 * count) == count}


def read_events(report: dict) -> tuple[list[tuple[int, int, int, int]], dict]:
    block = report["phase_events"]
    columns = block.get("columns", ["usec", "phase", "physics_frame", "process_frame"])
    required = ["usec", "phase", "physics_frame", "process_frame"]
    if columns != required:
        raise ValueError(f"Unexpected event columns: {columns!r}")
    flat = block["events"]
    if len(flat) % 4:
        raise ValueError(f"Event buffer has incomplete row: {len(flat)} integers")
    events = [tuple(map(int, flat[i:i + 4])) for i in range(0, len(flat), 4)]
    for index, (left, right) in enumerate(zip(events, events[1:])):
        if right[0] < left[0]:
            raise ValueError(f"Non-monotonic time at event {index}: {left} -> {right}")
    return events, block


def edge_statistics(events: list[tuple]) -> dict:
    values = defaultdict(list)
    for left, right in zip(events, events[1:]):
        values[f"{left[1]}->{right[1]}"].append(right[0] - left[0])
    return {name: distribution_us(series) for name, series in sorted(values.items())}


def expected_sequence(boundary: int, count: int) -> list[int]:
    middle = [phase for _ in range(count) for phase in (0, 1)]
    return ([5] + middle + [2, 3, 4, 5]) if boundary == 5 else ([4, 5] + middle + [2, 3, 4])


def summarize_cycles(events: list[tuple], report: dict, boundary: int,
                     include_frames: bool = False) -> tuple[dict, set[int]]:
    """连续同类 draw 边界之间的所有时间都记账；未知边不丢弃。"""
    anchors = [index for index, event in enumerate(events) if event[1] == boundary]
    frames = []
    selected_process_ids: set[int] = set()
    all_edge_values = defaultdict(list)
    for first, last in zip(anchors, anchors[1:]):
        segment = events[first:last + 1]
        start, end = segment[0], segment[-1]
        sums = dict.fromkeys(STAGE_EDGES, 0)
        unknown = Counter()
        edges = Counter()
        zero_count = sum(event[1] == 0 for event in segment[1:-1])
        one_count = sum(event[1] == 1 for event in segment[1:-1])
        for left, right in zip(segment, segment[1:]):
            edge = (left[1], right[1])
            delta = right[0] - left[0]
            name = f"{edge[0]}->{edge[1]}"
            edges[name] += delta
            all_edge_values[name].append(delta)
            if edge in EDGE_STAGE:
                sums[EDGE_STAGE[edge]] += delta
            else:
                unknown[name] += delta
        process_ids = {event[3] for event in segment[1:-1] if event[1] == 2}
        selected_process_ids.update(process_ids)
        sequence = [event[1] for event in segment]
        duration = end[0] - start[0]
        accounting_error = duration - sum(sums.values()) - sum(unknown.values())
        frames.append({
            "start_usec": start[0], "end_usec": end[0], "duration_us": duration,
            "start_process_frame": start[3], "end_process_frame": end[3],
            "physics_start_events": zero_count, "physics_late_events": one_count,
            "physics_counter_delta": end[2] - start[2],
            "process_counter_delta": end[3] - start[3],
            "sequence_valid": sequence == expected_sequence(boundary, zero_count),
            "physics_count_matches_counter": zero_count == end[2] - start[2],
            "stage_us": sums, "edge_us": dict(edges), "unknown_edge_us": dict(unknown),
            "accounting_error_us": accounting_error,
        })
    if not frames:
        return {"boundary_phase": boundary, "boundary_name": PHASES[boundary],
                "boundary_events": len(anchors), "complete_cycles": 0,
                "reason": "Fewer than two recorded draw boundaries"}, selected_process_ids
    first_event, last_event = events[anchors[0]], events[anchors[-1]]
    covered_us = last_event[0] - first_event[0]
    duration_sum = sum(frame["duration_us"] for frame in frames)
    stage_stats = {name: distribution_us([frame["stage_us"][name] for frame in frames])
                   for name in STAGE_EDGES}
    unknown_edges = {name: distribution_us(values) for name, values in all_edge_values.items()
                     if tuple(map(int, name.split("->"))) not in EDGE_STAGE}
    by_steps = {}
    for steps in sorted({frame["physics_start_events"] for frame in frames}):
        subset = [frame for frame in frames if frame["physics_start_events"] == steps]
        by_steps[str(steps)] = {
            "cycles": len(subset),
            "frame": distribution_us([frame["duration_us"] for frame in subset]),
            "stage_mean_per_cycle_ms": {
                name: sum(frame["stage_us"][name] for frame in subset) / len(subset) / 1000
                for name in STAGE_EDGES},
        }
    result = {
        "boundary_phase": boundary, "boundary_name": PHASES[boundary],
        "boundary_events": len(anchors), "complete_cycles": len(frames),
        "covered_start_usec": first_event[0], "covered_end_usec": last_event[0],
        "covered_wall_us": covered_us, "covered_wall_seconds": covered_us / 1_000_000,
        "sum_cycle_duration_us": duration_sum,
        "coverage_accounting_error_us": covered_us - duration_sum,
        "sum_all_stage_us": sum(sum(frame["stage_us"].values()) for frame in frames),
        "unknown_edge_total_us": sum(sum(frame["unknown_edge_us"].values()) for frame in frames),
        "max_abs_cycle_accounting_error_us": max(abs(frame["accounting_error_us"]) for frame in frames),
        "discarded_event_span_prefix_us": first_event[0] - events[0][0],
        "discarded_event_span_suffix_us": events[-1][0] - last_event[0],
        "start_process_frame": first_event[3], "end_process_frame": last_event[3],
        "physics_steps_total": sum(frame["physics_start_events"] for frame in frames),
        "physics_steps_per_cycle_histogram": dict(sorted(Counter(frame["physics_start_events"] for frame in frames).items())),
        "physics_counter_delta_histogram": dict(sorted(Counter(frame["physics_counter_delta"] for frame in frames).items())),
        "process_counter_delta_histogram": dict(sorted(Counter(frame["process_counter_delta"] for frame in frames).items())),
        "sequence_invalid_cycles": sum(not frame["sequence_valid"] for frame in frames),
        "physics_counter_mismatch_cycles": sum(not frame["physics_count_matches_counter"] for frame in frames),
        "invalid_cycle_examples": [frame for frame in frames if not frame["sequence_valid"] or not frame["physics_count_matches_counter"]][:5],
        "frame": distribution_us([frame["duration_us"] for frame in frames]),
        "stage_per_cycle": stage_stats,
        "sum_stage_means_ms": sum(value["mean_ms"] for value in stage_stats.values()),
        "edge_per_occurrence": {name: distribution_us(values) for name, values in sorted(all_edge_values.items())},
        "unknown_edge_categories": unknown_edges,
        "grouped_by_physics_steps": by_steps,
    }
    for marker, key, sign in [(report.get("begin_marker", {}), "marker_to_first_boundary_us", 1),
                              (report.get("end_marker", {}), "last_boundary_to_marker_us", -1)]:
        if "tick_usec" in marker:
            result[key] = (first_event[0] - marker["tick_usec"]) if sign == 1 else (marker["tick_usec"] - last_event[0])
    if include_frames:
        result["cycles"] = frames
    return result, selected_process_ids


def furnace_summary(report: dict, process_ids: set[int]) -> dict:
    """分别报告各计时字段；不把可能嵌套的区间相加。"""
    block = report.get("furnace_cpu")
    if not block:
        return {"available": False}
    columns = block["frame_columns"]
    flat = block["frame_values"]
    width = len(columns)
    if len(flat) % width:
        raise ValueError("Incomplete furnace_cpu frame row")
    index = {name: i for i, name in enumerate(columns)}
    frame_column = index["process_frame"]
    rows = [flat[i:i + width] for i in range(0, len(flat), width)]
    chosen = [row for row in rows if int(row[frame_column]) in process_ids]
    by_id = defaultdict(list)
    for row in chosen:
        by_id[int(row[frame_column])].append(row)
    timers = {}
    for name, position in index.items():
        if name.endswith("_us"):
            # 每个预期周期都占一个样本；缺失记录显式计零并另行报告缺失数量。
            series = [sum(int(row[position]) for row in by_id.get(frame, [])) for frame in sorted(process_ids)]
            timers[name] = distribution_us(series)
    numeric_totals = {name: sum(int(row[position]) for row in chosen)
                      for name, position in index.items()
                      if not name.endswith("_us") and name not in ("process_frame", "update_mask")}
    return {
        "available": True, "enabled": block.get("enabled"),
        "rows_total": len(rows), "reported_frame_rows": block.get("frame_rows"),
        "rows_selected": len(chosen), "expected_process_frames": len(process_ids),
        "selected_process_min": min(process_ids) if process_ids else None,
        "selected_process_max": max(process_ids) if process_ids else None,
        "missing_process_frames": sorted(process_ids - set(by_id)),
        "duplicate_row_process_frames": {str(frame): len(values) for frame, values in by_id.items() if len(values) > 1},
        "timers_separately_per_process_frame": timers,
        "numeric_totals": numeric_totals,
        "warning": "Timers may overlap or be nested. Do not sum columns or add them to phase windows. Lifetime deposit_updates/alpha_textures are not window totals.",
    }


def cpu_summary(status: dict | None) -> dict | None:
    if not status or not status.get("cpu_window"):
        return None
    block = status["cpu_window"]
    main = next((thread for thread in block.get("threads", [])
                 if thread.get("main") or thread.get("id") == block.get("main_tid")), {})
    wall = block.get("wall_s")
    cpu = main.get("cpu_s")
    return {"wall_s": wall, "process_cpu_s": block.get("process_cpu_s"),
            "main_cpu_s": cpu, "main_kernel_s": main.get("kernel_s"),
            "main_cpu_fraction_one_core": cpu / wall if cpu is not None and wall else None,
            "note": "External CPU window boundaries differ from exact event-cycle coverage; do not subtract these windows as if identical."}


def analyze_report(report: dict, status: dict | None = None, include_frames: bool = False) -> dict:
    events, block = read_events(report)
    post, post_ids = summarize_cycles(events, report, 5, include_frames)
    pre, pre_ids = summarize_cycles(events, report, 4, include_frames)
    begin = report.get("begin_marker", {})
    end = report.get("end_marker", {})
    begin_frame = begin.get("frame", begin.get("process_frame"))
    end_frame = end.get("frame", end.get("process_frame"))
    marker_ids = set(range(int(begin_frame), int(end_frame))) if begin_frame is not None and end_frame is not None else set()
    errors = []
    if status is not None and status.get("ok") is not True:
        errors.append("status.ok is not true; diagnostic output is not a valid performance baseline")
    if block.get("foreign_thread_events", 0):
        errors.append("Foreign-thread phase events were omitted")
    if post.get("sequence_invalid_cycles") or post.get("physics_counter_mismatch_cycles"):
        errors.append("Unexpected post-draw cycle ordering or counter mismatch")
    if post.get("unknown_edge_categories"):
        errors.append("Unknown post-draw edge categories are included separately in accounting")
    return {
        "label": status.get("label") if status else None,
        "mode": report.get("mode"), "status_ok": status.get("ok") if status else None,
        "source_status": {key: status.get(key) for key in ("exit", "failure", "errors", "profile")} if status else None,
        "audit_issues": errors,
        "report_frames": report.get("frames"), "report_physics_steps": report.get("physics_steps"),
        "report_wall_seconds": report.get("wall_seconds"), "report_frame_ms": report.get("frame_ms"),
        "begin_marker": begin, "end_marker": end,
        "marker_wall_seconds": (end["tick_usec"] - begin["tick_usec"]) / 1_000_000 if "tick_usec" in begin and "tick_usec" in end else None,
        "event_count": len(events), "phase_histogram": dict(sorted(Counter(event[1] for event in events).items())),
        "full_event_span_usec": events[-1][0] - events[0][0] if events else 0,
        "full_event_edge_statistics": edge_statistics(events),
        "post_draw_to_post_draw": post,
        "pre_draw_to_pre_draw": pre,
        "furnace_marker_process_window": furnace_summary(report, marker_ids),
        "furnace_post_draw_complete_process_window": furnace_summary(report, post_ids),
        "furnace_pre_draw_complete_process_window": furnace_summary(report, pre_ids),
        "external_cpu_window": cpu_summary(status),
        "interpretation": [
            "Six stage means are per complete draw cycle, after summing every occurrence; 1->0 catch-up edges are included.",
            "Edge means use occurrence counts; do not add unweighted edge means when physics steps per cycle vary.",
            "Only sums and weighted means telescope. Stage P95/P99 values are not additive.",
            "Draw boundary intervals are host wall time, not GPU timestamps or exclusive function CPU time.",
            "Godot 4.7.2 Main::iteration uses MAX physics step time for debugger physics_process_ticks, not the SUM over steps in one presentation cycle.",
            "Performance.TIME_PROCESS and TIME_PHYSICS_PROCESS are periodic peak monitors; their repeated-read percentiles are not frame-time percentiles.",
        ],
    }


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("reports", nargs="+", type=Path)
    parser.add_argument("--frames", action="store_true", help="Include every complete draw-cycle row")
    parser.add_argument("--compact", action="store_true", help="Emit compact JSON")
    args = parser.parse_args()
    output = []
    for path in args.reports:
        raw = path.read_bytes()
        report = json.loads(raw)
        status_path = path.with_name("status.json")
        status = json.loads(status_path.read_text(encoding="utf-8")) if status_path.exists() else None
        result = analyze_report(report, status, args.frames)
        result["input_path"] = str(path.resolve())
        result["input_sha256"] = hashlib.sha256(raw).hexdigest()
        output.append(result)
    print(json.dumps(output[0] if len(output) == 1 else output,
                     ensure_ascii=False, indent=None if args.compact else 2))


if __name__ == "__main__":
    main()
