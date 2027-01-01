"""Train descendants of a frozen public-state scorer. Only accepted synthetic
replays from eve-odds-pack may be used here. The game result and future states
are training targets. Neither is passed to the exported network.
"""
import argparse, copy, hashlib, json, math, os, re, sys
from pathlib import Path
for k in ("STAR_PYDEP","STAR_TORCH"):
    if os.getenv(k):
        sys.path.insert(0, os.environ[k])
os.environ.setdefault("CUBLAS_WORKSPACE_CONFIG",":4096:8")
os.environ.setdefault("OMP_NUM_THREADS","1")
import numpy as np
import torch
from torch import nn
from torch.nn import functional as F

# A common input and output schema even if the search policies differ.
# Context dropout and time-target weights are explicit experimental variables.
plans={
    "steady":    dict(drop=.17, td=.00, aux=.08, hard=.00, contrast=.00, soften=.00, gain=44, rate=.0025),
    "reply":     dict(drop=.24, td=.12, aux=.32, hard=.45, contrast=.24, soften=.00, gain=88, rate=.0022),
    "horizon":   dict(drop=.17, td=.25, aux=.20, hard=.25, contrast=.08, soften=.01, gain=128,rate=.0019),
    "recovery":  dict(drop=.28, td=.06, aux=.12, hard=.60, contrast=.16, soften=.04, gain=65, rate=.0030),
}
p=argparse.ArgumentParser()
p.add_argument("name")
p.add_argument("sources",nargs="+")
p.add_argument("--parent",required=True,help="lab directory with a frozen position.json")
p.add_argument("--profile",choices=plans,default='steady')
p.add_argument("--seed",type=int,default=764009)
p.add_argument("--epochs",type=int,default=32)
p.add_argument("--cpu",action="store_true")
p.add_argument("--gain",type=float)
args=p.parse_args()
opt=plans[args.profile].copy()
if args.gain is not None:
    assert math.isfinite(args.gain) and 0<=args.gain<=400
    opt['gain']=args.gain
assert all(re.fullmatch(r"[a-zA-Z0-9_-]{1,48}",t) for t in [args.name,args.parent,*args.sources])
assert 1<=args.epochs<=200 and args.seed>=0 and args.name!=args.parent
root=Path(os.environ["STAR_LAB"])/"mirror"
assert root.is_absolute()
dst=root/args.name
dst.mkdir(exist_ok=True)
parent_bytes=(root/args.parent/"position.json").read_bytes()
parent=json.loads(parent_bytes)
sha=lambda b:hashlib.sha256(b).hexdigest()
read=lambda f:json.loads(f.read_bytes())
def write(name,obj):
    f=dst/name
    data=json.dumps(obj,allow_nan=False,separators=(",",":")).encode()
    tmp=f.with_suffix(".new")
    tmp.write_bytes(data)
    tmp.replace(f)
def sidecar(t):
    tag=read(root/t/"index.json")["tag"]
    assert re.fullmatch(r"[a-zA-Z0-9_-]{1,48}",tag)
    return root/tag/"countermoves.json"
manifest=dict(parent=args.parent,digest=sha(parent_bytes),sources=args.sources,
              packs=[sha((root/t/"index.json").read_bytes()) for t in args.sources],
              forks=[sha(sidecar(t).read_bytes()) if sidecar(t).is_file() else None for t in args.sources],
              engine=sha(Path(__file__).read_bytes().replace(b"\r\n",b"\n")),
              seed=args.seed,profile=args.profile,options=opt,epochs=args.epochs,cpu=args.cpu)
if (dst/"recipe.json").exists():
    assert read(dst/"recipe.json")==manifest,"immutable training recipe"
    if (dst/"trained.json").exists():
        assert sha((dst/"ensemble.json").read_bytes())==read(dst/"trained.json")["ensemble"]
        assert sha((dst/"corrections.json").read_bytes())==read(dst/"trained.json")["corrections"]
        print("verified",args.name)
        sys.exit(0)
else:
    assert not (dst/"ensemble.json").exists(),"would overwrite another study"
    write("recipe.json",manifest)

device="cuda" if torch.cuda.is_available() and not args.cpu else "cpu"
torch.set_num_threads(2)
torch.use_deterministic_algorithms(True)
torch.backends.cuda.matmul.allow_tf32=False
torch.backends.cudnn.allow_tf32=False

cfg=None
seen=set()
trainset=[]
parts=[]
deals=[]
length=[]
# Verify schema, fold boundaries, and the public clock within each game.
for tag in args.sources:
    base=root/tag
    data=read(base/"index.json")
    assert data["test"] is False and data['rules']==parent['meta']['rules']
    for key in ["schema","rules","scale","width","rows","local","shared"]:
        assert cfg is None or cfg[key]==data[key], key
    cfg=data
    for f in data["files"]:
        n=f["seed"]
        assert n not in seen and f["split"]==("train" if n%5 else "calibration")
        seen.add(n)
        if not n%5:continue
        trainset.append(n)
        parts.append((base/(str(n)+".bin"),f))
        for flip,winner,count in f["labels"]:
            assert count>0 and winner in ("p","z") and flip in (0,1)
            length.append(count);deals.append(n)
S,L,R,D=cfg["shared"],cfg["local"],cfg["rows"],cfg["scale"]
size=S+L*R
assert size==cfg["width"]-4 and R==5 and D==512
length=np.asarray(length,dtype=np.int64)
start=np.cumsum(length)-length
deals=np.asarray(deals,dtype=np.int64)
count=int(length.sum())
assert count and all(np.any(deals//5%4==j) for j in range(4)),"add training deals across all four folds"
print(args.name,len(trainset),"deals",len(length),"games",count,"frames",device,flush=True)
# Save RAM for many runs. Compact storage is shared through the file system.
# No multi-gigabyte checkpoint or Python pickle is needed for a descendant.
stage=dst/"working.i16"
rows=np.memmap(stage,mode='w+',dtype='<i2',shape=(count,size+4))
offset=0
corpus=hashlib.sha256()
for filename,f in parts:
    segment=filename.read_bytes()
    corpus.update(segment)
    m=np.frombuffer(segment,dtype="<i2").reshape((-1,size+4))
    assert f['size']==len(m)
    at=0
    for j,(_,winner,n) in enumerate(f['labels']):
        game=m[at:at+n]
        assert np.all(game[:,0]==j) and np.all(game[:,2]==int(winner=='p'))
        assert np.array_equal(game[:,1],np.arange(n)*5)
        at+=n
    assert at==len(m)
    rows[offset:offset+at]=m
    offset+=at
assert offset==count
rows.flush()
# Gather small corpora on device once. Stream larger corpora by sample.
resident=None
if device=='cuda' and count*size*4<torch.cuda.mem_get_info()[0]*.33:
    resident=torch.empty((count,size),dtype=torch.float32,device=device)
    for start_at in range(0,count,16384):
        m=rows[start_at:start_at+16384,4:]
        resident[start_at:start_at+len(m)]=torch.as_tensor(m,device=device).float()/D
def tensor(x):return torch.as_tensor(x,device=device)
def get(ix):
    if resident is not None:return resident[tensor(ix)]
    return tensor(rows[ix,4:]).float()/D
Y=tensor(rows[:,2].astype(np.float32))
last=np.repeat(start+length-1,length)
index=np.arange(count)
def next_ix(dt):return np.minimum(last,index+dt//5)
# An event is a lost flag or a spent cart, including a repair in the
# following slice. Ignore censored windows when the outcome remains unknown.
lanes=rows[:,4+S:].reshape(count,R,L)
flags=lanes[:,:,1]>0
carts=lanes[:,:,2]>0
now=np.stack((flags,carts),axis=2)
lost=now&~now[next_ix(5)]&(last>index)[:,None,None]
targets=[]
masks=[]
for dt in (15,45):
    hit=np.zeros_like(lost)
    for t in range(0,dt,5):
        hit|=lost[next_ix(t)]
    masks.append(now&(hit|((last-index)*5>=dt)[:,None,None]))
    targets.append(hit)
Z=tensor(np.concatenate(targets,axis=2).astype(np.float32))
M=tensor(np.concatenate(masks,axis=2).astype(np.float32))

# Only post-action states from two fully replayed continuations share a
# ranking target. No alternative outcome labels a pre-action state.
counter_x=[]
counter_seed=[]
counter_diff=[]
counter_w=[]
accepted=set(trainset)
for source,expected in zip(args.sources,manifest["forks"]):
    if not expected:continue
    base=root/source
    cfg_f=read(base/"index.json")
    allowed={f["seed"] for f in cfg_f["files"] if f["split"]=="train"}
    probes=read(sidecar(source))
    assert probes["scale"]==D and probes["width"]==size and probes["rules"]==cfg["rules"]
    for q in probes["changes"]:
        n=q["seed"]
        # Excluded trajectories (including a rejected command) stay excluded.
        if n not in allowed:continue
        assert n in accepted and n%5 and q["y"] in (0,1) and q["replacement"] in (0,1)
        scenarios=[q]+q.get("branches",[])
        assert len(set(v.get("future",0) for v in scenarios))==len(scenarios)
        # Every alternative is paired with its own control. Repeated
        # continuations share the total weight of a single decision.
        outcomes=[v["replacement"]-v["y"] for v in scenarios]
        support=abs(sum(outcomes))/max(1,sum(abs(r) for r in outcomes))
        reliability=1.0 if len(scenarios)==1 else .25+.75*support
        for arm in scenarios:
            assert arm["y"] in (0,1) and arm["replacement"] in (0,1)
            for dt,old,new in arm["pairs"]:
                assert dt>0 and len(old)==size==len(new)
                counter_seed.append(n)
                counter_x.append([old,new])
                counter_diff.append(arm["replacement"]-arm["y"])
                counter_w.append(reliability/(1+dt/30)/len(scenarios))
if counter_seed:
    counter_seed=np.array(counter_seed,dtype=np.int64)
    CX=tensor(np.asarray(counter_x,dtype=np.float32)/D)
    CY=tensor(np.asarray(counter_diff,dtype=np.float32))
    CW=tensor(np.asarray(counter_w,dtype=np.float32)*len(counter_seed)/max(1,sum(counter_w)))
    print("paired positions",len(counter_seed),"from",len(set(counter_seed)),"deals",flush=True)
else:
    counter_seed=np.array([],dtype=np.int64)

# The parent can have the archived narrower layout. The first prediction
# from every child must equal its parent before any optimizer update.
assert len(parent["members"])==4
class Net(nn.Module):
    def __init__(self,member):
        super().__init__()
        l,s=member["local"],member["shared"]
        assert member["rows"]==R and member["scale"]==D
        assert (s,l) in ((176,38),(S,L))
        weights=member["layers"]
        n,h=len(weights["row"]),len(weights["base"])
        assert 0<n<=128 and 0<h<=128
        self.row=nn.Linear(L,n)
        self.base=nn.Linear(S+2*n,h)
        self.out=nn.Linear(h,1)
        self.aux=nn.Linear(h+n,4)
        self.dropout=nn.Dropout(opt["drop"])
        with torch.no_grad():
            for name,src,cols in (('row',l,list(range(l))),
                                  ('base',s+2*n,list(range(s))+list(range(S,S+2*n))),
                                  ('out',h,list(range(h)))):
                a=torch.tensor(weights[name],dtype=torch.float32)/1e6
                layer=getattr(self,name)
                assert a.shape==(layer.out_features,src+1) and torch.all(torch.isfinite(a))
                layer.bias.copy_(a[:,0]);layer.weight.zero_();layer.weight[:,cols]=a[:,1:]
    def forward(self,x,extra=False):
        r=torch.relu(self.row(x[:,S:].reshape(-1,R,L)))
        pooled=torch.cat((x[:,:S],r.mean(1),r.amax(1)),1)
        h=torch.relu(self.base(self.dropout(pooled)))
        raw=self.out(self.dropout(h)).view(-1)
        if not extra:return raw
        return raw,self.aux(torch.cat((r,h.unsqueeze(1).expand(-1,R,-1)),dim=2))
def pack(model):
    def matrix(layer):
        a=torch.cat((layer.bias[:,None],layer.weight),1).detach().cpu().numpy()
        return np.rint(a.astype(np.float64)*1e6).astype(np.int64).tolist()
    return dict(rows=R,shared=S,local=L,scale=D,layers={k:matrix(getattr(model,k)) for k in ("row","base","out")})

def run(model,ix):
    model.eval()
    with torch.no_grad():
        return torch.cat([model(get(ix[t:t+8192])) for t in range(0,len(ix),8192)])

def record_error(ix,v):
    p=1/(1+np.exp(-np.clip(v,-5,5)))
    err=np.abs(rows[ix,2]-p)
    return dict(n=len(ix),brier=float((err**2).mean()),wrong80=int(np.sum(err>=.8)),
                wrong90=int(np.sum(err>=.9)),direction=float(np.mean(err<.5)+.5*np.mean(err==.5)))

# The priority distribution is frozen for each descendant and computed on
# *training* frames. Each game's exact inverse sampling probability cancels
# the bias of replaying high-error frames more often.
def priority(train,prior):
    weight=np.ones(count,dtype=np.float32)
    cdf=np.empty(count,dtype=np.float64)
    if opt['hard']>0:
        prob=prior.sigmoid().cpu().numpy()
        error=np.abs(prob-rows[:,2])
        gap=np.abs(prob-prob[next_ix(15)])
        for i in train:
            n=length[i]
            sl=slice(start[i],start[i]+n)
            mass=.025+error[sl]**2+.6*gap[sl]**2
            prob_i=1-opt['hard']+opt['hard']*mass/mass.mean()
            weight[sl]=1/prob_i
            cdf[sl]=np.cumsum(prob_i,dtype=np.float64)
            cdf[sl]=cdf[sl]/cdf[sl][-1]+float(i)
        # The search vector only holds training data, in interval [i,i+1].
        ref=np.concatenate([np.arange(start[i],start[i]+length[i]) for i in train])
        tab=cdf[ref]
    def draw(rnd,k):
        q=(np.arange(k)[None,:]+rnd.random((len(train),k)))/k
        if opt['hard']>0:
            return ref[np.searchsorted(tab,(train[:,None]+q).ravel(),side="left")]
        return (start[train,None]+(length[train,None]*q).astype(np.int64)).ravel()
    return draw,tensor(weight)

def fold_model(fold):
    seed=args.seed+fold
    torch.manual_seed(seed)
    rnd=np.random.default_rng(seed)
    valid=(deals//5)%4==fold
    forks=np.flatnonzero(counter_seed//5%4!=fold)
    train=np.flatnonzero(~valid)
    dv=np.flatnonzero(np.repeat(valid,length))
    assert len(train) and len(dv)
    model=Net(parent["members"][fold]).to(device)
    prior=run(model,index)
    vy=Y[tensor(dv)]
    importance=tensor(np.repeat(1/length[valid],length[valid]).astype(np.float32)/valid.sum())
    def loss(v):
        return float((importance*F.binary_cross_entropy_with_logits(v,vy,reduction='none')).sum().item())
    old=prior[tensor(dv)]
    baseline=loss(old)
    draw,ipw=priority(train,prior)
    # Bootstrap from smoothed, frozen future estimates within this game
    # only. At the end of a game the actual result is the sole target.
    TD=Y.clone()
    if opt['td']:
        for dt,mix in ((15,.55),(45,.45)):
            nxt=next_ix(dt)
            term=tensor((last-index)*5<dt)
            teacher=prior[tensor(nxt)].clamp(-5,5).sigmoid()
            TD+=opt['td']*mix*torch.where(term,0.,teacher-Y)
    TD=TD*(1-opt["soften"])+.5*opt["soften"]
    optimizer=torch.optim.AdamW(model.parameters(),lr=opt['rate'],weight_decay=.025,
                                foreach=False,fused=False)
    bestloss=baseline
    best=copy.deepcopy(model.state_dict())
    at=0
    # Repeated minibatches on small corpora keep the exercise useful on CPU.
    k=min(48,max(20,5000//len(train)))
    for epoch in range(1,args.epochs+1):
        model.train()
        batch=draw(rnd,k)
        rnd.shuffle(batch)
        for t in range(0,len(batch),768):
            ix=batch[t:t+768]
            x=tensor(ix)
            optimizer.zero_grad(set_to_none=True)
            v,aux=model(get(ix),True)
            b=F.binary_cross_entropy_with_logits(v,TD[x],reduction='none')
            event=F.binary_cross_entropy_with_logits(aux,Z[x],reduction='none')*M[x]
            event=event.sum((1,2))/M[x].sum((1,2)).clamp_min(1)
            obj=((b+opt["aux"]*event)*ipw[x]).mean()
            if len(forks) and opt["contrast"] and t==0:
                # One bounded auxiliary update per epoch. Apply equal transforms
                # to both branches, no independent dropout noise in a gap.
                model.eval()
                which=tensor(rnd.choice(forks,size=min(256,len(forks)),replace=False))
                scores=model(CX[which].reshape(-1,size)).view(-1,2)
                diff=scores[:,1]-scores[:,0]
                result=CY[which]
                contrast=torch.where(result==0,.05*diff.square(),
                                     F.softplus(-result*diff))
                obj+=opt["contrast"]*(CW[which]*contrast).mean()
                model.train()
            obj.backward()
            torch.nn.utils.clip_grad_norm_(model.parameters(),3.)
            optimizer.step()
        score=loss(run(model,dv))
        if score<bestloss-.00005:
            bestloss=score;best=copy.deepcopy(model.state_dict());at=epoch
        if epoch-at>=7:break
    model.load_state_dict(best)
    new=run(model,dv)
    # Never expose these labels to a policy. These are paired out-of-fold
    # diagnostics, not final independent calibration or competition results.
    a,b=old.cpu().numpy(),new.cpu().numpy()
    print('fold',fold,'epoch',at,'loss',round(baseline,5),'->',round(bestloss,5),flush=True)
    return pack(model),[at,bestloss],dv,a,b

members=[]
quality=[]
previous=np.empty(count,dtype=np.float32)
prediction=np.empty(count,dtype=np.float32)
for fold in range(4):
    member,metric,dv,prior,after=fold_model(fold)
    previous[dv],prediction[dv]=prior,after
    members.append(member);quality.append(metric)
def compare(ix):
    return dict(parent=record_error(ix,previous[ix]),child=record_error(ix,prediction[ix]))
def cases():
    # One high-error decision window per game, retaining failures that got
    # worse too. Consumers can replay from tag, seed, game ordinal and age.
    pb=1/(1+np.exp(-np.clip(previous,-5,5)))
    pc=1/(1+np.exp(-np.clip(prediction,-5,5)))
    y=rows[:,2]
    bad=np.abs(y-pb);residual=np.abs(y-pc)
    def outcome(err):
        out=[]
        for i,a in enumerate(start):
            j=int(a+np.argmax(err[a:a+length[i]]))
            if err[j]<.8:continue
            out.append(dict(seed=int(deals[i]),game=int(rows[j,0]),age=int(rows[j,1]),
                            won=int(y[j]),old=float(pb[j]),new=float(pc[j])))
        return out
    return dict(parent=outcome(bad),remaining=outcome(residual),
                fixed=int(np.sum((bad>=.8)&(residual<.5))),
                introduced=int(np.sum((bad<.5)&(residual>=.8))))
stages=[]
for lo,hi in [(0,180),(180,420),(420,540),(540,1<<16)]:
    at=index[(rows[:,1]>=lo)&(rows[:,1]<hi)]
    if len(at):stages.append(dict(start=lo,**compare(at)))
summary=dict(profile=args.profile,**compare(index),phase=stages,windows=cases(),interventions=len(set(counter_seed)),pairedStates=len(counter_seed))
print("fold held-out",summary["parent"],"->",summary["child"],flush=True)
meta=dict(rules=cfg["rules"],schema=cfg["schema"],sources=args.sources,games=len(length),
          deals=len(trainset),positions=count,quality=quality,profile=args.profile,
          parent=manifest["digest"],corpus=corpus.hexdigest(),seed=args.seed,
          seen=sorted(seen.union(parent["meta"].get("seen",[]))))
write("corrections.json",summary)
write("ensemble.json",dict(meta=meta,members=members,policy={"gain":opt["gain"]}))
# Release the last sliced view from the device copy before unlink on Windows.
del lanes,m
rows._mmap.close()
del rows
stage.unlink(missing_ok=True)
write("trained.json",dict(ensemble=sha((dst/"ensemble.json").read_bytes()),
                         corrections=sha((dst/"corrections.json").read_bytes())))
