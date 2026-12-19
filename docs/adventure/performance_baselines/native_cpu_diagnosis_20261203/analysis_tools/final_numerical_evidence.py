#!/usr/bin/env python3
"""将本轮本地报告汇总为可复核的数值证据；不运行游戏或访问远端。"""
from collections import Counter, defaultdict
import hashlib
import json
from pathlib import Path
from statistics import median

from native_diagnosis_audit import analyze_report, read_events, distribution_us

BASE = Path(__file__).resolve().parent
GROUPS = {
    "v1_fixed": [f"fixed_control{i:02}" for i in (2, 3, 4)],
    "v1_free": [f"free_control{i:02}" for i in (1, 2, 3)],
    "v2_full_fixed_all3": [f"ab_full_fixed{i:02}" for i in (1, 2, 3)],
    "v2_visual_fixed_all3_descriptive": [f"ab_visual_fixed{i:02}" for i in (1, 2, 3)],
    "v2_full_free": [f"ab_full_free{i:02}" for i in (1, 2, 3)],
    "v2_visual_free": [f"ab_visual_free{i:02}" for i in (1, 2, 3)],
    "v2_full_fixed_matched2": ["ab_full_fixed01", "ab_full_fixed03"],
    "v2_visual_fixed_matched2": ["ab_visual_fixed01", "ab_visual_fixed03"],
}
STAGES = ["0_to_1", "1_to_0_or_2", "2_to_3", "3_to_4", "4_to_5", "5_to_0_or_2"]
STAGE_LABELS = ["0→1", "1→0 / 1→2（累计）", "2→3", "3→4", "4→5", "5→0 / 5→2"]


def count_distribution(values):
    ordered = sorted(values)
    from math import ceil
    return {"samples": len(values), "total": sum(values), "mean_per_cycle": sum(values) / len(values),
            "p50": ordered[ceil(len(values) * .50) - 1],
            "p95": ordered[ceil(len(values) * .95) - 1],
            "p99": ordered[ceil(len(values) * .99) - 1], "max": max(values),
            "histogram": dict(sorted(Counter(values).items()))}


def extract_step_intervals(events):
    """只提取同一完整 post_draw 周期内直接记录的 0→0 和末步 0→2。"""
    anchors = [i for i, event in enumerate(events) if event[1] == 5]
    loops, terminal = [], []
    for first, last in zip(anchors, anchors[1:]):
        segment = events[first:last + 1]
        zero_indices = [i for i, event in enumerate(segment) if event[1] == 0]
        for left, right in zip(zero_indices, zero_indices[1:]):
            assert [event[1] for event in segment[left:right + 1]] == [0, 1, 0]
            loops.append(segment[right][0] - segment[left][0])
        if zero_indices:
            left = zero_indices[-1]
            right = next(i for i in range(left + 1, len(segment)) if segment[i][1] == 2)
            assert [event[1] for event in segment[left:right + 1]] == [0, 1, 2]
            terminal.append(segment[right][0] - segment[left][0])
    return loops, terminal


def redraw_summary(report, process_ids):
    block = report.get("redraw_counts")
    if not block:
        return None, {}
    assert block["columns"] == ["process_frame", "physics_frame", "kind"]
    flat = block["events"]
    assert len(flat) % 3 == 0
    rows = [tuple(flat[i:i + 3]) for i in range(0, len(flat), 3)]
    samples = {}
    classes = {}
    for kind, path in enumerate(block["paths"]):
        counts = Counter(row[0] for row in rows if row[2] == kind and row[0] in process_ids)
        series = [counts[frame] for frame in sorted(process_ids)]
        samples[str(kind)] = series
        stats = count_distribution(series)
        stats.update({"path": path, "connected_nodes": block["connected_nodes"].get(str(kind)),
                      "raw_buffer_events": sum(row[2] == kind for row in rows)})
        classes[str(kind)] = stats
    return {"complete_process_frames": len(process_ids), "classes": classes,
            "raw_buffer_events_total": len(rows),
            "note": "Counts are recorded draw signals, not GPU draw calls or CPU time; 6 umbrella plants do not imply 6 connected layers."}, samples


def model_budget(total_us, frames, steps, loop_values):
    if not loop_values:
        return None
    frame_ms = total_us / frames / 1000
    n = steps / frames
    p = sum(loop_values) / len(loop_values) / 1000
    b = frame_ms - n * p
    return {"observed_frame_mean_ms": frame_ms, "observed_steps_per_cycle": n,
            "P_from_internal_0_to_0_mean_ms": p, "B_residual_ms": b,
            "approximate_one_step_cycle_ms": b + p,
            "first_order_gap_to_60fps_ms": b + p - 1000 / 60,
            "interpretation": "Approximation only: hold observed stage costs/load constant and treat an extra step as the observed internal 0->0 mean. B is a residual, not a measured exclusive subsystem. This is not a causal intervention or a P95 prediction."}


def analyze_one(label):
    folder = BASE / label
    raw = (folder / "report.json").read_bytes()
    raw_status = (folder / "status.json").read_bytes()
    report, status = json.loads(raw), json.loads(raw_status)
    audited = analyze_report(report, status, include_frames=True)
    cycles = audited["post_draw_to_post_draw"]
    events, _ = read_events(report)
    loops, terminal = extract_step_intervals(events)
    process_ids = {frame["end_process_frame"] for frame in cycles["cycles"]}
    redraw, redraw_samples = redraw_summary(report, process_ids)
    edge_summaries = cycles["edge_per_occurrence"]
    mean_physics_region_per_step = (cycles["stage_per_cycle"]["0_to_1"]["sum_ms"] +
                                   cycles["stage_per_cycle"]["1_to_0_or_2"]["sum_ms"]) / cycles["physics_steps_total"]
    result = {
        "label": label, "mode": report["mode"], "revision": status.get("revision", 1),
        "status_ok": status.get("ok"), "profile": status.get("profile"),
        "report_file": str(folder / "report.json"), "status_file": str(folder / "status.json"),
        "report_sha256": hashlib.sha256(raw).hexdigest(), "status_sha256": hashlib.sha256(raw_status).hexdigest(),
        "begin_marker": report["begin_marker"], "end_marker": report["end_marker"],
        "reported_frame_ms": report["frame_ms"], "reported_frames": report["frames"],
        "reported_physics_steps": report["physics_steps"], "marker_wall_seconds": audited["marker_wall_seconds"],
        "report_wall_seconds": report["wall_seconds"], "shots": report["shots"], "hits": report["hits"],
        "trace_sha256": report["trace_sha256"], "hp_sum": sum(report["hp"]),
        "actors": report["actors"], "draw_calls": report["draw_calls"],
        "visual_removed": report.get("visual_ablation", {}).get("removed"),
        "complete_postdraw": {key: cycles[key] for key in [
            "complete_cycles", "covered_start_usec", "covered_end_usec", "covered_wall_us",
            "physics_steps_total", "physics_steps_per_cycle_histogram", "frame", "stage_per_cycle",
            "sum_stage_means_ms", "unknown_edge_categories", "unknown_edge_total_us",
            "coverage_accounting_error_us", "max_abs_cycle_accounting_error_us",
            "sequence_invalid_cycles", "physics_counter_mismatch_cycles"]},
        "per_physics_step": {
            "callback_0_to_1": edge_summaries.get("0->1"),
            "between_steps_tail_1_to_0": edge_summaries.get("1->0"),
            "last_step_tail_1_to_2": edge_summaries.get("1->2"),
            "internal_complete_0_to_0": distribution_us(loops),
            "terminal_0_to_2": distribution_us(terminal),
            "all_0_to_1_and_1_to_0_or_2_sum_divided_by_steps_ms": mean_physics_region_per_step,
            "note": "The averaged observed region does not include the 5->0 leading span. It is not a complete exclusive PhysicsServer cost."},
        "main_cpu": audited["external_cpu_window"], "audit_issues": audited["audit_issues"],
        "furnace_complete": audited["furnace_post_draw_complete_process_window"],
        "redraw": redraw,
        "first_order_budget": model_budget(cycles["covered_wall_us"], cycles["complete_cycles"], cycles["physics_steps_total"], loops),
    }
    return result, {"report": report, "status": status, "cycles": cycles["cycles"],
                    "loops": loops, "terminal": terminal, "redraw_samples": redraw_samples}


LABELS = list(dict.fromkeys(label for labels in GROUPS.values() for label in labels))
RUNS, RAW = {}, {}
for label in LABELS:
    RUNS[label], RAW[label] = analyze_one(label)


def aggregate(labels):
    chosen = [RUNS[label] for label in labels]
    frames = sum(run["complete_postdraw"]["complete_cycles"] for run in chosen)
    steps = sum(run["complete_postdraw"]["physics_steps_total"] for run in chosen)
    wall_us = sum(run["complete_postdraw"]["covered_wall_us"] for run in chosen)
    stage_us = {name: sum(sum(frame["stage_us"][name] for frame in RAW[label]["cycles"]) for label in labels) for name in STAGES}
    stage_mean = {name: value / frames / 1000 for name, value in stage_us.items()}
    histogram = Counter()
    for run in chosen:
        histogram.update(run["complete_postdraw"]["physics_steps_per_cycle_histogram"])
    loops = [value for label in labels for value in RAW[label]["loops"]]
    terminal = [value for label in labels for value in RAW[label]["terminal"]]
    edge = {}
    for name, key in [("0->1", "callback_0_to_1"), ("1->0", "between_steps_tail_1_to_0"), ("1->2", "last_step_tail_1_to_2")]:
        entries = [run["per_physics_step"][key] for run in chosen if run["per_physics_step"][key]]
        count = sum(entry["count"] for entry in entries)
        total_ms = sum(entry["sum_ms"] for entry in entries)
        edge[name] = {"count": count, "sum_ms": total_ms, "weighted_mean_ms": total_ms / count if count else None}
    redraw = {}
    for kind in ("0", "1", "2"):
        series = [value for label in labels for value in RAW[label]["redraw_samples"].get(kind, [])]
        if series:
            entry = count_distribution(series)
            example = next(run["redraw"]["classes"][kind] for run in chosen if run["redraw"])
            entry.update({"path": example["path"], "connected_nodes_per_run": {label: RUNS[label]["redraw"]["classes"][kind]["connected_nodes"] for label in labels}})
            redraw[kind] = entry
    cpu_wall = sum(run["main_cpu"]["wall_s"] for run in chosen)
    main_cpu = sum(run["main_cpu"]["main_cpu_s"] for run in chosen)
    furnace = {}
    for field in chosen[0]["furnace_complete"]["timers_separately_per_process_frame"]:
        total_ms = sum(run["furnace_complete"]["timers_separately_per_process_frame"][field]["sum_ms"] for run in chosen)
        furnace[field] = {"sum_ms": total_ms, "mean_per_cycle_ms": total_ms / frames}
    return {
        "labels": labels, "run_count": len(labels),
        "reported_frame_quantile_medians_ms": {q: median(run["reported_frame_ms"][q] for run in chosen) for q in ["p50", "p95", "p99"]},
        "complete_cycle_quantile_medians_ms": {q: median(run["complete_postdraw"]["frame"][q + "_ms"] for run in chosen) for q in ["p50", "p95", "p99"]},
        "complete_cycles": frames, "covered_wall_us": wall_us, "complete_cycle_weighted_mean_ms": wall_us / frames / 1000,
        "complete_cycle_run_mean_median_ms": median(run["complete_postdraw"]["frame"]["mean_ms"] for run in chosen),
        "physics_steps_total": steps, "physics_steps_per_cycle_weighted_mean": steps / frames,
        "physics_steps_per_cycle_histogram": dict(sorted(histogram.items())),
        "physics_steps_per_wall_second": steps * 1_000_000 / wall_us,
        "stage_total_us": stage_us, "stage_weighted_mean_ms": stage_mean,
        "stage_wall_fraction": {name: value / wall_us for name, value in stage_us.items()},
        "sum_stage_weighted_means_ms": sum(stage_mean.values()),
        "accounting_error_us": wall_us - sum(stage_us.values()),
        "per_occurrence_edges": edge, "internal_0_to_0": distribution_us(loops), "terminal_0_to_2": distribution_us(terminal),
        "main_cpu_fraction_weighted": main_cpu / cpu_wall,
        "main_cpu_fraction_run_median": median(run["main_cpu"]["main_cpu_fraction_one_core"] for run in chosen),
        "main_cpu_fraction_range": [min(run["main_cpu"]["main_cpu_fraction_one_core"] for run in chosen), max(run["main_cpu"]["main_cpu_fraction_one_core"] for run in chosen)],
        "furnace_individual_timer_means": furnace, "redraw_per_cycle": redraw,
        "first_order_budget": model_budget(wall_us, frames, steps, loops),
        "audit_issues": {label: RUNS[label]["audit_issues"] for label in labels if RUNS[label]["audit_issues"]},
    }


AGG = {name: aggregate(labels) for name, labels in GROUPS.items()}
PAIRS = []
for index in (1, 2, 3):
    full_label, visual_label = f"ab_full_fixed{index:02}", f"ab_visual_fixed{index:02}"
    full, visual = RAW[full_label]["report"], RAW[visual_label]["report"]
    hp_diffs = [{"target_index": i, "full": x, "visual": y, "visual_minus_full": y - x}
                for i, (x, y) in enumerate(zip(full["hp"], visual["hp"])) if x != y]
    fields = {name: full[name] == visual[name] for name in ["trace_sha256", "shots", "hits", "hp", "positions", "physics_steps"]}
    start_equal = full["begin_marker"]["physics_frame"] == visual["begin_marker"]["physics_frame"]
    PAIRS.append({"full": full_label, "visual": visual_label,
                  "equal_fields": fields, "start_physics_frame_equal": start_equal,
                  "strict_match": all(fields.values()) and start_equal,
                  "hp_differences": hp_diffs,
                  "shots": [full["shots"], visual["shots"]], "hits": [full["hits"], visual["hits"]],
                  "trace_sha256": [full["trace_sha256"], visual["trace_sha256"]],
                  "positions_equal": fields["positions"],
                  "begin_physics_frames": [full["begin_marker"]["physics_frame"], visual["begin_marker"]["physics_frame"]]})


def comparison(before, after):
    left, right = AGG[before], AGG[after]
    result = {"before": before, "after": after, "quantile_median_changes": {}}
    for q in ["p50", "p95", "p99"]:
        x, y = left["reported_frame_quantile_medians_ms"][q], right["reported_frame_quantile_medians_ms"][q]
        result["quantile_median_changes"][q] = {"full_ms": x, "visual_ms": y, "reduction_ms": x - y, "reduction_fraction": (x - y) / x}
    x, y = left["complete_cycle_weighted_mean_ms"], right["complete_cycle_weighted_mean_ms"]
    result["whole_cycle_mean"] = {"full_ms": x, "visual_ms": y, "reduction_ms": x - y, "reduction_fraction": (x - y) / x}
    result["stage_mean_reduction_ms"] = {name: left["stage_weighted_mean_ms"][name] - right["stage_weighted_mean_ms"][name] for name in STAGES}
    result["sum_stage_mean_reduction_ms"] = sum(result["stage_mean_reduction_ms"].values())
    return result


COMPARE = {
    "fixed_all3_descriptive": comparison("v2_full_fixed_all3", "v2_visual_fixed_all3_descriptive"),
    "fixed_strict_matched2": comparison("v2_full_fixed_matched2", "v2_visual_fixed_matched2"),
    "free_3runs_not_event_matched": comparison("v2_full_free", "v2_visual_free"),
}
ARTIFACT = {
    "schema": "native_diagnosis_numerical_evidence_v1", "date": "2026-12-03", "data_root": str(BASE),
    "scope": {
        "current_snapshot_head_supplied_by_coordinator": "58670f11",
        "head_embedded_in_reports": False,
        "older_metrics": "Old rounds are excluded from A/B claims: this snapshot includes torchwood/umbrella gameplay balance changes.",
        "ablation": "Diagnostic removal of 2943 unique transform tracks from 44 animation resources; zero method tracks removed. Visual quality changes. Not a production optimization or release acceptance.",
        "fixed_pairs": "Only pairs 01 and 03 match event trace, HP, positions, shots, hits and physics start. Pair 02 is retained and flagged, not counted as a strict match.",
        "free_runs": "Equal-duration observations have differing initial physical frames, shot/hit totals and traces; no strict event-equivalence claim.",
        "profiled_runs": "fixed_profile01/free_profile01 are not included in performance summaries.",
    },
    "method": {
        "quantiles": "Median of per-run nearest-rank frame_ms quantiles; do not add stage percentiles.",
        "whole_cost": "All consecutive post_draw->post_draw cycles; sum integer microseconds per stage including every 1->0 edge, then divide by total complete-cycle count.",
        "redraw": "Use raw recorded draw-signal events whose process_frame belongs to a complete post-draw cycle. connected_nodes is 1 for each of the three observed shared visual layers; umbrella plant count 6 is a different quantity.",
        "furnace": "Individual, possibly nested CPU timers are filtered to complete-cycle process frame IDs. No sum across timer columns.",
        "cpu": "Windows main-thread CPU time / its own external wall window; that window is not identical to the exact phase coverage.",
        "limitations": ["Phases are boundary wall times, not exclusive AnimationMixer/PhysicsServer/CPU/GPU function costs.",
                        "Godot 4.7.2 profiler physics_process_ticks is MAX per step in a frame, not SUM of catch-up steps.",
                        "Performance TIME_PROCESS/TIME_PHYSICS_PROCESS are periodically published peak monitors; repeated-read quantiles are not frame-time quantiles."]},
    "groups": AGG, "fixed_pair_validation": PAIRS, "ablation_comparisons": COMPARE, "runs": RUNS,
}
(BASE / "final_numerical_evidence.json").write_text(json.dumps(ARTIFACT, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")


def table(headers, rows):
    return "\n".join(["| " + " | ".join(headers) + " |", "|" + "|".join(["---"] * len(headers)) + "|"] + ["| " + " | ".join(map(str, row)) + " |" for row in rows])


def number(x):
    from decimal import Decimal, ROUND_HALF_UP
    return str(Decimal(str(round(x, 9))).quantize(Decimal("0.001"), rounding=ROUND_HALF_UP))


group_names = {
    "v1_fixed": "v1 固定原生（3组）", "v1_free": "v1 自由原生（3组）",
    "v2_full_fixed_all3": "v2 固定 full（3组）", "v2_visual_fixed_all3_descriptive": "v2 固定去轨道（全部3组；描述性）",
    "v2_full_free": "v2 自由 full（3组）", "v2_visual_free": "v2 自由去轨道（3组）",
    "v2_full_fixed_matched2": "v2 固定 full（匹配01/03）", "v2_visual_fixed_matched2": "v2 固定去轨道（匹配01/03）",
}
md = ["# 原生密集战斗：完整周期数值审计", "", "日期：2026-12-03。只分析已保存结果；没有运行新的游戏、基准或修改工程。", "",
      "## 结论与边界", "",
      "当前原生自由运行约32 ms/呈现周期。纯演员视觉变换轨道消融能降低一部分成本，但剩余成本仍明显超出60 FPS预算。完整时间线同时记录到普通更新区间、物理补步及其回调后区间、绘制区间的显著支出，不能把整场卡顿归为AnimationMixer单一函数。", "",
      "本轮快照头由运行协调方记录为 `58670f11`，当前数据已包含火炬/伞玩法平衡变化；不能把它与旧轮次的40–60 ms结果比较后宣称优化收益。v1/v2是本轮探针版本。下列对照仅在各自分组内解释。", "",
      "消融删除44份动画资源中的2943条唯一纯视觉变换轨道，方法轨道删除数为0。这是改变画面的诊断，不是保持画质的实现，也未通过发行验收。唯一轨道数量不是每帧实际求值次数。", "",
      "## 1. 同组重复汇总", "",
      "P50/P95/P99为各运行 `report.frame_ms` 分位数的中位数；完整周期均值来自post_draw到下一个post_draw的全部原始时间，不把P95相加。两种边界的分布不必完全相同。", ""]
rows = []
for name, group in AGG.items():
    q = group["reported_frame_quantile_medians_ms"]
    rows.append([group_names[name], number(q["p50"]), number(q["p95"]), number(q["p99"]), number(group["complete_cycle_weighted_mean_ms"]), number(group["physics_steps_per_cycle_weighted_mean"]), f'{group["main_cpu_fraction_weighted"] * 100:.1f}%'])
md += [table(["组", "P50 ms", "P95 ms", "P99 ms", "完整周期均值 ms", "物理步/周期", "主线程CPU/墙钟"], rows), "",
       "主线程CPU比例约九成以上，仍是接近一个核心持续工作的形态；这不能单独区分Godot原生计算、驱动提交和忙等。外部CPU窗口与阶段窗口不完全重合，JSON分别保留。", "",
       "## 2. 固定对照只有两组严格匹配", ""]
rows = []
for pair in PAIRS:
    rows.append([pair["full"].removeprefix("ab_full_fixed"), str(pair["begin_physics_frames"]), str(pair["shots"]), str(pair["hits"]), "一致" if pair["equal_fields"]["trace_sha256"] else "不同", "一致" if pair["equal_fields"]["hp"] else "不同", "一致" if pair["positions_equal"] else "不同", "是" if pair["strict_match"] else "否"])
md += [table(["对照编号", "起始物理帧 full/visual", "生成 full/visual", "命中通知 full/visual", "逐击SHA", "48目标HP", "坐标", "严格匹配"], rows), "",
       "`ab_visual_fixed02`比其他固定样本晚一个物理步开始：process 686 / physics 687，而常规样本为685 / 686；生成950、命中通知4004，对照为961、4022。其HP总量546803，对照546741，差异目标和具体值保存在JSON。该样本保留在描述性三组汇总中，并从严格匹配汇总排除；不能宣称三组逐事件一致。自由组初始物理帧、事件数量及SHA不同，也不声称逐事件等价。", "",
       "## 3. 消融影响落在哪些阶段", ""]
rows = []
for key, label in [("fixed_strict_matched2", "固定匹配01/03"), ("fixed_all3_descriptive", "固定全部3组（描述性）"), ("free_3runs_not_event_matched", "自由3组（非事件匹配）")]:
    change = COMPARE[key]
    mean = change["whole_cycle_mean"]
    q = change["quantile_median_changes"]
    rows.append([label, f'{number(mean["full_ms"])}→{number(mean["visual_ms"])}', f'{number(mean["reduction_ms"])} / {mean["reduction_fraction"] * 100:.1f}%', f'{number(q["p95"]["full_ms"])}→{number(q["p95"]["visual_ms"])}', f'{number(q["p99"]["full_ms"])}→{number(q["p99"]["visual_ms"])}'])
md += [table(["范围", "均值 full→visual ms", "均值下降", "P95 full→visual ms", "P99 full→visual ms"], rows), ""]
rows = []
for index, stage in enumerate(STAGES):
    rows.append([STAGE_LABELS[index]] + [number(AGG[name]["stage_weighted_mean_ms"][stage]) for name in ["v2_full_fixed_matched2", "v2_visual_fixed_matched2", "v2_full_free", "v2_visual_free"]] + [number(COMPARE["free_3runs_not_event_matched"]["stage_mean_reduction_ms"][stage])])
rows.append(["完整周期合计"] + [number(AGG[name]["complete_cycle_weighted_mean_ms"]) for name in ["v2_full_fixed_matched2", "v2_visual_fixed_matched2", "v2_full_free", "v2_visual_free"]] + [number(COMPARE["free_3runs_not_event_matched"]["whole_cycle_mean"]["reduction_ms"])])
md += [table(["相邻边阶段", "固定full", "固定visual", "自由full", "自由visual", "自由差值 ms"], rows), "",
       "0=physics_frame，1=末物理回调，2=process_frame，3=末普通回调，4=pre_draw，5=post_draw。以上是每个完整呈现周期内所有相邻边的累计均值，包含每次1→0补步。", "",
       "下降主要出现在2→3，但该段也含队列、变换刷新及其他普通更新，不能称为AnimationMixer独占耗时。自由组物理阶段的每周期累计也下降，必须同时看每步成本和补步次数：呈现周期变短后，平均每周期物理步数随之减少。绘制区间4→5仍约6.5 ms；它是主机侧墙钟区间，不是GPU timestamp。", "",
       "## 4. 物理步与回调后的区间", ""]
rows = []
for name in ["v1_free", "v2_full_free", "v2_visual_free"]:
    group = AGG[name]
    edge = group["per_occurrence_edges"]
    rows.append([group_names[name], str(group["physics_steps_per_cycle_histogram"]), number(edge["0->1"]["weighted_mean_ms"]), number(edge["1->0"]["weighted_mean_ms"]), number(edge["1->2"]["weighted_mean_ms"]), number(group["internal_0_to_0"]["mean_ms"]), number(group["terminal_0_to_2"]["mean_ms"])])
md += [table(["自由运行组", "每周期步数:周期数", "0→1/次 ms", "1→0/次 ms", "1→2/次 ms", "内部0→0/步 ms", "末步0→2 ms"], rows), "",
       "同一呈现周期内的0→0覆盖一次物理回调和到下一次physics_frame的整段尾部。它比0→1明显更长，因此只引用物理回调约2 ms会漏掉大量工作。表中0→1均值覆盖全部物理步，而内部0→0只覆盖非末步，两列样本集合不同，不能机械地把0→1均值加上1→0均值来重建内部0→0。末步0→2与内部0→0的边界也不同。所有18次运行的完整周期相邻边无未知类别，整数微秒记账误差为0。", "",
       "Godot 4.7.2 `Main::iteration()`给原生debugger的 `physics_process_ticks`取同一呈现迭代中各物理步的MAX，不是SUM；内置Performance监视器又周期性发布峰值。因此它们不能替代这里的补步累计。源码依据：[main.cpp](https://github.com/godotengine/godot/blob/4.7.2-stable/main/main.cpp)。", "",
       "## 5. 共享视觉层重绘次数", "",
       "只统计未启用profiler的v2 full组。原始 `redraw_counts.connected_nodes` 三类均为1；6株伞是演员数量，不是6个被连接视觉层。计数来自draw信号，表示回调次数，不能当成GPU draw call，也没有给出正文CPU时间。", ""]
rows = []
for name in ["v2_full_fixed_all3", "v2_full_free"]:
    for kind, entry in AGG[name]["redraw_per_cycle"].items():
        rows.append([group_names[name], Path(entry["path"]).name, entry["samples"], entry["total"], number(entry["mean_per_cycle"]), entry["p95"], entry["max"]])
md += [table(["组", "共享视觉层", "完整周期数", "draw信号数", "每周期平均", "每周期P95", "每周期最大"], rows), "",
       "同一process帧可能在多个物理步或刷新点多次触发draw。仅凭重绘次数不能计算收益；下一版正文计时尚不在本文件数据内。", "",
       "## 6. 炉火已测字段与60 FPS预算", "",
       "炉火计时仅按完整周期对应process帧筛选。下表各字段独立报告，可能嵌套，禁止相加后再加到阶段耗时；生命周期累计的deposit_updates不作为稳态窗口总量。", ""]
rows = []
for name in ["v2_full_fixed_all3", "v2_full_free", "v2_visual_free"]:
    group = AGG[name]
    rows.append([group_names[name]] + [number(group["furnace_individual_timer_means"][field]["mean_per_cycle_ms"]) for field in ["renderer_us", "actor_scan_us", "actor_color_us", "ember_step_us", "alpha_first_us", "alpha_repeat_us"]])
md += [table(["组", "renderer", "actor_scan", "actor_color", "ember_step", "alpha_first", "alpha_repeat"], rows), "", "单位：ms/完整周期。", "",
       "用自由运行的实测内部0→0均值近似新增一物理步的代价P，以 `F≈B+nP` 表达当前阶段预算；B只是残差，不是独占子系统。保持负载和成本近似不变，将平均步数归一到60 FPS附近的每周期1步，可估算需要实际缩减的基础工作量。", ""]
rows = []
for name in ["v1_free", "v2_full_free", "v2_visual_free"]:
    model = AGG[name]["first_order_budget"]
    rows.append([group_names[name], number(model["observed_frame_mean_ms"]), number(model["observed_steps_per_cycle"]), number(model["P_from_internal_0_to_0_mean_ms"]), number(model["B_residual_ms"]), number(model["approximate_one_step_cycle_ms"]), number(model["first_order_gap_to_60fps_ms"])])
md += [table(["组", "实测F ms", "n", "估算P ms", "残差B ms", "归一1步 B+P ms", "距16.667 ms差额"], rows), "",
       '按上述成本保持近似不变的假设，原生full归一到单步后的均值约26 ms，对应约9–10 ms的条件性预算差额。它提示改善规模，不能称为必要或充分的优化量，也不能把32−16.67约15 ms全当作必须直接改掉的代码时间，因为帧率上升会减少每次呈现的补步数。当前视觉轨道消融后仍未达到16.67 ms；这一消融本身不足以达到60 FPS，但它不是所有演员动画或呈现架构收益的上界。\n\n交叉核对：v2实测固定单步均值24.962 ms，距16.667 ms为8.295 ms；自由组归一单步为25.950 ms，差额9.283 ms，两种口径相差0.988 ms。v1对应差额为8.404 / 9.402 ms。这些结果只支持当前快照尚有约8–10 ms的均值预算压力；该范围不是置信区间。固定运行与实时运行的时序、刷新和工作分布不同，残差B也不是独立测得的不变常量。模型不预测P95，不保证持续60 FPS或尾部帧时间达标。', "",
       "## 数据追溯", "",
       f"数据根：`{BASE}`。每个样本对应 `<label>/report.json` 和 `status.json`；完整标签、输入SHA-256、逐组原始覆盖墙钟、阶段总微秒、均值、计数、HP差异及窗口限定见 `final_numerical_evidence.json`。", "",
       "固定严格匹配只使用01/03，02异常被保留。自由运行及消融不能代替视觉等价与完整玩法回归。没有将历史40–60 ms数据、profile运行或尚未到达的v3计时混入本轮效果结论。", ""]
(BASE / "final_numerical_evidence.md").write_text("\n".join(md), encoding="utf-8")

print(json.dumps({"artifacts": [str(BASE / "final_numerical_evidence.json"), str(BASE / "final_numerical_evidence.md")],
                  "groups": {name: {"q": group["reported_frame_quantile_medians_ms"],
                                     "mean_ms": group["complete_cycle_weighted_mean_ms"],
                                     "stage_ms": group["stage_weighted_mean_ms"],
                                     "model": group["first_order_budget"]} for name, group in AGG.items()},
                  "pairs": PAIRS}, ensure_ascii=False, indent=2))
