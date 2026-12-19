"""只分析已完成的原生栈与符号映射；不启动引擎、不写项目源代码。"""
from pathlib import Path
import argparse
import collections
import hashlib
import itertools
import json
import math
import re


def read(path):
    return json.loads(Path(path).read_text("utf-8"))


def sha(path):
    with Path(path).open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def quantile(values, probability):
    values = sorted(values)
    if not values:
        return None
    position = (len(values) - 1) * probability
    lower = int(position)
    upper = min(lower + 1, len(values) - 1)
    return values[lower] + (values[upper] - values[lower]) * (position - lower)


def stats(values):
    values = list(values)
    return {"n": len(values), "sum": sum(values), "mean": sum(values) / len(values) if values else None,
            "min": min(values, default=None), "p50": quantile(values, .5),
            "p95": quantile(values, .95), "p99": quantile(values, .99), "max": max(values, default=None)}


PATTERNS = {
    "animation_process_anchor": [r"^AnimationMixer::_process_animation\("],
    "animation_update": [r"^AnimationMixer::(?:_process_animation|_blend_[A-Za-z_]+|_update_caches|_post_process_key_value|post_process_key_value)\(",
                         r"^AnimationTree::_process_graph\(",
                         r"^AnimationNode[A-Za-z_]*::(?:process|_process|_pre_process|blend_input|blend_node|_blend_node)\(",
                         r"^Animation::(?:[A-Za-z_]*interpolate|_interpolate)"],
    "animation_writeback": [r"^AnimationMixer::_blend_apply\("],
    "scene_transform_write_notify": [r"^Node2D::(?:_update_transform|set_(?:global_)?(?:position|rotation|scale|skew|transform))\(",
                                     r"^CanvasItem::_notify_transform\(",
                                     r"^(?:RendererCanvasCull|RenderingServerDefault)::canvas_item_set_transform\(",
                                     r"^SceneTree::flush_transform_notifications\("],
    "scene_transform_read": [r"^CanvasItem::get_global_transform(?:_with_canvas)?\(",
                             r"^Node2D::get_(?:global_)?transform\("],
    "rendering_draw_anchor": [r"^RenderingServerDefault::_draw\("],
    "rendering_submission_path": [r"^RenderingServerDefault::_draw\(", r"^RendererViewport::(?:draw_viewports|_draw_viewport)\(",
                                  r"^RendererCanvasCull::(?:render_canvas|_render_canvas_item_tree|_cull_canvas_item)\(",
                                  r"^RasterizerCanvasGLES3::(?:canvas_render_items|_render_items|_render_batch|_record_item_commands)\("],
    "canvas_tree": [r"^RendererCanvasCull::(?:render_canvas|_render_canvas_item_tree)\("],
    "canvas_cull": [r"^RendererCanvasCull::_cull_canvas_item\("],
    "canvas_submit": [r"^RasterizerCanvasGLES3::(?:canvas_render_items|_render_items|_render_batch|_record_item_commands)\("],
    "redraw_callback": [r"^CanvasItem::_redraw_callback\("],
    "canvas_clear_any": [r"^RendererCanvasCull::canvas_item_clear\(", r"^RendererCanvasRender::Item::clear\("],
    "script_draw_any": [r"^CanvasItem::_gdvirtual__draw_call\("],
    "polygon_create": [r"^RasterizerCanvasGLES3::request_polygon\(", r"^RendererCanvasRender::Polygon::create\("],
    "polygon_free": [r"^RasterizerCanvasGLES3::free_polygon\("],
    "buffer_allocate": [r"^GLES3::Utilities::buffer_allocate_data\("],
    "buffer_free": [r"^GLES3::Utilities::buffer_free_data\("],
    "physics_flush_queries": [r"^GodotPhysicsServer2D::flush_queries\(", r"^GodotSpace2D::call_queries\(", r"^GodotArea2D::call_queries\("],
    "physics_step": [r"^GodotPhysicsServer2D::step\(", r"^GodotStep2D::step\("],
    "script_dispatch": [r"^GDScriptFunction::call\(", r"^GDScriptInstance::callp\(", r"^GDScript::callp\("],
    "script_idle_callback": [r"^Node::_gdvirtual__process_call\("],
    "script_physics_callback": [r"^Node::_gdvirtual__physics_process_call\("],
    "engine_heap_api": [r"\bMemory::(?:alloc_static(?:<[^>]+>)?|realloc_static|free_static)\(",
                        r"\bmemdelete(?:<|\()", r"\bmemdelete_arr(?:<|\()"],
    "engine_wait_or_lock": [r"(?:mutex|Mutex[^:]*)::lock\(",
                            r"(?:condition_variable|ConditionVariable[^:]*|Semaphore)::wait(?:_[A-Za-z_]+)?\(",
                            r"^WorkerThreadPool::wait_for_(?:group_)?task_completion\("],
    "engine_unlock": [r"(?:mutex|Mutex[^:]*)::unlock\("],
}

DERIVED = {
    "scene_transform_any": "scene_transform_write_notify OR scene_transform_read",
    "animation_and_transform": "animation_update AND scene_transform_any",
    "animation_writeback_and_transform": "animation_writeback AND scene_transform_any",
    "animation_or_transform": "animation_update OR scene_transform_any",
    "redraw_clear": "redraw_callback AND canvas_clear_any",
    "redraw_script_draw": "redraw_callback AND script_draw_any",
    "redraw_other": "redraw_callback MINUS (redraw_clear OR redraw_script_draw)",
    "render_or_redraw": "rendering_submission_path OR redraw_callback",
    "other_script_processing": "script_dispatch MINUS (physics_flush_queries OR physics_step OR redraw_callback OR animation_update OR rendering_submission_path)",
    "other_script_idle": "other_script_processing AND script_idle_callback",
    "other_script_physics": "other_script_processing AND script_physics_callback",
}

PRIMARY = ["rendering_submission_path", "canvas_cull", "canvas_submit", "animation_update", "animation_writeback",
           "scene_transform_any", "animation_and_transform", "redraw_callback", "redraw_clear", "redraw_script_draw",
           "physics_flush_queries", "physics_step", "script_dispatch", "other_script_processing", "engine_heap_api", "engine_wait_or_lock"]

PARTITION_ORDER = ["physics_flush_queries", "physics_step", "redraw_callback", "animation_update",
                   "rendering_submission_path", "other_script_processing"]

LABELS = {
    "rendering_draw_anchor": "RenderingServerDefault::_draw（严格祖先）",
    "rendering_submission_path": "画布/视口渲染提交链（包含驱动调用）",
    "canvas_tree": "画布树渲染入口", "canvas_cull": "画布裁剪/遍历", "canvas_submit": "GLES3画布记录/批次提交",
    "animation_process_anchor": "AnimationMixer::_process_animation（严格祖先）",
    "animation_update": "动画更新函数族", "animation_writeback": "动画_blend_apply写回",
    "scene_transform_write_notify": "场景变换写入/通知", "scene_transform_read": "场景全局变换读取",
    "scene_transform_any": "场景变换读取、写入与通知并集", "animation_and_transform": "动画 ∩ 场景变换",
    "animation_writeback_and_transform": "动画写回 ∩ 场景变换", "animation_or_transform": "动画 ∪ 场景变换",
    "redraw_callback": "CanvasItem重绘回调", "redraw_clear": "重绘回调内清空旧命令",
    "redraw_script_draw": "重绘回调内脚本_draw路径", "redraw_other": "重绘回调其余已观察部分",
    "render_or_redraw": "渲染提交链 ∪ 重绘回调", "physics_flush_queries": "2D查询通知/回调刷新",
    "physics_step": "2D step入口/求解步骤链", "script_dispatch": "任意GDScript调用链",
    "other_script_processing": "剔除上述专门路径后的其他脚本调用链",
    "other_script_idle": "其他脚本链 ∩ _process", "other_script_physics": "其他脚本链 ∩ _physics_process",
    "engine_heap_api": "已命名引擎分配/释放API", "engine_wait_or_lock": "已命名引擎等待/加锁链",
    "engine_unlock": "已命名引擎解锁链", "polygon_create": "原生polygon创建", "polygon_free": "原生polygon释放",
    "buffer_allocate": "GLES3缓冲分配", "buffer_free": "GLES3缓冲释放",
}


def measure(members, total, with_ids=True):
    answer = {"samples": len(members), "fraction": len(members) / total if total else None}
    if with_ids:
        answer["sample_indices"] = sorted(members)
    return answer


def pretty_name(name):
    return name if len(name) <= 115 else name[:112] + "..."


def analyze(root, mode, suffix, digest_cache):
    folder = root / ("symbol_sample_" + mode + suffix)
    symbol_dir = root / ("symbolized_" + mode + suffix)
    capture_path, map_path = folder / "native_stacks.json", symbol_dir / "symbol_map.json"
    raw, symbol_map, summary = read(capture_path), read(map_path), read(symbol_dir / "summary.json")
    command, status = read(folder / "command.json"), read(folder / "status.json")
    executable = Path(command["command"][0])
    if str(executable) not in digest_cache:
        digest_cache[str(executable)] = sha(executable)
    actual_sha = digest_cache[str(executable)]
    assert actual_sha == command["engine_sha256"] == summary["engine_sha256"], "engine SHA mismatch"
    capture_sha, map_sha = sha(capture_path), sha(map_path)
    assert capture_sha == summary["capture_sha256"] and map_sha == summary["symbol_map_sha256"]
    assert status["ok"] and status["native_sampling"]
    modules = {m["id"]: m for m in raw["modules"]}
    engine_id = summary["engine_module_id"]
    assert Path(modules[engine_id]["path"]).name.lower() == executable.name.lower()
    begin_detected, end_detected = (raw["window_detection"][key] for key in ("begin_perf_ns", "end_perf_ns"))
    begin, end = begin_detected + 50_000_000, end_detected - 50_000_000
    samples = [s for s in raw["raw_samples"] if begin <= s.get("context_perf_ns", -1) < end]
    assert len(samples) == summary["selected_samples"] and [begin, end] == summary["selected_window_perf_ns"]
    n = len(samples)
    sample_by_id = {s["index"]: s for s in samples}
    name_sets, frames_by_id, matches = {}, {}, {key: collections.Counter() for key in PATTERNS}
    sets = {key: set() for key in PATTERNS}
    compiled = {key: [re.compile(pattern) for pattern in patterns] for key, patterns in PATTERNS.items()}
    resolved_engine_frames = mapped_frames = engine_frames = 0
    all_functions = collections.Counter()
    for sample in samples:
        sid, annotated = sample["index"], []
        for frame in sample.get("frames", []):
            module = modules.get(frame["module_id"])
            if module:
                pc = int(frame["pc"], 16)
                assert int(module["base"], 16) <= pc < int(module["end"], 16)
                assert pc - int(module["base"], 16) == int(frame["rva"], 16)
                mapped_frames += 1
            symbols = []
            if frame["module_id"] == engine_id:
                engine_frames += 1
                symbols = [x for x in symbol_map[frame["lookup_rva"]].get("Symbol", []) if x.get("FunctionName") not in (None, "", "??")]
                resolved_engine_frames += bool(symbols)
            annotated.append({"module": module["name"] if module else "unknown", "rva": frame.get("rva"),
                              "lookup_rva": frame.get("lookup_rva"), "symbols": symbols})
        frames_by_id[sid] = annotated
        names = {symbol["FunctionName"] for frame in annotated for symbol in frame["symbols"]}
        name_sets[sid] = names
        all_functions.update(names)
        for key, patterns in compiled.items():
            hit_names = {name for name in names if any(pattern.search(name) for pattern in patterns)}
            if hit_names:
                sets[key].add(sid)
                matches[key].update(hit_names)
    assert engine_frames == summary["selected_engine_frames"]
    assert resolved_engine_frames == summary["resolved_engine_frames"]
    sets["scene_transform_any"] = sets["scene_transform_write_notify"] | sets["scene_transform_read"]
    sets["animation_and_transform"] = sets["animation_update"] & sets["scene_transform_any"]
    sets["animation_writeback_and_transform"] = sets["animation_writeback"] & sets["scene_transform_any"]
    sets["animation_or_transform"] = sets["animation_update"] | sets["scene_transform_any"]
    sets["redraw_clear"] = sets["redraw_callback"] & sets["canvas_clear_any"]
    sets["redraw_script_draw"] = sets["redraw_callback"] & sets["script_draw_any"]
    sets["redraw_other"] = sets["redraw_callback"] - sets["redraw_clear"] - sets["redraw_script_draw"]
    sets["render_or_redraw"] = sets["rendering_submission_path"] | sets["redraw_callback"]
    sets["other_script_processing"] = sets["script_dispatch"] - set().union(*(sets[key] for key in PARTITION_ORDER[:-1]))
    sets["other_script_idle"] = sets["other_script_processing"] & sets["script_idle_callback"]
    sets["other_script_physics"] = sets["other_script_processing"] & sets["script_physics_callback"]
    groups = {key: measure(members, n) for key, members in sets.items()}
    pairwise = [{"a": a, "b": b, "intersection": measure(sets[a] & sets[b], n, False),
                 "union": measure(sets[a] | sets[b], n, False)} for a, b in itertools.combinations(PRIMARY, 2)]
    remaining = set(sample_by_id)
    partition = []
    for key in PARTITION_ORDER:
        chosen = remaining & sets[key]
        partition.append({"group": key, **measure(chosen, n)})
        remaining -= chosen
    partition.append({"group": "other_or_unclassified", **measure(remaining, n)})
    assert sum(row["samples"] for row in partition) == n
    observed_sets = set().union(*(sets[key] for key in PARTITION_ORDER))

    def source_key(symbol):
        return symbol["FunctionName"], symbol.get("FileName"), symbol.get("Line")

    external = {}
    for dll in ("ntdll.dll", "nvoglv64.dll", "win32u.dll", "ucrtbase.dll"):
        members = {sid for sid, frames in frames_by_id.items() if frames and frames[0]["module"].lower() == dll}
        nearest, callsites, rvas = collections.Counter(), collections.Counter(), collections.Counter()
        example_by_name, driver_prefix = {}, set()
        for sid in sorted(members):
            frames = frames_by_id[sid]
            rvas[frames[0]["rva"]] += 1
            first_engine = next((i for i, f in enumerate(frames) if f["symbols"]), None)
            engine_frames_here = [f for f in frames if f["symbols"]]
            names_ordered = [sym["FunctionName"] for f in engine_frames_here for sym in f["symbols"]]
            nearest_name = names_ordered[0] if names_ordered else "NO_ENGINE_ANCESTOR_OBSERVED"
            nearest[nearest_name] += 1
            if engine_frames_here:
                callsites[source_key(engine_frames_here[0]["symbols"][0])] += 1
            prefix = frames[:first_engine] if first_engine is not None else frames
            if any(f["module"].lower() == "nvoglv64.dll" for f in prefix):
                driver_prefix.add(sid)
            example_by_name.setdefault(nearest_name, {"sample_index": sid, "termination": sample_by_id[sid].get("unwind_status"),
                                                      "leaf_to_first_engine": [{"module": f["module"], "rva": f["rva"]} for f in prefix],
                                                      "engine_symbols_leaf_to_root": names_ordered,
                                                      "nearest_engine_symbols": engine_frames_here[0]["symbols"] if engine_frames_here else []})
        attributes = {key: measure(members & sets[key], len(members)) for key in (
            "rendering_submission_path", "canvas_submit", "redraw_callback", "redraw_clear", "redraw_script_draw",
            "polygon_create", "polygon_free", "buffer_allocate", "buffer_free", "animation_update",
            "physics_flush_queries", "physics_step", "engine_heap_api", "engine_wait_or_lock", "engine_unlock")}
        attributes["nvidia_before_first_engine"] = measure(driver_prefix, len(members))
        remaining_dll = set(members)
        classification = []
        # DLL 内部操作未知；这些标签仅表示已经看到的引擎祖先/外部模块路径。
        for key, selected in (
            ("nvidia_driver_prefix", driver_prefix),
            ("named_engine_heap_api", sets["engine_heap_api"]),
            ("named_engine_wait_or_lock", sets["engine_wait_or_lock"]),
            ("named_engine_unlock", sets["engine_unlock"]),
        ):
            chosen = remaining_dll & selected
            classification.append({"group": key, **measure(chosen, len(members))})
            remaining_dll -= chosen
        classification.append({"group": "other_or_unknown", **measure(remaining_dll, len(members))})
        external[dll] = {"samples": len(members), "fraction_of_selected": len(members) / n,
                         "nearest_engine_functions": [{"name": name, "samples": count} for name, count in nearest.most_common()],
                         "nearest_engine_callsites": [{"name": name, "file": file, "line": line, "samples": count}
                                                       for (name, file, line), count in callsites.most_common()],
                         "leaf_rvas": [{"rva": rva, "samples": count} for rva, count in rvas.most_common()],
                         "attributes": attributes, "ordered_partition": classification,
                         "examples": [example_by_name[name] for name, _ in nearest.most_common(12)]}

    def timing(row):
        return {"index": row["index"], "context_after_detected_begin_ms": (row.get("context_perf_ns", begin_detected) - begin_detected) / 1e6,
                "request_to_suspend_ms": (row["suspend_request_perf_ns"] - row["request_perf_ns"]) / 1e6,
                "suspend_to_context_ms": (row.get("context_perf_ns", row["suspend_request_perf_ns"]) - row["suspend_request_perf_ns"]) / 1e6,
                "roundtrip_ms": row["suspend_resume_s"] * 1000, "unwind_ms": row.get("unwind_wall_s", 0) * 1000,
                "sample_ms": row["sample_wall_s"] * 1000,
                "resume_to_done_ms": (row["sample_done_perf_ns"] - row["resume_perf_ns"]) / 1e6,
                "termination": row.get("unwind_status"), "depth": len(row.get("frames", []))}
    intervals = [(b["context_perf_ns"] - a["context_perf_ns"]) / 1e6 for a, b in zip(samples, samples[1:])]
    callback_errors = collections.Counter()
    for sample in samples:
        callback_errors.update(sample.get("unwind_read_faults", {}))
    cpu_window = status.get("cpu_window") or {}
    main_cpu = next((x for x in cpu_window.get("threads", []) if x.get("main")), {})
    quality = {
        "total_samples": len(raw["raw_samples"]), "selected_samples": n,
        "detected_window_perf_ns": [begin_detected, end_detected], "selected_window_perf_ns": [begin, end],
        "selected_window_s": (end - begin) / 1e9,
        "first_context_after_selected_begin_ms": (samples[0]["context_perf_ns"] - begin) / 1e6,
        "last_context_before_selected_end_ms": (end - samples[-1]["context_perf_ns"]) / 1e6,
        "terminations": dict(collections.Counter(s.get("unwind_status", "missing") for s in samples)),
        "callback_errors": dict(callback_errors),
        "capture_errors": [s["index"] for s in samples if s.get("capture_error")],
        "resume_errors": [s["index"] for s in samples if s.get("resume_error")],
        "snapshot_truncated_count": sum(bool(s.get("stack_snapshot_truncated")) for s in samples),
        "mapped_frames": mapped_frames, "total_frames": sum(len(s.get("frames", [])) for s in samples),
        "engine_frames": engine_frames, "resolved_engine_frames": resolved_engine_frames,
        "depth": stats(len(s.get("frames", [])) for s in samples),
        "context_intervals_ms": stats(intervals),
        "context_gaps_over_20ms": [{"before": a["index"], "after": b["index"], "ms": (b["context_perf_ns"] - a["context_perf_ns"]) / 1e6}
                                  for a, b in zip(samples, samples[1:]) if b["context_perf_ns"] - a["context_perf_ns"] > 20_000_000],
        "selected_roundtrip_ms": stats(s["suspend_resume_s"] * 1000 for s in samples),
        "all_roundtrip_ms": stats(s["suspend_resume_s"] * 1000 for s in raw["raw_samples"]),
        "selected_unwind_ms": stats(s.get("unwind_wall_s", 0) * 1000 for s in samples),
        "selected_sample_ms": stats(s["sample_wall_s"] * 1000 for s in samples),
        "selected_pre_suspend_ms": stats((s["suspend_request_perf_ns"] - s["request_perf_ns"]) / 1e6 for s in samples),
        "first_recorded_sample": timing(raw["raw_samples"][0]), "first_selected_sample": timing(samples[0]),
        "longest_selected_samples": [timing(s) for s in sorted(samples, key=lambda s: -s["sample_wall_s"])[:8]],
        "sampler_lifetime_wall_s": raw["wall_s"], "sampler_setup_s": raw["setup_wall_s"],
        "sampler_process_cpu_s": raw["process_cpu_s"], "sampler_limits": raw["limits"],
        "marker_cpu_window": {"wall_s": cpu_window.get("wall_s"), "process_cpu_s": cpu_window.get("process_cpu_s"),
                              "main_cpu_s": main_cpu.get("cpu_s"), "main_kernel_s": main_cpu.get("kernel_s")},
        "all_sampler_counters": raw["counters"],
    }
    return {
        "mode": mode, "capture_label": folder.name,
        "integrity": {"engine": str(executable), "engine_sha256_actual": actual_sha,
                      "command_sha256": sha(folder / "command.json"), "capture_sha256": capture_sha,
                      "symbol_map_sha256": map_sha, "summary_sha256": sha(symbol_dir / "summary.json"),
                      "engine_hash_matches_command_and_symbol_summary": True,
                      "capture_and_symbol_map_hashes_match_summary": True,
                      "relative_absolute_symbol_checks": summary["relative_absolute_comparison"]},
        "quality": quality, "groups": groups, "pairwise": pairwise,
        "ordered_partition": partition, "named_primary_union": measure(observed_sets, n),
        "matched_function_names": {key: [{"name": name, "samples": count} for name, count in counter.most_common()] for key, counter in matches.items()},
        "top_engine_inclusive": [{"name": name, "samples": count, "fraction": count / n} for name, count in all_functions.most_common(100)],
        "external_leaf_audit": external,
    }


def run_comparisons(root):
    rows = []
    for pattern in ("timer_fixed*/report.json", "timer_free*/report.json", "symbol_control_*/report.json", "symbol_sample_*/report.json"):
        for path in sorted(root.glob(pattern)):
            report, status, command = read(path), read(path.parent / "status.json"), read(path.parent / "command.json")
            if not status.get("ok"):
                continue
            frames = report["end_marker"]["frame"] - report["begin_marker"]["frame"]
            elapsed_ms = (report["end_marker"]["tick_usec"] - report["begin_marker"]["tick_usec"]) / 1000
            rows.append({"label": path.parent.name, "engine_sha256": command["engine_sha256"], "kind": status["kind"],
                         "native_sampling": status.get("native_sampling", False), "frame_ms": report["frame_ms"],
                         "marker_frames": frames, "marker_elapsed_ms": elapsed_ms,
                         "marker_elapsed_per_frame_ms": elapsed_ms / frames,
                         "physics_steps": report["physics_steps"], "steps_per_frame": report["physics_steps"] / frames,
                         "trace_sha256": report["trace_sha256"], "report_sha256": sha(path)})
    return rows


def markdown(data):
    fixed, free = data["runs"]["fixed"], data["runs"]["free"]
    lines = ["# 原生栈归因审计 — " + data["generation"], "",
             "本报告只重新分析已完成的采样、符号映射及相邻验收记录。所有百分比是所选样本的命中份额，包含等待；不是CPU独占时间，也不按相邻采样间隔进行时长加权。", "",
             "## 可核查范围", "",
             "每轮均重新计算实际诊断EXE SHA-256，并与command.json及符号summary一致；原始栈和symbol_map的SHA也与summary一致。RVA使用已有lookup_rva，非叶子返回地址不再减一。两个输入均按 context_perf_ns ∈ [检测begin+50ms, 检测end−50ms) 选择。", "",
             "诊断EXE SHA-256：`" + fixed["integrity"]["engine_sha256_actual"] + "`。", "",
             "| 质量指标 | fixed | free |", "|---|---:|---:|"]
    for label, getter in (
        ("全部/选中样本", lambda q: str(q["total_samples"]) + " / " + str(q["selected_samples"])),
        ("名义裁窗秒数", lambda q: "%.6f" % q["selected_window_s"]),
        ("已解析引擎帧/引擎帧", lambda q: str(q["resolved_engine_frames"]) + " / " + str(q["engine_frames"])),
        ("zero_return / 时间预算截断", lambda q: str(q["terminations"].get("zero_return", 0)) + " / " + str(q["terminations"].get("unwind_time_budget", 0))),
        ("首个上下文距裁窗起点 ms", lambda q: "%.3f" % q["first_context_after_selected_begin_ms"]),
        ("上下文间隔 p50 / p99 / max ms", lambda q: "%.3f / %.3f / %.3f" % tuple(q["context_intervals_ms"][k] for k in ("p50", "p99", "max"))),
        ("选窗暂停往返 sum / p99 / max ms", lambda q: "%.3f / %.3f / %.3f" % tuple(q["selected_roundtrip_ms"][k] for k in ("sum", "p99", "max"))),
        ("全部样本暂停往返最大 ms", lambda q: "%.3f" % q["all_roundtrip_ms"]["max"]),
    ):
        lines.append("| %s | %s | %s |" % (label, getter(fixed["quality"]), getter(free["quality"])))
    lines += ["", "所有映射帧均逐帧校验地址位于相应模块、RVA=PC−模块加载基址。引擎帧100%有函数名，并不意味着ntdll/NVIDIA等外部DLL内部函数已解析。zero_return也是展开终止状态，不是对优化掉的尾调用、inline运行时帧或全部时间覆盖的证明。", "",
              "## 函数族的并集与交集", "",
              "表中每行是对应函数名集合或集合表达式的一次union命中；一条栈同族内只计一次。不同表行可重叠。完整正则、匹配到的函数名、逐族样本index和所有主要族两两交集/并集均在JSON。", "",
              "| 路径/集合 | fixed 样本/比例 | free 样本/比例 |", "|---|---:|---:|"]
    order = ["rendering_draw_anchor", "rendering_submission_path", "canvas_tree", "canvas_cull", "canvas_submit",
             "animation_process_anchor", "animation_update", "animation_writeback", "scene_transform_write_notify", "scene_transform_read",
             "scene_transform_any", "animation_and_transform", "animation_writeback_and_transform", "animation_or_transform",
             "redraw_callback", "redraw_clear", "redraw_script_draw", "redraw_other", "render_or_redraw", "physics_flush_queries",
             "physics_step", "script_dispatch", "other_script_processing", "other_script_idle", "other_script_physics",
             "engine_heap_api", "engine_wait_or_lock", "engine_unlock"]
    for key in order:
        values = [run["groups"][key] for run in (fixed, free)]
        lines.append("| %s | %d / %.2f%% | %d / %.2f%% |" % (LABELS[key], values[0]["samples"], values[0]["fraction"] * 100, values[1]["samples"], values[1]["fraction"] * 100))
    lines += ["", "动画更新族以_process_animation、blend阶段、AnimationNode处理/混合和轨道插值等命名工作为条件；不因泛用Object::set或Variant操作就猜它属于动画。变换族单独记录场景读写/通知，不把全部矩阵数学都算进去。画布提交族包含它调用到的驱动与同步路径，不能改称活跃CPU绘制时间。", "",
              "redraw_clear = redraw_callback ∩ canvas_item_clear/Item::clear；redraw_script_draw = redraw_callback ∩ _gdvirtual__draw_call；其余回调样本为差集。脚本_draw包含同步的原生命令/多边形构建；旧命令清空可能进入GPU驱动资源释放。", "",
              "physics_step的低份额只描述该祖先链；不覆盖所有碰撞对象变换、脏shape更新或其他路径。flush_queries包含其触发的脚本/信号处理，不能称为物理解算器独占。", "",
              "### 明确顺序的互斥样本分组", "",
              "只为展示覆盖，每条栈分配给首个匹配组：physics_flush_queries → physics_step → redraw_callback → animation_update → rendering_submission_path → other_script_processing → 其余。这个人为分配不会产生CPU独占耗时。", "",
              "| 首个匹配组 | fixed | free |", "|---|---:|---:|"]
    for a, b in zip(fixed["ordered_partition"], free["ordered_partition"]):
        lines.append("| %s | %d / %.2f%% | %d / %.2f%% |" % (LABELS.get(a["group"], a["group"]), a["samples"], a["fraction"] * 100, b["samples"], b["fraction"] * 100))
    lines += ["", "## 外部DLL叶子：沿已知引擎祖先归因", "",
              "外部RVA保留原名，不给ntdll或nvoglv64内部地址编造函数名。属性可重叠；另外提供顺序分组：首个引擎帧前的NVIDIA模块 → 已命名引擎heap API → 已命名等待/加锁 → 已命名解锁 → 其余。NVIDIA路径内可能分配、同步或执行CPU工作，仅凭这些栈不能拆开。", ""]
    for dll in ("ntdll.dll", "nvoglv64.dll"):
        lines += ["### " + dll, "", "| 分类/属性 | fixed | free |", "|---|---:|---:|"]
        ex = [run["external_leaf_audit"][dll] for run in (fixed, free)]
        lines.append("| 叶子总数 / 全样本比例 | %d / %.2f%% | %d / %.2f%% |" % (ex[0]["samples"], ex[0]["fraction_of_selected"] * 100, ex[1]["samples"], ex[1]["fraction_of_selected"] * 100))
        for a, b in zip(ex[0]["ordered_partition"], ex[1]["ordered_partition"]):
            lines.append("| %s（DLL叶子内部比例） | %d / %.2f%% | %d / %.2f%% |" % (a["group"], a["samples"], a["fraction"] * 100, b["samples"], b["fraction"] * 100))
        for key in ("rendering_submission_path", "redraw_clear", "redraw_script_draw", "polygon_create", "polygon_free", "physics_step"):
            a, b = [x["attributes"][key] for x in ex]
            lines.append("| ∩ %s | %d | %d |" % (LABELS[key], a["samples"], b["samples"]))
        lines += ["", "最近的已解析引擎符号（绝对数量；下表行在每列互斥）：", "", "| 最近引擎符号 | fixed | free |", "|---|---:|---:|"]
        counters = [collections.Counter({row["name"]: row["samples"] for row in x["nearest_engine_functions"]}) for x in ex]
        names = sorted(set(counters[0]) | set(counters[1]), key=lambda name: -(counters[0][name] + counters[1][name]))[:12]
        for name in names:
            lines.append("| `%s` | %d | %d |" % (pretty_name(name).replace("|", "\\|"), counters[0][name], counters[1][name]))
    lines += ["", "JSON保存每类代表栈的sample index、外部前缀、全部已解析引擎祖先及最近调用点文件/行，能回到原始记录复查。例如request_polygon与free_polygon分别证实新命令构建、旧命令清理也会进入驱动，不能把全部驱动叶子份额只归到最终render或GPU活跃时间。", "",
              "## 时序扰动与取样盲区", ""]
    for mode, run in data["runs"].items():
        q = run["quality"]
        first = q["first_selected_sample"]
        large = sum(row["ms"] > 100 for row in q["context_gaps_over_20ms"])
        lines.append("- **%s**：选窗首个sample index=%d，总调用%.3f ms，其中request→suspend_request %.3f ms、暂停往返%.3f ms、实际unwind %.3f ms。选窗内有%d个>100ms上下文间隔；完整sample调用时间合计%.3f s，暂停往返合计%.3f ms。" % (mode, first["index"], first["sample_ms"], first["request_to_suspend_ms"], first["roundtrip_ms"], first["unwind_ms"], large, q["selected_sample_ms"]["sum"] / 1000, q["selected_roundtrip_ms"]["sum"]))
    lines += ["", "时序判断须使用当前组上表的数据。若request→suspend_request出现长延迟，该区间包含模块/线程刷新，也可能受调度影响；不能把完整sample调用时间当作目标暂停或栈展开时间。选窗起点到首个上下文的未覆盖区间是另一个问题，不会因裁50 ms自动消失。", "",
              "样本是非均匀、相关的离散观察。暂停往返总和不是程序净减速；恢复后展开与采样进程运行还会带来调度/缓存影响。线程CPU计数另外采用status.cpu_window；它是未裁边的marker窗，既不是整个sampler生命周期，也不是精确裁窗CPU时间。", "",
              "## 构建与运行口径", "",
              "本轮诊断是相同4.7.2源码基础的LLVM-MinGW O2、DWARF4、无LTO编辑器构建；D3D12/ANGLE/AccessKit/WinRT关闭、Vulkan保留。构建还包含为xatlas编译补充stdlib声明的兼容性改动。它与官方发布二进制、编译器/库/链接选项不同，不能把这里的份额直接乘到官方帧耗时。", "",
              "下表用各报告内部的 begin/end tick 与frame差计算描述性的marker均值；原始报告p50/P95另列。free的运行轨迹和每帧物理步密度不同，不能当严格相同工作量A/B；固定组的trace哈希可直接核查。", "",
              "| 运行 | marker均值 ms/帧 | 报告p50/P95 ms | 物理步/帧 | trace前12位 |", "|---|---:|---:|---:|---|"]
    for row in data["run_comparisons"]:
        lines.append("| %s | %.3f | %.3f / %.3f | %.3f | `%s` |" % (row["label"], row["marker_elapsed_per_frame_ms"], row["frame_ms"]["p50"], row["frame_ms"]["p95"], row["steps_per_frame"], row["trace_sha256"][:12]))
    lines += ["", "单次custom control与sample之间的差值不是采样开销的可靠估计；顺序、缓存和自由模式的工作组成都可能变化。共同比例/调用链用于筛选原生工作方向，再与官方构建的定量阶段计时及干预实测交叉验证。", "",
              "## 重现", "", "分析脚本：`analyze_native_attribution.py`。JSON包含完整定义、交集、样本membership、输入哈希和代表栈，未重跑引擎，也未修改游戏或引擎源文件。", ""]
    return "\n".join(lines)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("root")
    parser.add_argument("--suffix", default="01")
    parser.add_argument("--generation", default="v4")
    parser.add_argument("--stem", default="native_attribution_v4")
    args = parser.parse_args()
    root = Path(args.root)
    hashes = {}
    runs = {mode: analyze(root, mode, args.suffix, hashes) for mode in ("fixed", "free")}
    data = {"schema": "native_attribution_audit_v1", "generation": args.generation,
            "semantics": "unweighted wall-time main-thread stack-hit counts, not CPU-exclusive cost",
            "quantile_method": "linear interpolation at (n-1)*p", "patterns": PATTERNS, "derived_set_definitions": DERIVED,
            "ordered_partition_precedence": PARTITION_ORDER + ["other_or_unclassified"],
            "runs": runs, "run_comparisons": run_comparisons(root)}
    (root / (args.stem + ".json")).write_text(json.dumps(data, ensure_ascii=False, indent=2), "utf-8")
    (root / (args.stem + ".md")).write_text(markdown(data), "utf-8")
    print(json.dumps({mode: {"n": run["quality"]["selected_samples"],
                            "groups": {k: v["samples"] for k, v in run["groups"].items()},
                            "external": {dll: {"samples": e["samples"], "partition": [{"group": p["group"], "samples": p["samples"]} for p in e["ordered_partition"]]}
                                         for dll, e in run["external_leaf_audit"].items() if dll in ("ntdll.dll", "nvoglv64.dll")}}
                      for mode, run in runs.items()}, ensure_ascii=False))


if __name__ == "__main__":
    main()
