"""从中文版原 PAM 生成四段连击、穿透刺弹及原版受击效果。需要 numpy。"""
from pathlib import Path
import json, copy, numpy as np
from PIL import Image
R=Path(__file__).resolve().parent / "source"
GAME=R.parents[3]
regions={r['id']:r for r in json.loads((R/'regions.json').read_text(encoding='utf8'))['resources'] if 'aw' in r}
I=np.eye(3)
def mat(m):
 a,c,b,d,x,y=m
 return np.array([[a,c,x],[b,d,y],[0,0,1.]])
def snapshots(frames):
 active={};out=[]
 for t,(removed,added,moved,label,stop,commands) in enumerate(frames):
  for i in removed:active.pop(i,None)
  for i,r,sub,add,start,name,speed in added:
   active[i]=dict(r=r,sub=sub,add=add,m=I,color=np.ones(4),start=start,at=t,speed=speed)
  for i,m,color,src,child in moved:
   assert src is None and child is None,(src,child)
   active[i]['m']=mat(m)
   if color is not None:active[i]['color']=np.array(color)
  out.append(copy.deepcopy(active))
 return out
def decode(name):
 info,images,subs,main=json.loads((R/(name+'.json')).read_text())
 sub=[snapshots(s[3]) for s in subs]
 def flatten(state,t,parent=I,tint=np.ones(4),additive=False):
  for i,ref in sorted(state.items()):
   m=parent@ref['m'];color=tint*ref['color'];r=ref['r'];blend=additive or ref['add']
   if ref['sub']:
    if subs[r][0].lower().lstrip('_').startswith('custom'):continue
    idx=min(len(sub[r])-1,max(0,int(ref['start']+(t-ref['at'])*ref['speed'])))
    yield from flatten(sub[r][idx],idx,m,color,blend)
   else:
    image,w,h,anchor=images[r]
    reg=regions[image]
    pose=m@mat(anchor)@np.diag([w/reg['aw'],h/reg['ah'],1])
    if color[3] > 0 and abs(np.linalg.det(pose)) > 1e-7:
     yield image,pose,color,blend
 frames=[list(flatten(s,t)) for t,s in enumerate(snapshots(main[3]))]
 labels=[(i,f[3]) for i,f in enumerate(main[3]) if f[3]]
 actions={label:frames[t:labels[n+1][0] if n+1<len(labels) else len(frames)] for n,(t,label) in enumerate(labels)}
 return info[0],actions

def number(value):
    """以足够精度输出 Godot 浮点字面量，避免负零和科学计数差异。"""
    return f'{value:.8f}'.rstrip('0').rstrip('.') if abs(value) > 0.000000005 else '0'


def transform_text(matrix):
    """转换为 Godot Transform2D 的列向量参数次序。"""
    # PAM 的行序分量改成 Godot 的列序分量。
    a, c, b, d, x, y = matrix
    return 'Transform2D('+', '.join(number(value) for value in (a, b, c, d, x, y))+')'


def write_scene(filename, root_name, actions, fps, autoplay=''):
    """为各原动作生成离散帧轨道，确保切换动作时不会残留隐藏部件。"""
    # 所有动作共享一张原版图集；图集区域按资源名稳定排序。
    images = sorted({item[0] for frames in actions.values() for frame in frames for item in frame})
    texture_ids = {name: f'Texture_{index:03d}' for index, name in enumerate(images)}
    # 最大同时绘制层数，节点序号对应当帧绘制顺序。
    layer_count = max(len(frame) for frames in actions.values() for frame in frames)
    lines = ['[gd_scene format=3]', '']
    # 此场景实际引用的原图集，避免让普通电球额外加载命中图集。
    for parent in sorted({REGIONS[name]['parent'] for name in images}):
        lines += [f'[ext_resource type="Texture2D" path="res://assets/adventure/plants/pokra/{ATLASES[parent]}" id="{parent}"]', '']
    # 原图集中的无损区域引用。
    for name in images:
        region = REGIONS[name]
        lines += [f'[sub_resource type="AtlasTexture" id="{texture_ids[name]}"]', f'atlas = ExtResource("{region["parent"]}")',
                  'region = Rect2('+', '.join(str(region[key]) for key in ('ax','ay','aw','ah'))+')', 'filter_clip = true', '']
    # 原 PAM 暂无加色图层；显式断言，防止未来源更新时悄悄改变混合方式。
    assert not any(item[3] for frames in actions.values() for frame in frames for item in frame)
    # 各动作逐帧值轨道，所有姿态保持原 30fps，不做补间。
    for name, frames in actions.items():
        lines += [f'[sub_resource type="Animation" id="Animation_{name}"]', f'resource_name = "{name}"',
                  f'length = {number(len(frames)/fps)}', f'step = {number(1/fps)}']
        if name.startswith('idle') or name.startswith('projectile'):
            lines.append('loop_mode = 1')
        # 当前动作轨道序号。
        track = 0
        # 每层都在零时刻写入完整初态，动作切换时可以安全复用节点。
        for layer in range(layer_count):
            # 图层的可见性、贴图、变换与原版颜色四类属性。
            properties = {'visible': [], 'texture': [], 'transform': [], 'self_modulate': []}
            # 当前帧中的可选图层条目；不存在则隐藏并恢复默认状态。
            for frame in frames:
                item = frame[layer] if layer < len(frame) else None
                properties['visible'].append('true' if item else 'false')
                properties['texture'].append(f'SubResource("{texture_ids[item[0]]}")' if item else 'null')
                properties['transform'].append(transform_text(item[1] if item else IDENTITY))
                properties['self_modulate'].append('Color('+', '.join(number(value) for value in (item[2] if item else (1,1,1,1)))+')')
            # 连续相同值只保留首次关键帧，降低资源体积。
            for prop, values in properties.items():
                changed = [index for index, value in enumerate(values) if index == 0 or value != values[index-1]]
                lines += [f'tracks/{track}/type = "value"', f'tracks/{track}/path = NodePath("Rig/Layer{layer:02d}:{prop}")',
                          f'tracks/{track}/interp = 0', f'tracks/{track}/loop_wrap = false', f'tracks/{track}/keys = {{',
                          '"times": PackedFloat32Array('+', '.join(number(index/fps) for index in changed)+'),',
                          '"transitions": PackedFloat32Array('+', '.join('1' for _index in changed)+'),',
                          '"update": 1,', '"values": ['+', '.join(values[index] for index in changed)+']', '}']
                track += 1
        lines.append('')
    lines += ['[sub_resource type="AnimationLibrary" id="library"]', '_data = {',
              ',\n'.join(f'&"{name}": SubResource("Animation_{name}")' for name in actions), '}', '',
              f'[node name="{root_name}" type="Node2D"]', '', '[node name="Rig" type="Node2D" parent="."]', 'scale = Vector2(1, 1)', '']
    # 默认显示首个动作的首帧，编辑器和无处理预览也能显示原图。
    first = next(iter(actions.values()))[0]
    for layer in range(layer_count):
        lines += [f'[node name="Layer{layer:02d}" type="Sprite2D" parent="Rig"]', 'centered = false']
        if layer < len(first):
            item = first[layer]
            lines += [f'texture = SubResource("{texture_ids[item[0]]}")', 'transform = '+transform_text(item[1]),
                      'self_modulate = Color('+', '.join(number(value) for value in item[2])+')']
        else:
            lines.append('visible = false')
        lines.append('')
    lines += ['[node name="AnimationPlayer" type="AnimationPlayer" parent="."]', 'libraries = {&"": SubResource("library")}']
    if autoplay:
        lines.append(f'autoplay = "{autoplay}"')
    # 写入独立场景，不触碰植物注册、碰撞或运行时脚本。
    destination = GAME/filename
    destination.write_text('\n'.join(lines)+'\n', encoding='utf-8')
    print(destination.name, len(actions), 'actions', layer_count, 'layers')




def convert(frames,pivot,scale):
    origin=np.array([[scale,0,-pivot[0]*scale],[0,scale,-pivot[1]*scale],[0,0,1]])
    return [[(name,(m2[0,0],m2[0,1],m2[1,0],m2[1,1],m2[0,2],m2[1,2]),tuple(color),blend) for name,m,color,blend in frame for m2 in [origin@m]] for frame in frames]


REGIONS=regions
ATLASES={"ATLASIMAGE_ATLAS_PLANTPOKRA_1200_00":"atlas.png"}
IDENTITY=(1,0,0,1,0,0)

def bake_stall(frames):
    # Original POKRA_EFFECT is a drifting purple overlay. Flatten only its effect layers,
    # not the character: one translucent sprite per active status, never one per hit.
    assets=GAME/"assets/adventure/plants/pokra"
    atlas=Image.open(assets/"atlas.png").convert("RGBA")
    scale=.34
    anchor=(195,125)
    origin=np.array([[scale,0,160-anchor[0]*scale],[0,scale,160-anchor[1]*scale],[0,0,1.]])
    page=Image.new("RGBA",(1024,1024));x=y=1;row=0;out=[]
    ATLASES["STALL_ATLAS"]="stall_fx.png"
    for i,frame in enumerate(frames):
        canvas=Image.new("RGBA",(320,320))
        for name,m,color,blend in frame:
            r=REGIONS[name]
            ax,ay,w,h=[r[k] for k in ("ax","ay","aw","ah")]
            tile=atlas.crop((ax,ay,ax+w,ay+h))
            tile=Image.fromarray((np.asarray(tile,dtype=float)*color).clip(0,255).astype("uint8"))
            draw=tile.transform(canvas.size,Image.Transform.AFFINE,np.linalg.inv(origin@m)[:2,:].ravel(),resample=Image.Resampling.BICUBIC)
            if blend:
                a=np.asarray(canvas,dtype=float);b=np.asarray(draw,dtype=float)
                a[:,:,:3]=np.minimum(255,a[:,:,:3]+b[:,:,:3]*b[:,:,3:]/255)
                a[:,:,3]=np.maximum(a[:,:,3],b[:,:,3])
                canvas=Image.fromarray(a.astype("uint8"))
            else:
                canvas.alpha_composite(draw)
        bbox=canvas.getbbox()
        if bbox is None:
            out.append([]);continue
        tile=canvas.crop(bbox);w,h=tile.size
        if x+w+1>=1024:x=1;y+=row+2;row=0
        assert y+h+1<1024
        name=f"STALL_{i:03d}"
        REGIONS[name]={"parent":"STALL_ATLAS","ax":x,"ay":y,"aw":w,"ah":h}
        page.paste(tile,(x,y))
        out.append([(name,(1,0,0,1,bbox[0]-160,bbox[1]-160),(1,1,1,1),False)])
        x+=w+2;row=max(row,h)
    page.save(assets/"stall_fx.png",optimize=True)
    return out

def main():
    fps,a=decode("POKRA")
    # 原版循环的 use_hit 位于单刺第2帧、双刺第2/12帧。
    # 组合复用原始伸刺与回收动画，不直接复制全图或伪造额外击打。
    combos={
        "combo1":a["attack1"]+a["attack1loop"]+a["attack1end"],
        "combo2":a["attack2"]+a["attack2loop"]+a["attack2end"],
        "combo3":a["attack2"]+a["attack2loop"]+a["attack1loop"]+a["attack2end"],
        "combo4":a["attack2"]+a["attack2loop"]*2+a["attack2end"],
    }
    body={**{k:a[k] for k in ("idle","idle2","attack3")},**combos}
    # 保留相对姿态；主体按棋盘尺寸，刺的前伸用相同原始坐标。
    write_scene("scenes/character/plant/pokra_visual.tscn","PokraVisual",{k:convert(v,(177,249),.57) for k,v in body.items()},fps,"idle")
    fps,a=decode("POKRA_PROJECTILE")
    write_scene("scenes/bullet/pokra_spike_visual.tscn","PokraSpikeVisual",{"projectile":convert(a["projectile_t1"],(200,184),.31)},fps,"projectile")
    fps,status=decode("POKRA_EFFECT")
    write_scene("scenes/bullet/pokra_stall_visual.tscn","PokraStallVisual",{"idle":bake_stall(status["idle"])},fps,"idle")
    fps,a=decode("POKRA_HIT")
    write_scene("scenes/bullet/pokra_hit_visual.tscn","PokraHitVisual",{"hit":convert(a["hit"],(203,190),.50),"hit2":convert(a["hit2"],(203,190),.50),"hit_heavy":convert(a["hit_heavy"],(203,190),.50)},fps,None)
if __name__=="__main__":main()
