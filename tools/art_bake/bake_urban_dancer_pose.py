"""都市伴舞五秒恢复动作。以原生站姿为首尾帧，保持脚部锚点和四肢长度。"""
from pathlib import Path
import json, math, re
from PIL import Image
ROOT = Path(__file__).resolve().parents[2]
SRC = ROOT / "animation/character/zombie/010_zombie_dancer/Zombie_dancer_walk.tres"
DEST = ROOT / "animation/character/zombie/urban/urban_dancer_recovery.tres"
SHEET = ROOT.parent / "_review/urban_dancer_pose_check.png"

def vadd(a,b): return (a[0]+b[0],a[1]+b[1])
def sub(a,b): return (a[0]-b[0],a[1]-b[1])
def mul(a,s): return (a[0]*s,a[1]*s)
def norm(a): return math.hypot(*a)
def rot(a,ang): return (a[0]*math.cos(ang)-a[1]*math.sin(ang),a[0]*math.sin(ang)+a[1]*math.cos(ang))
def angle(a): return math.atan2(a[1],a[0])
def delta(a,b): return (angle(b)-angle(a)+math.pi)%(2*math.pi)-math.pi

def parse():
    source=SRC.read_text(encoding="utf-8")
    paths={m[2]:m[1] for m in re.finditer(r'path="res://([^"]+)" id="([^"]+)"',source)}
    out={}
    for tr in re.split(r"(?=tracks/\d+/type = )",source)[1:]:
        m=re.search(r'path = NodePath\("Body/BodyCorrect/([^:"]+):([^"]+)"\)',tr)
        if not m or m[1]=="_ground": continue
        name,key=m.groups()
        match=re.search(r'"values": \[(Vector2\([^)]*\)|ExtResource\("[^"]+"\)|null|[-+\d.eE]+)',tr)
        if not match: continue
        val=match[1]
        if key in ["position","scale"]:
            if not val.startswith("Vector2"): continue
            val=tuple(float(x) for x in val[8:-1].split(","))
        elif key in ["rotation","skew"]:
            try: val=float(val)
            except ValueError: continue
        elif key=="texture":
            ref=re.match(r'ExtResource\("([^"]+)"\)',val)
            if not ref: continue
            val=paths[ref[1]]
        else: continue
        out.setdefault(name,{})[key]=val
    return {k:v for k,v in out.items() if "position" in v and "rotation" in v}
BASE=parse()
P=lambda name:BASE[name]["position"]
J="Zombie_Jackson_"
def joint(a,b,l1,l2,bend):
    ab=sub(b,a)
    distance=norm(ab)
    if distance<.001: return vadd(a,(0,l1))
    d=min(distance,l1+l2-.01)
    d=max(d,abs(l1-l2)+.01)
    u=mul(ab,1/distance)
    along=(d*d+l1*l1-l2*l2)/(2*d)
    height=math.sqrt(max(0,l1*l1-along*along))
    return vadd(vadd(a,mul(u,along)),mul((-u[1],u[0]),height*bend))

def pose(depth,lean,wobble=0):
    d={name:dict(v) for name,v in BASE.items()}
    pivot=(50.,72.)
    shift=(9*depth,32*depth)
    def torso(p):return vadd(vadd(pivot,shift),rot(sub(p,pivot),lean))
    def move(name,p,dr=0):
        d[name]["position"]=p
        d[name]["rotation"]=BASE[name]["rotation"]+dr
    torso_names=[J+"body1",J+"body2","Zombie_dancer_belt",J+"colar"]
    for n in torso_names:move(n,torso(P(n)),lean)
    neck=torso(P("Anim_head1"))
    head_bow=-.23*depth+wobble
    for n in ("Anim_head1","Anim_head2","Anim_hair","Anim_earing"):
        move(n,vadd(neck,rot(sub(P(n),P("Anim_head1")),lean+head_bow)),lean+head_bow)
    # 原始位置是贴图左上角。以首帧裤缝、膝盖和鞋口的接点（本地像素）转动裤腿。
    # 起身过程中鞋和脚尖保持原位，后腿的屈膝朝向与前腿一致。
    for side, hip, knee, ankle, folded in (  # 腿侧、髋点、膝点、鞋口与蹲姿膝点。
        ("inner", (49., 73.), (56., 96.), (68., 111.), (52., 99.)),
        ("outer", (58., 84.), (49., 96.), (51., 118.), (52., 97.)),
    ):
        upper = J + side + "leg_upper"  # 腰带至膝盖的裤片。
        lower = J + side + "leg_lower"  # 裤脚始终套在鞋口上。
        bend = vadd(knee, mul(sub(folded, knee), depth))  # 当前屈膝接缝。
        thigh = delta(sub(hip, knee), sub(torso(hip), bend))  # 大腿绕膝转角。
        shin = delta(sub(knee, ankle), sub(bend, ankle))  # 小腿绕鞋口转角。
        move(upper, vadd(bend, rot(sub(P(upper), knee), thigh)), thigh)
        move(lower, vadd(ankle, rot(sub(P(lower), ankle), shin)), shin)
    # 双手落在身前，袖口跟随原有手臂动作。
    for upper,lower,hand,goal,bend in [
        (J+"innerarm_upper",J+"innerarm_lower",J+"innerarm_hand",(29.,96.),-1),
        (J+"outerarm_upper","Zombie_outerarm_lower","Zombie_outerarm_hand",(43.,91.),-1)]:
        shoulder=torso(P(upper))
        wrist=vadd(mul(P(hand),1-depth),mul(goal,depth))
        l1=norm(sub(P(lower),P(upper)));l2=norm(sub(P(hand),P(lower)))
        ray=sub(wrist,shoulder)
        if norm(ray)>l1+l2-.05:wrist=vadd(shoulder,mul(ray,(l1+l2-.05)/norm(ray)))
        elbow=joint(shoulder,wrist,l1,l2,bend)
        dr=delta(sub(P(hand),P(lower)),sub(wrist,elbow))
        move(lower,elbow,dr);move(hand,wrist,dr)
        sleeve_turn = delta(sub(P(lower),P(upper)), sub(elbow,shoulder))  # 原生上臂转角。
        if upper == J+"outerarm_upper":
            # 肩缝和袖口在贴图内部。用两处接缝的中点对齐卷袖，手和前臂沿用原轨迹。
            seam = (72., 54.)  # 首帧衬衣肩缝。
            cuff = (60., 46.)  # 首帧露出的小臂上端。
            joint_pos = vadd(elbow, rot(sub(cuff, P(lower)), dr))  # 旋转后的袖口。
            center = mul(vadd(torso(seam), joint_pos), 0.5)  # 当帧卷袖中心。
            offset = sub(P(upper), mul(vadd(seam, cuff), 0.5))  # 左上角相对中心的偏移。
            shoulder = vadd(center, rot(offset, sleeve_turn))
        move(upper, shoulder, sleeve_turn)
    return d

KEYS=[(0,BASE),(.09,pose(.23,.10)),(.23,pose(.77,-.36)),(.42,pose(1.,-.70)),
      (1.35,pose(.96,-.66,.07)),(2.35,pose(1.,-.72,-.04)),(3.4,pose(.96,-.65,.08)),
      (4.15,pose(1.,-.70)),(4.42,pose(.80,-.67)),(4.65,pose(.48,-.44)),
      (4.85,pose(.15,-.13,.14)),(5.,BASE)]
def fmt(v):
    return "Vector2(%.5f, %.5f)"%v if isinstance(v,tuple) else "%.6f"%v

def bake():
    lines=['[gd_resource type="Animation" format=3]','','[resource]',
           'resource_name = "UrbanDancerRecovery"','length = 5.0','step = 0.0166667']
    idx=0
    for name in BASE:
        for prop in ("position","rotation","scale","skew"):
            if prop not in BASE[name]:continue
            vals=[p[name][prop] for _,p in KEYS]
            prefix=f"tracks/{idx}"
            lines.extend([f'{prefix}/type = "value"',f'{prefix}/imported = false',
                          f'{prefix}/enabled = true',f'{prefix}/path = NodePath("Body/BodyCorrect/{name}:{prop}")',
                          f'{prefix}/interp = 1',f'{prefix}/loop_wrap = false',f'{prefix}/keys = {{',
                          '"times": PackedFloat32Array('+', '.join(str(t) for t,_ in KEYS)+'),',
                          '"transitions": PackedFloat32Array('+', '.join('1' for _ in KEYS)+'),',
                          '"update": 0,','"values": ['+', '.join(fmt(x) for x in vals)+']','}'])
            idx+=1
    DEST.parent.mkdir(parents=True,exist_ok=True)
    DEST.write_text('\n'.join(lines)+'\n',encoding='utf-8')
    print(f"Authored {idx} animation tracks for {len(BASE)} parts: {DEST.relative_to(ROOT)}")

def preview():
    # 取六帧离线预览，沿用原生分件层序。
    size=(220,250); scale=1.4
    from PIL import ImageDraw
    # 只使用本次登记的服饰，忽略以前试色留在目录里的同名皮肤和手脚。
    manifest = ROOT / "assets/adventure/zombies/urban/urban_art_map.json"  # 与图鉴共用的替换表。
    mapped = json.loads(manifest.read_text(encoding="utf-8"))["47"]  # 都市伴舞的纹理路径。
    sheet=Image.new("RGB",(size[0]*6,size[1]),(36,42,55))
    for i,index in enumerate((0,1,2,3,9,11)):
        time,parts=KEYS[index]; im=Image.new("RGBA",size)
        for name,part in parts.items():
            if "texture" not in part:continue
            key = "res://" + part["texture"]  # 原生动画中的完整资源路径。
            src = ROOT / mapped.get(key, key).removeprefix("res://")  # 未换装分件沿用原图。
            img = Image.open(src).convert("RGBA")  # 当前姿势的一个分件。
            x,y=part["position"]; sx,sy=part.get("scale",(1,1)); r=part["rotation"];sk=part.get("skew",0.)
            a=math.cos(r)*sx*scale;b=-math.sin(r+sk)*sy*scale;c=math.sin(r)*sx*scale;d=math.cos(r+sk)*sy*scale
            ox=x*scale+30;oy=y*scale+30
            det=a*d-b*c
            if abs(det)<1e-6:continue
            aff=(d/det,-b/det,(-d*ox+b*oy)/det,-c/det,a/det,(c*ox-a*oy)/det)
            im.alpha_composite(img.transform(size,Image.Transform.AFFINE,aff,Image.Resampling.BICUBIC))
        sheet.paste(im,(i*size[0],0),im)
        ImageDraw.Draw(sheet).text((i*size[0]+6,6),f"{time:.2f}s",fill="white")
    SHEET.parent.mkdir(exist_ok=True)
    sheet.save(SHEET)
if __name__=="__main__":bake();preview()
