"""Learn small deterministic move-ordering trees from paired continuations.

Run offline with numpy, scipy and LightGBM. The browser and the referee
only need integer splits. Keep all alternatives, styles and both seating
orders belonging to a shared seed in a single fold.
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
import lightgbm as lgb

root = Path(os.environ["STAR_LAB"])
args = argparse.ArgumentParser()
args.add_argument("name")
args.add_argument("sources", nargs="+")
args.add_argument("--picks", action="store_true", help="rank complete-match draft counterfactuals")
args.add_argument("--partial", action="store_true", help="explore incomplete training folds only")
args.add_argument("--locked", action="store_true", help="evaluate a frozen model on reserved seeds only")
args.add_argument("--threads", type=int, default=2)
args.add_argument("--horizon-p", type=int, default=0, help="maximum plant continuation seconds in training only")
args.add_argument("--horizon-z", type=int, default=0, help="maximum zombie continuation seconds in training only")
cfg = args.parse_args()
assert cfg.name.isidentifier() and all(t.isidentifier() for t in cfg.sources)
assert not (cfg.locked and cfg.partial)
horizons = {"p": cfg.horizon_p, "z": cfg.horizon_z}
assert all(n >= 0 for n in horizons.values()) and not (cfg.picks and any(horizons.values()))
dst = root / "rank" / cfg.name
dst.mkdir(exist_ok=True, parents=True)


def read(f):
    return json.loads(f.read_text(encoding="utf-8"))


def write(f, data):
    f.write_text(json.dumps(data, separators=(",", ":"), ensure_ascii=False), encoding="utf-8")


def bucket(seed):
    return int.from_bytes(hashlib.blake2s(str(seed).encode(), digest_size=4).digest(), "big") % 4


axes, rules, revision = None, None, None
used, cases, games = set(), {"p": [], "z": []}, {}
for tag in cfg.sources:
    source = root / "mirror" / tag
    manifest = read(source / "manifest.json")
    if not axes:
        axes, rules, revision = (manifest[k] for k in ("axes", "rules", "rev"))
    assert axes == manifest["axes"] and rules == manifest["rules"] and revision == manifest["rev"]
    for seed in manifest["seeds"]:
        assert seed not in used
        used.add(seed)
        if (seed % 5 == 0) != cfg.locked:
            continue
        fi = source / "blocks" / (str(seed) + ".json")
        if cfg.partial and not fi.exists():
            continue
        d = read(fi)
        assert d["seed"] == seed and d["holdout"] == cfg.locked
        games[seed] = len(d["rows"])
        for r in d["rows"]:
            limit = horizons[r["s"]]
            if not cfg.locked and limit and manifest["seconds"] > limit:
                continue
            # The network never sees the order proposals were generated in,
            # the hidden RNG, game seed, match result or the rival's next move.
            tx = np.array(r["list"], dtype=np.float64)
            assert tx.shape[1] == len(axes) and np.isfinite(tx).all()
            # No float threshold differences between JS and LightGBM.
            x = np.floor(tx * 1000.0 + .5)
            sim = np.array([o["values"] for o in r["obs"]])
            end = np.array([o["ends"] for o in r["obs"]])
            assert sim.shape[1] == x.shape[0] and np.isfinite(sim).all()
            assert np.all((end == 0) | (sim == end))
            y = sim.mean(axis=0)
            # Reward separating choices with repeatable differences. Label
            # ties where a tiny advantage is likely just evaluation noise.
            spread = float(np.ptp(y))
            noise = float((sim - sim.mean(axis=1, keepdims=True)).std(axis=0).mean())
            weight = min(1., spread / (.25 + noise)) * (.55 if len(sim) < 2 else 1.)
            hit = np.floor(8.0 * (y - y.min()) / max(.18, spread) + .5).astype(np.int32)
            cases[r["s"]].append((bucket(seed), x, y, weight, hit, r["why"], end.mean(axis=0)))
print("LightGBM", lgb.__version__, "reserved" if cfg.locked else "train", len(games),
      "seed pairs", {s:len(v) for s,v in cases.items()})
assert cases["p"] and cases["z"]
signature = dict(axes=axes, rules=rules, revision=revision, sources=cfg.sources, type="draft" if cfg.picks else "turn")
if any(horizons.values()):
    signature["horizons"] = horizons
assert ("opponentPicks" in axes) == cfg.picks
rounds = (12, 24, 40, 64)
methods = ("lambdarank", "regression")


def arrays(groups):
    n = [len(row[1]) for row in groups]
    x = np.concatenate([row[1] for row in groups])
    return n, x


def train(groups, method, n):
    useful = [r for r in groups if r[3] > .04 and np.ptp(r[4]) > 0]
    counts, x = arrays(useful)
    if method == "lambdarank":
        y = np.concatenate([r[4] for r in useful])
    else:
        y = np.concatenate([np.clip(r[2]-r[2].mean(), -.75, .75) for r in useful])
    w = np.repeat([r[3] for r in useful], counts)
    data = lgb.Dataset(x, label=y, weight=w,
                       group=counts if method == "lambdarank" else None, feature_name=axes)
    settings = dict(objective=method, metric="None", learning_rate=.065, max_depth=3,
                    num_leaves=7, min_data_in_leaf=28, max_bin=95, verbosity=-1,
                    lambda_l2=5., num_threads=cfg.threads, seed=116,
                    deterministic=True, force_col_wise=True, feature_fraction=.91,
                    feature_fraction_seed=6041)
    if method == "lambdarank":
        settings.update(label_gain=list(range(9)), lambdarank_truncation_level=3)
    return lgb.train(settings, data, num_boost_round=n)


def metrics(groups, flat):
    # Counterfactual decision utility averaged per group. A 0 result in 'end'
    # means censored and never counts as a win. No causal claims for y.
    rows, at = [], 0
    for group in groups:
        _, x, y, _, _, _, end = group
        vals = flat[at:at+len(x)]
        at += len(x)
        m = int(np.argmax(vals))
        pairs = np.triu_indices(len(y), 1)
        diff = y[pairs[0]] - y[pairs[1]]
        gap = vals[pairs[0]] - vals[pairs[1]]
        valid = np.abs(diff) >= .08
        hit = ((diff[valid]*gap[valid] > 0) + (gap[valid] == 0) * .5)
        rows.append([y[m]-y.mean(), y[m]-y[0], y.max()-y[m], end[m]-end[0], m!=0,
                     hit.sum(), len(hit), end[m]-end.mean()])
    d = np.array(rows)
    a = d.mean(axis=0)
    return dict(n=len(rows), advantage=round(a[0], 5), vsOriginal=round(a[1], 5),
                regret=round(a[2], 5), terminalDelta=round(a[3], 5),
                changed=round(a[4], 4), ordering=round(d[:,5].sum()/max(1, d[:,6].sum()), 5),
                terminalVsMean=round(a[7], 5))


def compact(q):
    if "leaf_value" in q:
        return int(round(q["leaf_value"] * 1000000))
    assert q["decision_type"] == "<=" and q["missing_type"] == "None"
    return [q["split_feature"], int(np.floor(q["threshold"])),
            compact(q["left_child"]), compact(q["right_child"])]


def walk(q, x):
    while isinstance(q, list):
        q = q[2 if x[q[0]] <= q[1] else 3]
    return q


def predict(trees, x):
    return np.array([sum(walk(q, r) for q in trees) for r in x]) / 1e6


def dump_model(model):
    return [compact(t["tree_structure"]) for t in model.dump_model()["tree_info"]]


def measure(groups, trees):
    _, x = arrays(groups)
    result = metrics(groups, predict(trees, x))
    by = {}
    for why in sorted({r[5] for r in groups}):
        g = [r for r in groups if r[5] == why]
        by[why] = metrics(g, predict(trees, arrays(g)[1]))
    return {**result, "where": by}

if cfg.locked:
    packed = read(dst / "trees.json")
    meta = read(dst / "validation.json")
    assert meta["signature"] == signature and not meta["partial"]
    check = {}
    for s, groups in cases.items():
        check[s] = measure(groups, packed[s]["trees"])
        print(s, {k:v for k,v in check[s].items() if k!="where"})
    write(dst / "reserved.json", check)
    sys.exit(0)

out, check, samples = {"rules":rules}, {}, {}
for s, groups in cases.items():
    # Choose capacity on four whole-seed folds. The untouched fifths are
    # measured only with --locked after freezing and exporting.
    scores = {(m,n): [] for m in methods for n in rounds}
    ordered = []
    for fold in range(4):
        train_rows = [r for r in groups if r[0] != fold]
        dev_rows = [r for r in groups if r[0] == fold]
        ordered += dev_rows
        tx = arrays(dev_rows)[1]
        for method in methods:
            fit = train(train_rows, method, max(rounds))
            for n in rounds:
                scores[method,n].append(fit.predict(tx, num_iteration=n, num_threads=cfg.threads))
    results = []
    for (m,n), pred in scores.items():
        val = metrics(ordered, np.concatenate(pred))
        results.append(dict(method=m, rounds=n, **val))
    def selection(row):
        return row["advantage"] + .13 * (row["ordering"] - .5) + .12 * row["terminalVsMean"]
    best = max(results, key=selection)
    # Prefer the smaller tree ensemble within sampling noise.
    best = min([r for r in results if selection(r) >= selection(best)-.0025],
               key=lambda r: (r["rounds"], -selection(r)))
    print(s, best)
    model = train(groups, best["method"], best["rounds"])
    trees = dump_model(model)
    x = arrays(groups)[1]
    expected = model.predict(x, num_threads=cfg.threads)
    actual = predict(trees,x)
    error = float(np.max(np.abs(actual-expected)))
    assert error < .00004, error
    idx = np.unique(np.round(np.linspace(0,len(x)-1,48)).astype(int))
    samples[s] = [[x[i].astype(int).tolist(), round(float(expected[i]),9)] for i in idx]
    importance = np.argsort(-model.feature_importance(importance_type="gain"))[:10]
    check[s] = dict(best=best, tests=results, error=error, neutral=int(sum(1 for r in groups if r[3]<.04)), important=[axes[i] for i in importance])
    # Scale of a move's score relative to alternatives from the SAME state.
    spread = []
    for raw, fold in zip(scores[best["method"],best["rounds"]], range(4)):
        at = 0
        for row in groups:
            if row[0] != fold:
                continue
            n = len(row[1])
            spread.append(np.ptp(raw[at:at+n]))
            at += n
    out[s] = {"scale":max(1,round(float(np.percentile(spread,75))*1e6)), "trees":trees}
    if cfg.picks:
        # Choose the side and size of the residual on out-of-fold predictions.
        # No reserved results are used to decide whether a side gets a prior.
        signal = max(0, 2*best["ordering"]-1) if best["vsOriginal"] > 0 else 0
        out[s]["support"] = round(1000 * signal)
    print("focus", ",".join(check[s]["important"]), "max error",round(error,8), "scale",out[s]["scale"])
target, var = ("pick-model.js", "draftRanker") if cfg.picks else ("turn-model.js", "ranker")
code = "// Generated by tools/eve-rank.py on grouped move continuations.\nexport const " + var + "=" + json.dumps(out, separators=(",", ":")) + "\n"
write(dst/"trees.json", out)
write(dst/"validation.json", dict(signature=signature,partial=cfg.partial,version=lgb.__version__,data=check))
write(dst/"examples.json", samples)
(dst/target).write_text(code, encoding="utf-8")
print("Exported",len(code),"bytes")
