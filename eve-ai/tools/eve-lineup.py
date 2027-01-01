"""Compare hypothetical completed hands under matched public drafts.

Each seed contributes equal weight and stays inside one fold. A leaf model
predicts marginal utility among the options available for that deal. This is
not a calibrated probability and cannot estimate the human score.
"""
import argparse
import hashlib
import json
import os
import sys
from pathlib import Path

if os.getenv("STAR_PYDEP"):
    sys.path.insert(0, os.environ["STAR_PYDEP"])
os.environ.setdefault("OPENBLAS_NUM_THREADS","1")
import numpy as np
import lightgbm as lgb

args=argparse.ArgumentParser()
args.add_argument("tag")
args.add_argument("--threads",type=int,default=1)
a=args.parse_args()
assert a.tag.isidentifier() and 1<=a.threads<=12
root=Path(os.environ["STAR_LAB"])/"mirror"/a.tag
raw=(root/"slates.json").read_bytes()
doc=json.loads(raw)
columns=doc["channels"]
assert doc["n"]>=4 and len(doc["sets"])>=64
groups=[]
seen=set()
for d in doc["sets"]:
    assert d["seed"] not in seen and d["seed"] % 5
    seen.add(d["seed"])
    rows=d["rows"]
    x=np.array([q["x"] for q in rows],dtype=np.float64)
    y=np.array([q["won"]/q["n"] for q in rows],dtype=np.float64)
    old=np.array([r["before"] for r in rows])
    assert x.shape==(len(y),len(columns)) and np.isfinite(x).all()
    assert (0<=y).all() and (y<=1).all() and y.shape==old.shape
    # Keep an entire evolutionary generation in the same fold. Nearby
    # policies are correlated, and all counterfactuals share a common deal.
    groups.append((d["i"]%4,x,y,old))


def fit(groups,method,iterations):
    used=[r for r in groups if np.ptp(r[2])>0]
    x=np.concatenate([q[1] for q in used])
    n=[len(q[1]) for q in used]
    w=np.repeat(16.0/np.array(n),n)
    if method=="lambdarank":
        y=np.concatenate([np.rint(r[2]*4) for r in used]).astype(np.int32)
    else:
        y=np.concatenate([r[2]-r[2].mean() for r in used])
    dataset=lgb.Dataset(x, label=y, weight=w, group=n if method=="lambdarank" else None)
    cfg=dict(objective=method,metric="None",learning_rate=.065,lambda_l2=8.,num_leaves=9,
             max_depth=4,min_data_in_leaf=24,max_bin=48,num_threads=a.threads,seed=23690,
             feature_fraction=.83,feature_fraction_seed=654,deterministic=True,force_col_wise=True,verbosity=-1)
    if method=="lambdarank":
        cfg.update(label_gain=list(range(5)),lambdarank_truncation_level=4)
    return lgb.train(cfg,dataset,num_boost_round=iterations)


def metrics(rows):
    evidence=[]
    for y,base,q in rows:
        i,j=np.triu_indices(len(y),1)
        sign=y[i]-y[j]
        eligible=np.flatnonzero(np.abs(sign)>.2)
        if len(eligible):
            order=np.sign((q[i]-q[j])*sign)[eligible]
            ranking=(order.mean()+1)/2.
        else:
            ranking=np.nan
        # Average over exact ties. Never win a tie by seeing source order.
        chosen=y[q==np.max(q)].mean()
        benchmark=y[base==np.max(base)].mean()
        evidence.append((ranking,chosen,benchmark,chosen-y.mean(),chosen-benchmark))
    r=np.array(evidence)
    gap=r[:,4]
    m=np.nanmean(r,axis=0)
    return {**{k:round(float(v),5) for k,v in zip(["ordering","top","old","vsMean","vsOld"],m)},
            "se":round(float(np.std(gap,ddof=1)/np.sqrt(len(gap))),5)}


def integer(t):
    if "leaf_value" in t:
        return int(np.rint(t["leaf_value"]*1e6))
    assert t["decision_type"]=="<=" and t["missing_type"]=="None"
    return [t["split_feature"],int(np.floor(t["threshold"])),integer(t["left_child"]),integer(t["right_child"])]


methods=("regression","lambdarank")
sizes=(12,24,48,80)
# Choose raw fit by pairwise concordance, then calibrate how much it
# can refine the incumbent prior. Lock before independent policy games.
results={}
for method in methods:
    pred={size:[] for size in sizes}
    for fold in range(4):
        model=fit([g for g in groups if g[0]!=fold],method,max(sizes))
        targets=[g for g in groups if g[0]==fold]
        data=np.concatenate([r[1] for r in targets])
        for size in sizes:
            output=model.predict(data,num_iteration=size,num_threads=a.threads)
            offset=0
            for _,x,y,b in targets:
                pred[size].append((y,b,output[offset:offset+len(y)]))
                offset+=len(y)
            assert offset==len(output)
    for size,rows in pred.items():
        results[(method,size)]=(metrics(rows),rows)
prior=metrics([(y,b,b) for _,x,y,b in groups])
order=max(m["ordering"] for m,rows in results.values())
choice=min([k for k,(m,_) in results.items() if m["ordering"]>=order-.004],
           key=lambda k:(k[1],-results[k][0]["vsOld"]))
m,rows=results[choice]
spread=max(1e-6,float(np.percentile([np.ptp(q) for y,b,q in rows],75)))
candidates=[]
for gain in [0,.35,.7,1.4,2.8,5.6]:
    result=metrics([(y,b,b+gain*np.clip(q/spread,-1.,1.)) for y,b,q in rows])
    candidates.append(dict(gain=gain,**result))
best=max(candidates,key=lambda r:r["ordering"])["ordering"]
use=min((c for c in candidates if c["ordering"]>=best-.003),key=lambda v:v["gain"])
model=fit(groups,*choice)
trees=[integer(t["tree_structure"]) for t in model.dump_model()["tree_info"]]
x=np.concatenate([r[1] for r in groups])
expected=model.predict(x,num_threads=a.threads)
def run(node,x):
    while type(node)==list:
        node=node[2 if x[node[0]]<=node[1] else 3]
    return node
actual=np.array([sum(run(t,row) for t in trees)/1e6 for row in x])
assert np.max(np.abs(expected-actual))<=.000045
examples=[[x[i].astype(int).tolist(),float(expected[i])] for i in np.rint(np.linspace(0,len(x)-1,80)).astype(int)]
summary=dict(source=doc["source"],slates=len(groups),distinct=len(x),rules=doc["rules"],features=columns,
             input=hashlib.sha256(raw).hexdigest(),lgb=lgb.__version__,revision=doc["rev"],
             prior=prior,tests=[dict(method=k[0],n=k[1],**r[0]) for k,r in results.items()],
             method=choice[0],n=choice[1],chosen=m,mixtures=candidates,calibrated=use)
top=[columns[k] for k in np.argsort(-model.feature_importance(importance_type="gain"))[:10]]
snapshot=dict(rules=doc["rules"],source=summary["input"][:16],width=len(columns),kind=doc["kind"],
              p=dict(scale=round(1e6*spread),gain=use["gain"],trees=trees))
pack=lambda d:json.dumps(d,separators=(",",":"))
(root/"calibrate.json").write_text(pack(summary),encoding="utf8")
(root/"parity.json").write_text(pack(examples),encoding="utf8")
(root/"line-model.js").write_text("// Generated with tools/eve-lineup.py from grouped complete matches.\nexport const hands="+pack(snapshot)+"\n",encoding="utf8")
print("slates",len(groups),"distinct",len(x),"axes",len(columns))
print("prior",prior)
print(choice,m)
print("fit",use,"importance",top)
