"""A shared lane encoder plus two pooling operators, trained on grouped games.
No browser GPU or ML library is required to evaluate the exported weights.
"""
import argparse
import hashlib
import json
import os
from pathlib import Path
import sys

for key in ("STAR_PYDEP","STAR_TORCH"):
    if os.getenv(key):
        sys.path.insert(0,os.environ[key])
os.environ.setdefault("CUBLAS_WORKSPACE_CONFIG",":4096:8")
os.environ.setdefault("OMP_NUM_THREADS","1")
import numpy as np
import torch
from torch import nn
from torch.nn import functional as F

p=argparse.ArgumentParser()
p.add_argument("source")
p.add_argument("name")
p.add_argument("--width",type=int,default=16)
p.add_argument("--hidden",type=int,default=24)
p.add_argument("--drop",type=float,default=.12)
p.add_argument("--aux",type=float,default=.28)
p.add_argument("--epochs",type=int,default=32)
p.add_argument("--batch",type=int,default=2048)
p.add_argument("--seed",type=int,default=2463)
p.add_argument("--cpu",action="store_true")
p.add_argument("--residual",action="store_true",help="predict a correction to the frozen public board logit")
p.add_argument("--reserve",action="store_true",help="evaluate a frozen model on untouched seed groups")
p.add_argument("--final",type=int,help="refit for a specified number of epochs without peeking at test")
args=p.parse_args()
assert args.source.isidentifier() and args.name.isidentifier()
assert 1<=args.width<=128 and 1<=args.hidden<=256 and args.batch>=64
assert not (args.reserve and args.final)
device="cpu" if args.cpu or not torch.cuda.is_available() else "cuda"
torch.set_num_threads(2)
torch.manual_seed(args.seed)
torch.use_deterministic_algorithms(True)
torch.backends.cuda.matmul.allow_tf32=False
if device=="cuda":
    print(torch.__version__,torch.cuda.get_device_name(),flush=True)

root=Path(os.environ["STAR_LAB"])/"mirror"
src=root/args.source
dst=root/args.name
meta=json.loads((src/"bank.json").read_bytes())
stamp=json.loads((src/"summary.json").read_bytes())
assert stamp["hash"]==meta["hash"] and meta["tag"]==args.source
G=meta["globalCount"]
R=meta["rows"]
L=len(meta["rowNames"])
D=meta["stride"]
H=meta["header"]
S=meta["scale"]
assert D==H+G+R*L and H==6+2*R
digest=hashlib.sha256()
arrays=[]; seeds=[]; weights=[]; parents=[]
archive=src/(stamp["input"]+".rows")
use_cache=archive.is_file()
tmp=archive.with_name(archive.name+"."+str(os.getpid())+".new")
# A single read stream avoids a second pass over thousands of small files.
# Every use rechecks the grouped dataset's complete digest before training.
with (archive.open("rb") if use_cache else tmp.open("wb")) as stream:
    for c,group in enumerate(meta["sources"]):
        for n in group["keys"]:
            if use_cache:
                length=int.from_bytes(stream.read(4),"little")
                assert length<D*2*100000
                raw=stream.read(length)
                assert len(raw)==length
            else:
                raw=(src/"cases"/(str(n)+".i16")).read_bytes()
                stream.write(len(raw).to_bytes(4,"little"))
                stream.write(raw)
            digest.update((str(n)+"\0").encode())
            digest.update(raw)
            if not len(raw):
                assert n in stamp["invalid"]
                continue
            if args.reserve!=(n%5==0):
                continue
            x=np.frombuffer(raw,dtype="<i2").reshape(-1,D)
            counts=np.bincount(x[:,1])
            assert len(counts)==2 and np.min(counts)>0
            # Group-balanced even with long games and the same draw on both sides.
            arrays.append(x)
            weights.append(1./counts[x[:,1]])
            seeds.append(np.full(len(x),n,dtype=np.int32))
            parents.append(np.full(len(x),c,dtype=np.int16))
    if use_cache:
        assert not stream.read(1)
assert digest.hexdigest()==stamp["input"]
if not use_cache:
    if not archive.exists():
        tmp.replace(archive)
    else:
        tmp.unlink()
data=np.concatenate(arrays)
weights=np.concatenate(weights)
seeds=np.concatenate(seeds)
parents=np.concatenate(parents)
weights/=weights.mean()
del arrays
assert np.isfinite(weights).all() and len(data)>0
if args.reserve:
    assert len(data)==stamp["locked"]
    dev=np.arange(len(data))
else:
    assert len(data)==stamp["positions"]-stamp["locked"]
    train=np.where((seeds%5!=1) | bool(args.final))[0]
    dev=np.where(seeds%5==1)[0] if not args.final else np.array([],np.int32)
    assert not set(seeds[train]).intersection(seeds[dev])
    assert len(train) and (len(dev) or args.final)
print(args.source,"positions",len(data),"deals",len(np.unique(seeds)),"evaluated",len(dev),flush=True)

def tensor(a,dtype=torch.float32):
    return torch.as_tensor(a,dtype=dtype,device=device)
X=tensor(data[:,H:])/S
Y=tensor(data[:,0])
base_logit=tensor(data[:,4])/S
W=tensor(weights)
A=tensor(data[:,6:H].reshape(-1,2,R).transpose(0,2,1))
assert torch.isfinite(X).all()
class LaneValue(nn.Module):
    def __init__(self,w,h,drop):
        super().__init__()
        self.row=nn.Linear(L,w)
        self.base=nn.Linear(G+2*w,h)
        self.out=nn.Linear(h,1)
        self.risk=nn.Linear(w+h,2)
        self.drop=nn.Dropout(drop)
    def forward(self,x):
        r=F.relu(self.row(x[:,G:].reshape(-1,R,L)))
        u=torch.cat((x[:,:G],r.mean(dim=1),r.amax(dim=1)),dim=1)
        code=F.relu(self.base(self.drop(u)))
        y=self.out(self.drop(code)).flatten()
        nextLane=self.risk(torch.cat((r,code[:,None].expand(-1,R,-1)),2))
        return y,nextLane

def metric(y,z,w):
    avg=lambda x: float(np.average(x,weights=w))
    prob=1/(1+np.exp(-np.clip(z,-40.,40.)))
    return dict(logloss=avg(np.logaddexp(0,z)-y*z),brier=avg((prob-y)**2),
                accuracy=avg((prob>=.5)==y),estimated=avg(prob),observed=avg(y))
def hazard_report(actual,z,w):
    # Tied scores are a single threshold for AP. For a top lane tie the
    # policy is uniform over those lanes, never biased to row 1.
    mask=actual>=0
    weight=np.broadcast_to(w[:,None],mask.shape)[mask]
    y=actual[mask]
    score=z[mask]
    if not len(y):
        return None
    stats=metric(y,score,weight)
    ranked=np.argsort(-score,kind="stable")
    last=np.r_[score[ranked][1:]!=score[ranked][:-1],True]
    mass=np.cumsum(weight[ranked],dtype=np.float64)[last]
    hit=np.cumsum(weight[ranked]*y[ranked],dtype=np.float64)[last]
    stats["averagePrecision"]=float(np.sum(np.diff(hit,prepend=0)*hit/mass)/hit[-1]) if hit[-1] else None
    loss=np.any(actual>0,axis=1)
    stats["events"]=int(loss.sum())
    if loss.any():
        y=actual[loss]
        live=y>=0
        best=np.where(live,z[loss],-np.inf).max(axis=1,keepdims=True)
        lead=live & (z[loss]==best)
        rate=lambda selector: float(np.average(((y>0)&selector).sum(axis=1)/selector.sum(axis=1),weights=w[loss]))
        stats["leadHit"]=rate(lead)
        stats["randomHit"]=rate(live)
    return stats

def report(rows,pred,lanes=None):
    target=data[rows,0].astype(float)
    w=weights[rows]
    stats=metric(target,pred,w)
    stats["positions"]=len(rows)
    stats["groups"]=len(np.unique(seeds[rows]))
    if lanes is not None:
        for i,key in enumerate(("targetBreak","cartLost")):
            actual=data[rows,6+i*R:6+(i+1)*R].astype(float)
            stats[key]=hazard_report(actual,lanes[:,:,i],w)
    return stats

@torch.inference_mode()
def evaluate(net,ix):
    net.eval()
    pd=[];ln=[]
    for i in range(0,len(ix),16384):
        p,v=net(X.index_select(0,tensor(ix[i:i+16384],torch.long)))
        pd.append(p.cpu().numpy());ln.append(v.cpu().numpy())
    return np.concatenate(pd),np.concatenate(ln)

def pack(network):
    result={}
    for key in ("row","base","out","risk"):
        m=getattr(network,key)
        arr=torch.cat((m.bias[:,None],m.weight),dim=1)
        result[key]=torch.round(arr.detach().cpu().double()*1e6).long().tolist()
    return result
def reload_network(tables):
    net=LaneValue(len(tables["row"]),len(tables["base"]),0.).to(device)
    with torch.no_grad():
        for name,v in tables.items():
            param=tensor(v)/1e6
            layer=getattr(net,name)
            layer.weight.copy_(param[:,1:]);layer.bias.copy_(param[:,0])
    return net.eval()
def write(name,obj):
    file=dst/name
    part=dst/(name+".new")
    part.write_text(json.dumps(obj,separators=(",",":"),allow_nan=False),encoding="utf8")
    part.replace(file)

def overview(net,dev):
    p,a=evaluate(net,dev)
    old=data[dev,4]/S
    if args.residual:
        p=p+old
    group=report(dev,p,a)
    group["prior"]=report(dev,old)
    group["bySource"]={}
    for i,c in enumerate(meta["sources"]):
        mask=parents[dev]==i
        if not np.any(mask):
            continue
        group["bySource"][c["name"]]=[report(dev[mask],q[mask]) for q in (old,p)]
    group["byAge"]={}
    for left,right in ((0,30),(30,60),(60,120),(120,240),(240,360),(360,1e6)):
        mask=(data[dev,2]>=left*meta["hz"])&(data[dev,2]<right*meta["hz"])
        if not mask.any():
            continue
        group["byAge"][left]=[report(dev[mask],q[mask]) for q in (old,p)]
    return group


if args.reserve:
    snapshot=json.loads((dst/"model.json").read_bytes())
    assert snapshot["input"]==stamp["input"] and snapshot["rules"]==meta["rules"]
    assert snapshot["refit"]
    args.residual=snapshot["residual"]
    holdout=overview(reload_network(snapshot["layers"]),dev)
    holdout["source"]=hashlib.sha256((dst/"model.json").read_bytes()).hexdigest()
    write("reserved.json",holdout)
    print("locked",holdout["logloss"],holdout["brier"],holdout["accuracy"],flush=True)
    sys.exit(0)

dst.mkdir(parents=True,exist_ok=True)
config=dict(cli=vars(args),input=stamp["input"],version=torch.__version__,device=device,
            script=hashlib.sha256(Path(__file__).read_bytes()).hexdigest())
if (dst/"config.json").exists():
    assert json.loads((dst/"config.json").read_bytes())==config
write("config.json",config)
net=LaneValue(args.width,args.hidden,args.drop).to(device)
opt=torch.optim.AdamW(net.parameters(),lr=.003,weight_decay=.025,foreach=False,fused=False)
indices=tensor(train,torch.long)
rng=np.random.default_rng(args.seed)
history=[]
frozen=None
best=float("inf")
epochs=args.final or args.epochs
assert 0<epochs<=256
for epoch in range(1,epochs+1):
    net.train()
    order=rng.permutation(len(train))
    for keys in torch.split(indices[tensor(order,torch.long)],args.batch):
        p,a=net(X[keys])
        if args.residual:
            p=p+base_logit[keys]
        val=F.binary_cross_entropy_with_logits(p,Y[keys]*.99+.005,reduction="none")
        goal=A[keys]
        mask=(goal>=0).float()
        local=F.binary_cross_entropy_with_logits(a,goal.clamp(min=0),reduction="none")*mask
        risk=local.sum((1,2))/mask.sum((1,2)).clamp(min=1.)
        loss=((val+args.aux*risk)*W[keys]).mean()
        opt.zero_grad(set_to_none=True)
        loss.backward()
        nn.utils.clip_grad_norm_(net.parameters(),3.,foreach=False)
        opt.step()
    if args.final:
        if epoch==epochs:
            frozen=pack(net)
            selected=epoch
    else:
        pred,lane=evaluate(net,dev)
        if args.residual:
            pred=pred+data[dev,4]/S
        score=report(dev,pred)
        history.append(score)
        if score["logloss"]<best-1e-5:
            best=score["logloss"]
            frozen=pack(net)
            selected=epoch
        if epoch%4==0 or epoch==1:
            print(epoch,*(round(score[k],5) for k in ("logloss","brier","accuracy")),selected,flush=True)
assert frozen
model=reload_network(frozen)
snapshot=dict(rules=meta["rules"],ai=meta["ai"],source=args.source,input=stamp["input"],
              refit=bool(args.final),residual=args.residual,rows=R,local=L,shared=G,scale=S,epoch=selected,layers=frozen)
write("model.json",snapshot)
probe=np.rint(np.linspace(0,len(data)-1,96)).astype(int)
ys,aux=evaluate(model,probe)
write("examples.json",[[data[j,H:].tolist(),float(v),a.tolist()] for j,v,a in zip(probe,ys,aux)])
details=dict(signature=config,epoch=selected,train=len(train),evaluated=len(dev),history=history)
if not args.final:
    details["validation"]=overview(model,dev)
    print("old",details["validation"]["prior"],flush=True)
write("fit.json",details)
print("Selected",selected,"integers",sum(np.asarray(v).size for v in frozen.values()),flush=True)
