"""Periodic scalar density atlas, not painted effects or generated art."""
from pathlib import Path
import numpy as np
from PIL import Image
D=Path(__file__).resolve().parent
N=64
rng=np.random.default_rng(610822)
def smooth_field(k):
    a=rng.random((k,k,k),dtype=np.float32)
    u=np.arange(N,dtype=np.float32)*k/N
    i=np.floor(u).astype(int);f=u-i;f=f*f*(3-2*f)
    j=(i+1)%k
    b=a[i,:,:]*(1-f[:,None,None])+a[j,:,:]*f[:,None,None]
    c=b[:,i,:]*(1-f[None,:,None])+b[:,j,:]*f[None,:,None]
    return c[:,:,i]*(1-f[None,None,:])+c[:,:,j]*f[None,None,:]
low=smooth_field(5)*.72+smooth_field(11)*.28
mid=smooth_field(13)*.67+smooth_field(27)*.33
fine=smooth_field(29)
atlas=np.zeros((8*68,8*68,3),np.uint8)
for z in range(N):
    sl=np.stack((low[z],mid[z],fine[z]),axis=-1)
    sl=np.pad(sl,((2,2),(2,2),(0,0)),mode='wrap')
    y=(z//8)*68;x=(z%8)*68
    atlas[y:y+68,x:x+68]=np.round(np.clip(sl,0,1)*255).astype(np.uint8)
Image.fromarray(atlas).save(D/'density_atlas.png',optimize=True)
print('D2_VOLUME_DENSITY_ATLAS',atlas.shape)
