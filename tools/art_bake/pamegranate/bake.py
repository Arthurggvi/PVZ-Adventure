"""从原版 PAM 重建普通动作、单颗种子及其散射轨迹。需要 numpy。"""
from pathlib import Path
import json, copy, math, numpy as np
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
        lines += [f'[ext_resource type="Texture2D" path="res://assets/adventure/plants/pamegranate/{ATLASES[parent]}" id="{parent}"]', '']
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
ATLASES={"ATLASIMAGE_ATLAS_PLANTPAMEGRANATE_1200_00":"atlas.png"}
IDENTITY=(1,0,0,1,0,0)
PIVOT=(190,234)
BODY_SCALE=.62
def center(part):
    name,m,_,_=part
    return (m @ np.array([regions[name]["aw"]/2,regions[name]["ah"]/2,1]))[:2]
def main():
    fps,actions=decode("PAMEGRANATE")
    # 原版源场景的根位移不能直接当作本工程的格距。保留所有相对关节、
    # 表情、旋转及竖向跳跃，仅将前冲根位移按格内尺度收束。
    idle_center=center(next(part for part in actions["idle"][0] if part[0].endswith("115X89")))
    attack=[]
    for frame in actions["attack"]:
        body_part=next((part for part in frame if part[0].endswith("115X89")),None)
        shift=0.0 if body_part is None else (center(body_part)[0]-idle_center[0])*.80
        corrected=[]
        for name,transform,tint,blend in frame:
            transform=transform.copy()
            transform[0,2]-=shift
            corrected.append((name,transform,tint,blend))
        attack.append(corrected)
    actions["attack"]=attack
    body={k:convert(actions[k],PIVOT,BODY_SCALE) for k in ("idle","idle2","idle3","attack")}
    write_scene("scenes/character/plant/pamegranate_visual.tscn","PamegranateVisual",body,fps,"idle")
    # 源效果中每两帧发出一颗独立种子，抽取实际种子轨迹方向而非伪造扇形。
    fps,bullet=decode("PAMEGRANATE_BULLET")
    def solid(frame):return [center(p) for p in frame if p[0].endswith("27X25") and p[2][3]>.99]
    rays=[]
    for i in range(0,11,2):
        current=solid(bullet["attack"][i]);following=solid(bullet["attack"][i+1])
        start=current[-1];delta=following[-1]-start
        rays.append(delta/np.linalg.norm(delta))
    # 将第一颗种子和它的原始拖尾从完整齐射时间轴解耦；无每弹 AnimationPlayer。
    first=bullet["attack"][0];anchor=center(first[-1]);angle=math.atan2(rays[0][1],rays[0][0])
    c,s=math.cos(-angle),math.sin(-angle)
    correction=np.array([[c,-s,0],[s,c,0],[0,0,1.]])
    scale=.52
    origin=np.eye(3);origin[:2,2]=-anchor
    transform=np.diag([scale,scale,1.])@correction@origin
    lines=['[gd_scene format=3]','','[ext_resource type="Texture2D" path="res://assets/adventure/plants/pamegranate/atlas.png" id="Atlas"]']
    for i,(name,m,tint,blend) in enumerate(first):
        reg=regions[name];lines+=['',f'[sub_resource type="AtlasTexture" id="Texture_{i}"]','atlas = ExtResource("Atlas")',f'region = Rect2({reg["ax"]}, {reg["ay"]}, {reg["aw"]}, {reg["ah"]})','filter_clip = true']
    lines+=['','[node name="PamegranateSeedVisual" type="Node2D"]']
    for i,(name,m,tint,blend) in enumerate(first):
        v=transform@m
        lines+=['',f'[node name="Layer{i}" type="Sprite2D" parent="."]','centered = false',f'texture = SubResource("Texture_{i}")','transform = '+transform_text((v[0,0],v[0,1],v[1,0],v[1,1],v[0,2],v[1,2])),'self_modulate = Color('+', '.join(number(x) for x in tint)+')']
    (GAME/'scenes/bullet/pamegranate_seed_visual.tscn').write_text('\n'.join(lines)+'\n',encoding='utf8')
    fps,hit=decode("PAMEGRANATE_BULLET_HIT")
    write_scene("scenes/bullet/pamegranate_hit_visual.tscn","PamegranateHitVisual",{"impact":convert(hit["attack"],(195,195),.48)},fps,None)
    # 喷嘴由同一源动画中 21X18 的嘴唇贴图位置取得；每个实际出手帧使用对应位置。
    mouths=[]
    for i in range(29,40,2):
        part=next(p for p in actions["attack"][i] if p[0].endswith("21X18"))
        xy=(center(part)-np.array(PIVOT))*BODY_SCALE
        mouths.append(xy)
    def vec(v):return f'Vector2({v[0]:.6f}, {v[1]:.6f})'
    profile=['## 由原版 30 FPS PAM 自动生成：六颗散射种子的离手帧、方向与嘴部挂点。','extends RefCounted','','## 原本体 begin_fire 事件与每两帧生成一颗种子的时序。','const FIRST_FRAME: int = 29','const FRAME_GAP: int = 2','const SOURCE_FPS: float = 30.0','## 从原版 PAMEGRANATE_BULLET 攻击段的实际种子轨迹计算。','const RAYS: Array[Vector2] = ['+', '.join(vec(v) for v in rays)+']','## 原版攻击对应帧的嘴唇位置，已换算为本工程分层视觉坐标。','const MOUTHS: Array[Vector2] = ['+', '.join(vec(v) for v in mouths)+']']
    (GAME/'scripts/character/plant/pamegranate_volley_profile.gd').write_text('\n'.join(profile)+'\n',encoding='utf8')
if __name__=="__main__":
    main()
