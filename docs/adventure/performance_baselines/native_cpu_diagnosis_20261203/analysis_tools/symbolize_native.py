"""只用本轮精确诊断可执行文件离线解析原生墙钟栈，不查找网络符号。"""
from pathlib import Path
import argparse, collections, hashlib, json, os, struct, subprocess


def digest(path):
    with Path(path).open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def symbolize(capture_path, executable, symbolizer, destination):
    capture_path, executable, destination = map(Path, (capture_path, executable, destination))
    raw = json.loads(capture_path.read_text("utf-8"))
    command = json.loads((capture_path.parent / "command.json").read_text("utf-8"))
    expected = command["engine_sha256"]
    actual = digest(executable)
    assert actual == expected, "Wrong executable: symbols must match this exact run"
    ids = {m["id"] for m in raw["modules"] if Path(m["path"]).name.lower() == executable.name.lower()}
    assert len(ids) == 1, "Expected exactly one matching engine module"
    module_id = next(iter(ids))
    rvas = sorted({int(f["lookup_rva"], 16) for s in raw["raw_samples"] for f in s.get("frames", []) if f["module_id"] == module_id})
    assert rvas, "No engine addresses captured"
    destination.mkdir(exist_ok=False)
    (destination / "addresses.txt").write_text("\n".join(hex(x) for x in rvas) + "\n", "utf-8")
    # --relative-address直接采用PE相对映像地址，不用运行时ASLR基址。
    arguments = [str(symbolizer), "--no-debuginfod", "--relative-address", "--inlines", "--demangle", "--output-style=JSON", "--obj=" + str(executable)]
    offline_env=dict(os.environ)
    for key in ("LLVM_SYMBOLIZER_OPTS", "DEBUGINFOD_URLS"):
        offline_env.pop(key,None)
    with (destination / "addresses.txt").open("rb") as source, (destination / "symbolizer.jsonl").open("wb") as output, (destination / "symbolizer.stderr").open("wb") as error:
        done = subprocess.run(arguments, stdin=source, stdout=output, stderr=error, timeout=300, env=offline_env)
    assert done.returncode == 0, "llvm-symbolizer failed"
    rows = [json.loads(line) for line in (destination / "symbolizer.jsonl").read_text("utf-8").splitlines() if line.strip()]
    assert len(rows) == len(rvas), (len(rows), len(rvas))
    mapping = {hex(address): result for address, result in zip(rvas, rows)}
    # 额外校验：相对地址和PE首选映像基址+RVA两种解析必须一致。
    with executable.open("rb") as stream:
        stream.seek(60); nt = struct.unpack("<I", stream.read(4))[0]
        stream.seek(nt + 24 + 24); image_base = struct.unpack("<Q", stream.read(8))[0]
    selected = rvas[::max(1, len(rvas) // 10)][:10]
    absolute_args = [x for x in arguments if x != "--relative-address"]
    absolute = subprocess.run(absolute_args, input="".join(hex(image_base + x) + "\n" for x in selected), capture_output=True, text=True, timeout=120, env=offline_env)
    assert absolute.returncode == 0
    absolute_rows = [json.loads(x) for x in absolute.stdout.splitlines() if x.strip()]
    address_validation = len(absolute_rows) == len(selected) and all(a.get("Symbol") == mapping[hex(r)].get("Symbol") for r, a in zip(selected, absolute_rows))
    validation_resolved=sum(any(s.get("FunctionName") not in (None, "", "??") for s in row.get("Symbol", [])) for row in absolute_rows)
    assert address_validation and validation_resolved>0, "RVA/base address interpretation failed or produced no real symbols"
    (destination / "symbol_map.json").write_text(json.dumps(mapping, ensure_ascii=False), "utf-8")
    window = raw["window_detection"]
    assert raw.get("native_window_ok", True) and isinstance(window.get("begin_perf_ns"), int) and isinstance(window.get("end_perf_ns"), int), "Live marker window unavailable: this capture is not suitable for steady-window attribution"
    begin, end = window["begin_perf_ns"] + 50_000_000, window["end_perf_ns"] - 50_000_000
    samples = [s for s in raw["raw_samples"] if begin <= s.get("context_perf_ns", -1) < end]
    assert samples, "No conservative-window samples"
    modules = {m["id"]: m for m in raw["modules"]}
    leaf, inclusive, leaf_module, terminations, depths = collections.Counter(), collections.Counter(), collections.Counter(), collections.Counter(), []
    resolved = engine_frames = 0
    for sample in samples:
        functions = []
        frames = sample.get("frames", [])
        depths.append(len(frames)); terminations[sample.get("unwind_status", "missing")] += 1
        for index, frame in enumerate(frames):
            names = []
            if frame["module_id"] == module_id:
                engine_frames += 1
                symbols = mapping[frame["lookup_rva"]].get("Symbol", [])
                names = [s["FunctionName"] for s in symbols if s.get("FunctionName") not in (None, "", "??")]
                resolved += bool(names)
            if not names:
                module = modules.get(frame["module_id"], {}).get("name", "unknown")
                names = [module + ":" + str(frame.get("rva"))]
            functions.extend(names)
            if index == 0:
                leaf[names[0]] += 1
                leaf_module[modules.get(frame["module_id"], {}).get("name", "unknown")] += 1
        inclusive.update(set(functions))
    def ranked(counter):
        return [{"name": name, "samples": n, "fraction": n / len(samples)} for name, n in counter.most_common()]
    summary = {
        "capture": str(capture_path), "capture_sha256": digest(capture_path), "engine": str(executable), "engine_sha256": actual,
        "symbolizer": str(symbolizer), "arguments": arguments, "symbol_map_sha256": digest(destination / "symbol_map.json"),
        "image_base": hex(image_base), "relative_absolute_comparison": {"ok": address_validation, "checked_addresses": len(selected), "resolved_addresses": validation_resolved},
        "engine_module_id": module_id, "unique_engine_addresses": len(rvas), "total_samples": len(raw["raw_samples"]),
        "selected_samples": len(samples), "selected_window_perf_ns": [begin, end], "selected_window_s": (end - begin) / 1e9,
        "selected_engine_frames": engine_frames, "resolved_engine_frames": resolved,
        "resolved_engine_fraction": resolved / engine_frames if engine_frames else 0,
        "depth_mean": sum(depths) / len(depths), "depth_min": min(depths), "depth_max": max(depths),
        "terminations": dict(terminations), "leaf_modules": ranked(leaf_module), "leaf_functions": ranked(leaf), "inclusive_functions": ranked(inclusive),
        "notes": ["Wall-clock main-thread stack samples including waits, not scheduler-confirmed CPU-exclusive samples.", "Each function counted at most once per stack for inclusive counts; inclusive rows overlap and must not be added.", "Leaf uses the first symbol including inline attribution; unknown external modules retain module/RVA without invented function names.", "50ms removed from each detected marker boundary; log polling and variable sample duration leave timing and cadence uncertainty."]
    }
    (destination / "summary.json").write_text(json.dumps(summary, ensure_ascii=False, indent=2), "utf-8")
    print(json.dumps({k: v for k, v in summary.items() if k not in ("leaf_functions", "inclusive_functions")}, ensure_ascii=False))
    print("TOP_LEAVES", json.dumps(summary["leaf_functions"][:20], ensure_ascii=False))
    print("TOP_INCLUSIVE", json.dumps(summary["inclusive_functions"][:35], ensure_ascii=False))


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("capture"); parser.add_argument("engine"); parser.add_argument("symbolizer"); parser.add_argument("destination")
    args = parser.parse_args()
    symbolize(args.capture, args.engine, args.symbolizer, args.destination)
