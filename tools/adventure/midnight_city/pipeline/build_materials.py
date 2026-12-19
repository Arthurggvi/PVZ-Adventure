"""独立、可平铺的沥青与湿度通道；不包含建筑镜像或照明。"""
from pathlib import Path
import numpy as np
from PIL import Image

# 小型周期纹理控制地面材料，不是整张关卡底图。
ROOT = Path(__file__).resolve().parents[1]
OUTPUT = ROOT/'godot/assets/adventure/midnight_city/v3/materials'
OUTPUT.mkdir(parents=True,exist_ok=True)
SIZE = 512
RNG = np.random.default_rng(73031)
y,x = np.mgrid[0:SIZE,0:SIZE]/SIZE
wet = np.zeros((SIZE,SIZE))
for harmonic in range(1,18):
    # 整数频率保证首尾周期一致，随机相位固定后可复现。
    kx,ky = RNG.integers(1,9,size=2)
    wet += np.sin(2*np.pi*(x*kx+y*ky)+RNG.random()*2*np.pi)/(1+kx*kx+ky*ky)**.65
wet = (wet-wet.min())/(wet.max()-wet.min())
wet = np.clip((wet-.31)*1.5,0,1)
Image.fromarray(np.uint8(wet*255),'L').save(OUTPUT/'wetness.png')
# 多尺度矿物颗粒只作极弱亮度调制；没有油亮的大片静态高光。
grain = RNG.normal(0,1,(SIZE,SIZE))
aggregate = np.sin(2*np.pi*(x*37+y*53))*.2+np.sin(2*np.pi*(x*71-y*43))*.12
asphalt = np.clip(.64+grain*.048+aggregate*.025,0,1)
rgb = np.stack((asphalt*.95,asphalt*.98,asphalt),axis=2)
Image.fromarray(np.uint8(rgb*255),'RGB').save(OUTPUT/'asphalt.png')
print('MATERIALS',OUTPUT)
