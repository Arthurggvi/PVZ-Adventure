"""整理分通道烘焙资产；固定镜头裁掉永不入画的高层，保留原投影与完整可编辑模型。"""
import copy
import hashlib
import json
from pathlib import Path
import numpy as np
from PIL import Image

# 所有目录只归本次素材生产；完整烘焙仍保留在bakes，运行图生成到Godot独立目录。
ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / 'bakes'
DESTINATION = ROOT / 'godot/assets/adventure/midnight_city/v3'
DESTINATION.mkdir(parents=True,exist_ok=True)
STREET_IDS = {'hotel','glass','commercial','hotel_annex','glass_step','commercial_arcade'}
VEHICLE_IDS = {'player_platform','tractor','boss_car','sedan','taxi','news_helicopter'}
WARM = np.array([1.0,.80,.59],dtype=np.float32)
COOL = np.array([.59,.76,.94],dtype=np.float32)
manifest = {'version':'0.3.0','camera_elevation':30.0,'assets':{}}
source_pixels = 0
runtime_pixels = 0
for metadata_path in sorted(SOURCE.glob('*/metadata.json')):
    # 每资产元数据是权威，不从并行批处理的总表猜测是否完成。
    full = json.loads(metadata_path.read_text(encoding='utf-8'))
    name = full['asset_id']
    entry = copy.deepcopy(full)
    asset_dir = DESTINATION/name
    asset_dir.mkdir(exist_ok=True)
    width,height = full['image_size']
    # 主街高楼始终上沿裁出画面，留96世界px额外余量；不缩放或拉伸原始图像。
    crop_top = max(0,int(full['anchor_px'][1]-(390.0+96.0)*full['ppm']/18.0)) if name in STREET_IDS else 0
    crop = (0,crop_top,width,height)
    entry['source_image_size'] = [width,height]
    entry['runtime_crop_top_px'] = crop_top
    entry['image_size'] = [width,height-crop_top]
    entry['anchor_px'][1] -= crop_top
    entry['projection_bounds_m'][3] -= crop_top/full['ppm']
    for screen in entry.get('screens',[]):
        for point in screen['corners_px']:
            point[1] -= crop_top
    for lamp in entry.get('lights',[]):
        lamp['position_px'][1] -= crop_top
    for point in entry.get('attachment_pixels',{}).values():
        point[1] -= crop_top
    entry['files'] = {}
    source_pixels += width*height
    runtime_pixels += width*(height-crop_top)
    channels = {}
    for channel in ('base','normal','mask','emission'):
        # 同一整数裁切同时作用于所有通道与挂点，像素对应关系不变。
        picture = Image.open(SOURCE/name/(channel+'.png')).convert('RGBA').crop(crop)
        picture.save(asset_dir/(channel+'.png'))
        channels[channel] = np.asarray(picture,dtype=np.float32)/255.0
    lighting = np.zeros_like(channels['base'])
    lighting[...,3] = channels['base'][...,3]
    has_lighting = False
    for index,label in enumerate(('warm','cool')):
        path = SOURCE/name/('lighting_'+label+'.png')
        if path.exists():
            has_lighting = True
            raw = np.asarray(Image.open(path).convert('RGBA').crop(crop),dtype=np.float32)/255.0
            # 此处RAW漫反射响应是线性数值，不能当sRGB颜色再次解码。
            lighting[...,index] = raw[...,:3] @ np.array([.2126,.7152,.0722],dtype=np.float32)
    if has_lighting:
        Image.fromarray(np.uint8(np.clip(lighting,0,1)*255),'RGBA').save(asset_dir/'lighting.png')
    # FX OFF仅合成固定夜色、窗灯和建筑自身灯具，不含追光、路反射、雨或新闻内容。
    base,mask = channels['base'],channels['mask']
    color = base[...,:3]*np.array([.47,.56,.68],dtype=np.float32)*.66
    if name in VEHICLE_IDS:
        color += channels['emission'][...,:3]*1.05
    else:
        color += (mask[...,1:2]*WARM+mask[...,2:3]*COOL)*1.05
    color += (lighting[...,0:1]*WARM+lighting[...,1:2]*COOL)*1.4
    fallback = np.concatenate((np.clip(color,0,1),base[...,3:4]),axis=2)
    Image.fromarray(np.uint8(fallback*255),'RGBA').save(asset_dir/'fallback.png')
    for path in sorted(asset_dir.glob('*.png')):
        entry['files'][path.stem] = {'path':name+'/'+path.name,'bytes':path.stat().st_size,
            'sha256':hashlib.sha256(path.read_bytes()).hexdigest()}
    (asset_dir/'metadata.json').write_text(json.dumps(entry,ensure_ascii=False,indent=2),encoding='utf-8')
    manifest['assets'][name] = entry
# Godot导出可识别的数据脚本，避免非资源JSON在Android导出时丢失。
(DESTINATION/'asset_manifest.gd').write_text('## 不日城v0.3模型烘焙数据；整数裁切不会改变真实投影。\nextends RefCounted\n\n## 统一相机下的尺寸、灯位、内屏和材质通道。\nconst DATA: Dictionary = '+json.dumps(manifest,ensure_ascii=False,indent=2)+'\n',encoding='utf-8')
print('PREPARED_RUNTIME_ASSETS',len(manifest['assets']),'SOURCE_PIXELS',source_pixels,'RUNTIME_PIXELS',runtime_pixels)
