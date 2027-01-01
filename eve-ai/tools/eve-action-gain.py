"""Measure single-change wins and fit a very small paired action model.

Every observation comes from an exact replay to the same decision. Each arm
then plays to the end against a reacting opponent. Outcomes of arms from one
seed are correlated, so aggregate within each game before reporting error.
Absolute battle clocks only. End-relative positions are for diagnosis.
"""
import argparse
import hashlib
import json
import os
import sys
from pathlib import Path

if os.getenv("STAR_PYDEP"):
    sys.path.insert(0, os.environ["STAR_PYDEP"])
import numpy as np
from scipy.optimize import minimize
from scipy.special import expit

root = Path(os.environ["STAR_LAB"]) / "mirror"


def read(f):
    return json.loads(f.read_text(encoding="utf8"))


def save(f, data):
    f.write_text(json.dumps(data, allow_nan=False, separators=(",", ":")), encoding="utf8")


def fold(seed):
    return int.from_bytes(hashlib.blake2s(str(seed).encode(), digest_size=4).digest(), "big") % 5


def stream(names, locked):
    used = set()
    spec = None
    source = hashlib.sha256()
    frames = []
    skipped = set()
    for key in names:
        assert key.isidentifier()
        d = root / key
        m = read(d / "manifest.json")
        current = {k: m[k] for k in ("axes", "rules", "actor", "ai", "version", "at", "count")}
        assert current["actor"] in ("p", "z")
        assert spec is None or current == spec
        spec = current
        assert (m["subset"] == "validation" if locked else m["subset"] == "train")
        assert m["mode"] == "all" and m["bucket"] == "all" and min(m["at"]) >= 0
        assert read(d / "report.json")["games"] == len(m["jobs"]) == m["eligible"]
        source.update((d / "manifest.json").read_bytes())
        for job in m["jobs"]:
            seed = job["seed"]
            assert seed not in used and (seed % 5 == 0) == locked
            used.add(seed)
            f = d / "deals" / (str(seed) + ".json")
            source.update(f.read_bytes())
            row = read(f)
            assert row["seed"] == seed and row["flip"] == job["flip"] and row["w"] in ("p", "z")
            keys = set()
            for q in row["points"]:
                assert q["requested"] in m["at"] and q["index"] not in keys
                keys.add(q["index"])
                arms = q["arms"]
                assert arms[0]["label"] == "original" and arms[0]["w"] == row["w"]
                assert len({json.dumps(a["order"]) for a in arms}) == len(arms)
                if len(arms) < 2 or any(a["hidden"] or a["w"] not in ("p", "z") for a in arms):
                    skipped.add((seed, q["index"]))
                    continue
                x = np.array([a["vector"] for a in arms], dtype=np.float64)
                assert x.shape == (len(arms), len(m["axes"])) and np.isfinite(x).all()
                y = np.array([float(a["w"] == m["actor"]) for a in arms])
                frames.append((seed, q["requested"], x, y, arms))
    assert spec and frames
    print(len(used), "games", len(frames), "decisions", len(skipped), "excluded",
          sum(int(np.ptp(y) > 0) for _, _, _, y, _ in frames), "informative")
    return spec, frames, source.hexdigest()


def fit(frames, scale):
    # Equal total weight per source game and per candidate pair in each
    # position. Never include menu rank, policy preference or future state.
    groups = {}
    for seed, _, x, y, _ in frames:
        usable = [(i, j) for i, a in enumerate(y) for j, b in enumerate(y) if a > b]
        if usable:
            groups.setdefault(seed, []).append(np.array([x[i] - x[j] for i, j in usable]))
    assert groups
    data, mass = [], []
    for events in groups.values():
        for d in events:
            data.append(d)
            mass.extend([1.0 / (len(events) * len(d))] * len(d))
    z, w = np.concatenate(data), np.array(mass)
    assert abs(w.sum() - len(groups)) < 1e-7

    def objective(theta):
        logit = z @ theta
        return (w @ np.logaddexp(0, -logit) + 0.5 * scale * (theta @ theta),
                scale * theta - (w * expit(-logit)) @ z)

    result = minimize(objective, np.zeros(z.shape[1]), jac=True, method="L-BFGS-B")
    assert result.success and np.isfinite(result.x).all()
    return result.x


def interval(groups):
    n = len(groups)
    if not n:
        return None
    a = np.array([np.mean(y) for y in groups.values()])
    se = a.std(ddof=1) / n ** 0.5 if n > 1 else None
    return {"games": n, "mean": float(a.mean()), "se": float(se) if n > 1 else None}


def report(pairs, threshold):
    loss = {}
    outcome = {}
    metrics = {}

    def add(label, a, b, seed):
        m = metrics.setdefault(label, dict(samples=0, helped=0, hurt=0, by_seed={}))
        m["samples"] += 1
        m["helped"] += int(b > a)
        m["hurt"] += int(b < a)
        m["by_seed"].setdefault(seed, []).append(float(b - a))

    for frame, scores in pairs:
        seed, t, x, y, arms = frame
        i = int(scores.argmax())
        if scores[i] - scores[0] < threshold:
            i = 0
        a, b = y[0], y[i]
        outcome.setdefault(seed, []).append(b - a)
        add("all", a, b, seed)
        add("clock/" + str(t), a, b, seed)
        if i:
            add("changes", a, b, seed)
            add("choice/" + arms[i]["label"], a, b, seed)
        # Descriptive upper bound only. No classifier gets access to it.
        add("oracle", a, y.max(), seed)
        for index, arm in enumerate(arms[1:], 1):
            add("alternative/" + arm["label"], a, y[index], seed)
        diffs = (scores[:, None] - scores[None, :])[y[:, None] > y[None, :]]
        if diffs.size:
            loss.setdefault(seed, []).append(np.logaddexp(0, -diffs).mean())

    for v in metrics.values():
        v.update(interval(v.pop("by_seed")))
    return dict(labels=interval(loss), gain=interval(outcome), actions=metrics)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("name")
    parser.add_argument("sources", nargs="+")
    parser.add_argument("--locked", action="store_true")
    cfg = parser.parse_args()
    assert cfg.name.isidentifier() and cfg.name not in cfg.sources
    dest = root / cfg.name
    spec, frames, digest = stream(cfg.sources, cfg.locked)
    path = dest / "gain.json"
    if cfg.locked:
        frozen = read(path)
        assert frozen["spec"] == spec and frozen["digest"] != digest
        weight = np.asarray(frozen["weights"])
        assert len(weight) == len(spec["axes"])
        report_data = report([(v, v[2] @ weight) for v in frames], frozen["threshold"])
        report_data.update({"digest": digest, "reference": hashlib.sha256(path.read_bytes()).hexdigest()})
        target = dest / "reserved.json"
        if target.exists():
            assert read(target) == report_data
        else:
            save(target, report_data)
        print("reserved", report_data["labels"], report_data["actions"]["all"])
        return
    assert not path.exists()
    dest.mkdir(exist_ok=True, parents=True)
    grid = []
    threshold = 0.20
    for scale in (1.5, 6, 24, 96):
        out = []
        for k in range(5):
            theta = fit([v for v in frames if fold(v[0]) != k], scale)
            out.extend((v, v[2] @ theta) for v in frames if fold(v[0]) == k)
        assert len(out) == len(frames)
        r = report(out, threshold)
        print(scale, r["labels"], r["actions"]["all"])
        grid.append(dict(scale=scale, report=r))
    selected = min(grid, key=lambda r: r["report"]["labels"]["mean"])
    weight = fit(frames, selected["scale"])
    save(path, dict(spec=spec, digest=digest, grid=grid, selected=selected["scale"],
                    weights=weight.tolist(), threshold=threshold))
    print("scaled", selected["scale"], "features",
          [(k, round(w, 3)) for k, w in sorted(zip(spec["axes"], weight), key=lambda t: -abs(t[1]))[:8]])


if __name__ == "__main__":
    main()
