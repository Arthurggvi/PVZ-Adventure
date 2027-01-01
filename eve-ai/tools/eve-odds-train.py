"""Fit a per-lane value ensemble on frozen, replay-checked positions.
The browser evaluates only quantized tables. No external services required.
"""
import json, math, os, sys, copy, re
from pathlib import Path
for key in ("STAR_PYDEP","STAR_TORCH"):
    if os.getenv(key):
        sys.path.insert(0,os.environ[key])
os.environ.setdefault("CUBLAS_WORKSPACE_CONFIG",":4096:8")
os.environ.setdefault("OMP_NUM_THREADS","1")
import numpy as np
import torch
from torch import nn
from torch.nn import functional as F

root=Path(os.environ["STAR_LAB"])/"mirror"
name,*sources=sys.argv[1:]
assert sources and all(re.fullmatch(r"[\w-]+",s) for s in [name,*sources])
dst=root/name
dst.mkdir(exist_ok=True)
device="cuda" if torch.cuda.is_available() else "cpu"
torch.set_num_threads(2)
torch.use_deterministic_algorithms(True)
torch.backends.cuda.matmul.allow_tf32=False
torch.backends.cudnn.allow_tf32=False
cfg=None
cases=[]
deals=[]
seen=set()
for tag in sources:
    base=root/tag
    manifest=json.loads((base/"index.json").read_text())
    assert not manifest["test"],"No sealed test matches in fitting"
    for key in ["schema","rules","scale","width","rows","local","shared"]:
        if cfg is not None: assert cfg[key]==manifest[key],key
    cfg=manifest
    for file in manifest["files"]:
        if file["split"]!="train":continue
        n=file["seed"]
        assert n%5 and n not in seen
        seen.add(n)
        a=np.fromfile(base/(str(n)+".bin"),dtype="<i2").reshape((-1,cfg["width"]))
        assert len(a)==file["size"]
        offset=0
        for j,(flip,winner,count) in enumerate(file["labels"]):
            game=a[offset:offset+count]
            assert np.all(game[:,0]==j) and np.all(game[:,2]==int(winner=="p"))
            assert np.array_equal(game[:,1],np.arange(count)*5)
            cases.append(game);deals.append(n);offset+=count
        assert offset==len(a)
S,L,R,D=cfg["shared"],cfg["local"],cfg["rows"],cfg["scale"]
size=S+L*R
assert size==cfg["width"]-4
length=np.array([len(v) for v in cases],dtype=np.int64)
start=np.cumsum(length)-length
allpos=np.concatenate(cases)
print(len(seen),"deals",len(length),"games",len(allpos),"frames",device,flush=True)
X=torch.tensor(allpos[:,4:].astype(np.float32)/D,device=device)
Y=torch.tensor(allpos[:,2],dtype=torch.float32,device=device)
# Leave out complete seeds for stopping, including related alternate deals.
class Net(nn.Module):
    def __init__(self):
        super().__init__()
        self.row=nn.Linear(L,14)
        self.base=nn.Linear(S+28,36)
        self.out=nn.Linear(36,1)
        self.dropout=nn.Dropout(.17)
    def forward(self,x):
        lanes=torch.relu(self.row(x[:,S:].reshape((-1,R,L))))
        pooled=torch.cat((x[:,:S],lanes.mean(1),lanes.amax(1)),1)
        h=torch.relu(self.base(self.dropout(pooled)))
        return self.out(self.dropout(h)).view(-1)
def pack(model):
    def matrix(layer):
        a=torch.cat((layer.bias[:,None],layer.weight),1).detach().cpu().numpy()
        return np.rint(a.astype(np.float64)*1e6).astype(np.int64).tolist()
    return dict(rows=R,shared=S,local=L,scale=D,layers={k:matrix(getattr(model,k)) for k in ("row","base","out")})
members=[]
quality=[]
d=np.array(deals)
for fold in range(4):
    torch.manual_seed(71040+fold)
    rnd=np.random.default_rng(890411+fold)
    valid=(d//5)%4==fold
    train=np.nonzero(~valid)[0]
    assert train.size and valid.any()
    dv=np.concatenate([np.arange(start[i],start[i]+length[i]) for i in np.nonzero(valid)[0]])
    ix=torch.tensor(dv,dtype=torch.long,device=device)
    vx,vy=X[ix],Y[ix]
    model=Net().to(device)
    opt=torch.optim.AdamW(model.parameters(),lr=.003,weight_decay=.025,foreach=False,fused=False)
    bestloss=math.inf
    for epoch in range(32):
        model.train()
        # Stratify time inside every game. Every outcome has equal total weight.
        q=(np.arange(24)[None,:]+rnd.random((len(train),24)))/24
        which=start[train,None]+(length[train,None]*q).astype(np.int64)
        batch=which.ravel()
        rnd.shuffle(batch)
        for x in torch.as_tensor(batch,device=device).split(768):
            opt.zero_grad(set_to_none=True)
            loss=F.binary_cross_entropy_with_logits(model(X[x]),Y[x])
            loss.backward()
            torch.nn.utils.clip_grad_norm_(model.parameters(),3.)
            opt.step()
        model.eval()
        with torch.no_grad():
            v=torch.cat([model(u) for u in vx.split(8192)])
            score=F.binary_cross_entropy_with_logits(v,vy).item()
            if score<bestloss-.0001:
                bestloss=score;best=copy.deepcopy(model.state_dict());at=epoch
            if epoch-at>=6:break
    print("fold",fold,at+1,round(bestloss,5),flush=True)
    model.load_state_dict(best)
    members.append(pack(model));quality.append([at+1,bestloss])
meta=dict(rules=cfg["rules"],schema=cfg["schema"],sources=sources,games=len(length),deals=len(seen),positions=len(allpos),quality=quality)
(dst/"ensemble.json").write_text(json.dumps(dict(meta=meta,members=members),separators=(",",":")))
