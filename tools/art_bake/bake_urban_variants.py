"""Bake city-specific segmented costume art from the licensed project's original rig.
Each replacement retains source dimensions and anchor coordinates; no runtime drawing or
sprite/animation changes are needed. Rebuild with Python + Pillow.
"""
from pathlib import Path
import json
import re
import math
from PIL import Image, ImageDraw, ImageFont, ImageOps, ImageFilter, ImageChops

ROOT = Path(__file__).resolve().parents[2]
DEST = ROOT / "assets/adventure/zombies/urban"
SRC = ROOT / "assets/reanim"
SPECS = [(46,"jackson","009_jackson","Zombie_Jackson_"),
         (47,"dancer","010_dancer","Zombie_dancer_"),
         (48,"pole","004_pole_vaulter","Zombie_polevaulter_"),
         (49,"paper","006_paper","Zombie_paper_"),
         (50,"balloon","017_balloon","Zombie_balloon_"),
         (51,"gargantuar","024_gargantuar","Zombie_gargantuar_")]
def clamp(v): return max(0,min(255,round(v)))
def luminance(rgb): return .299*rgb[0]+.587*rgb[1]+.114*rgb[2]
def cloth(im, color, preserve_skin=True, stripes=False, smooth=False, select_red=False):
    im=im.copy(); p=im.load(); w,h=im.size
    for y in range(h):
        for x in range(w):
            r,g,b,a=p[x,y]
            if not a: continue
            lum=luminance((r,g,b))
            if lum<27: continue
            if preserve_skin and 0.73 < r/max(g,1) < 1.27 and g>b*1.16 and g>50: continue
            if select_red and not (r>g*1.16 and r>b*1.12): continue
            shade=(.76+.26*math.sin((x/w+.1)*math.pi)+.09*math.cos(y/h*4)) if smooth else (.52+lum/210)
            if stripes and (x+int(y*.15))%7==1: shade+=.25
            p[x,y]=tuple(clamp(c*shade) for c in color)+(a,)
    return im
def overlay(im, painter, clip=True):
    q=Image.new('RGBA',(im.width*3,im.height*3));d=ImageDraw.Draw(q)
    w,h=im.size
    def pts(p): return [(round(x*w*3),round(y*h*3)) for x,y in p]
    def polygon(p,c): d.polygon(pts(p),fill=c)
    def line(p,c,width=1): d.line(pts(p),fill=c,width=max(1,round(width*3)),joint='curve')
    def ellipse(box,c): d.ellipse([round(box[0]*w*3),round(box[1]*h*3),round(box[2]*w*3),round(box[3]*h*3)],fill=c)
    def label(x,y,t,size,c):
        try: f=ImageFont.truetype('arialbd.ttf',max(7,round(size*3)))
        except OSError: f=ImageFont.load_default(size=max(7,round(size*3)))
        d.text((int(x*w*3),int(y*h*3)),t,font=f,fill=c,anchor='mm')
    painter(polygon,line,ellipse,label)
    q=q.resize(im.size,Image.Resampling.LANCZOS)
    if clip:q.putalpha(ImageChops.multiply(q.getchannel('A'),im.getchannel('A')))
    return Image.alpha_composite(im,q)
def shirt(im, tie=True):
    im=cloth(im,(222,227,231),True,False,True)
    def paint(p,l,e,t):
        l([(.36,.23),(.45,.42),(.49,.89)],(92,107,118,200),.8)
        p([(.24,.14),(.42,.29),(.35,.43),(.18,.29)],(245,248,248,255))
        p([(.45,.29),(.65,.15),(.62,.38),(.52,.43)],(251,250,245,255))
        for y in (.47,.61,.76):e((.45,y,.49,y+.045),(58,73,85,230))
        if tie:
            p([(.43,.3),(.49,.27),(.56,.34),(.52,.43),(.60,.72),(.52,.83),(.46,.72),(.47,.43)],(83,28,54,255))
            l([(.51,.5),(.55,.55)],(205,168,168,255),.9)
    return overlay(im,paint)
def make(kind, name, im):
    n=name.lower()
    torso='body1' in n or n.endswith('_body.png')
    leg='leg' in n or 'lowerbody' in n
    arm='arm_upper' in n or 'arm_lower' in n
    if kind=='jackson':
        if 'hair' in n:
            def paint(p,l,e,t):
                p([(.06,.34),(.17,.15),(.41,.07),(.68,.1),(.86,.25),(.95,.45),(.85,.58),(.73,.33),(.52,.27),(.32,.33),(.14,.53)],(31,26,26,255))
                for x in (.22,.34,.46,.57):l([(x,.18),(x+.18,.15),(x+.3,.28)],(85,73,61,200),.9)
            return overlay(Image.new('RGBA',im.size),paint,False)
        if torso or 'body2' in n or leg or arm or 'colar' in n:
            return cloth(im,(148,157,170),True,True,False,False)
    if kind=='dancer':
        if torso:return shirt(im,False)
        if 'hair' in n:
            def paint(p,l,e,t):
                p([(.06,.48),(.16,.25),(.33,.19),(.27,.10),(.47,.27),(.55,.15),(.72,.37),(.91,.46),(.88,.67),(.58,.61),(.28,.58)],(57,43,37,255))
                p([(.07,.54),(.40,.48),(.81,.57),(.88,.67),(.54,.71),(.09,.65)],(115,24,54,255))
                p([(.81,.56),(.95,.65),(.84,.76),(.97,.88),(.83,.94),(.73,.73)],(139,33,63,255))
                for x in (.22,.41,.60):l([(x,.53),(x-.06,.66)],(232,174,121,255),1.3)
            return overlay(Image.new('RGBA',im.size),paint,False)
        if 'earing' in n:return cloth(im,(188,160,81),False)
        if leg or 'body2' in n:return cloth(im,(38,47,66),False)
        if arm or 'colar' in n:return cloth(im,(223,226,232),True,False,True)
    if kind=='pole':
        if torso or 'body2' in n or leg or arm:
            im=cloth(im,(36,57,70),True,False,False,True)
            if torso:
                def paint(p,l,e,t):
                    l([(.18,.16),(.33,.35),(.51,.77)],(110,240,211,240),1.7)
                    p([(.56,.30),(.72,.34),(.64,.45),(.54,.42)],(220,240,232,255))
                    l([(.57,.39),(.64,.40)],(31,68,80,255),1)
                im=overlay(im,paint)
            if 'outerarm_lower' in n:
                im=overlay(im,lambda p,l,e,t:(p([(.21,.72),(.73,.72),(.70,.91),(.17,.91)],(26,36,45,255)),p([(.32,.72),(.62,.72),(.61,.86),(.29,.86)],(48,197,204,255))))
            return im
        if 'pole' in n.removeprefix('zombie_polevaulter_') and 'pole' in n.split('_')[-1]:return cloth(im,(155,189,202),False)
    if kind=='paper':
        if re.search(r'_paper[123]\.png$',n):
            im=cloth(im,(236,185,163),False,False,True)
            def paint(p,l,e,t):
                p([(.20,.21),(.84,.19),(.83,.42),(.21,.43)],(237,188,169,255))
                t(.51,.28,'FINANCIAL',im.width*.105,(45,41,37,255))
                t(.51,.39,'TIMES',im.width*.13,(45,41,37,255))
                l([(.20,.46),(.82,.46)],(68,61,52,235),1)
                for y in (.53,.59,.65,.71,.77,.83):l([(.25,y),(.49,y)],(108,88,78,220),.75)
                l([(.55,.82),(.60,.67),(.68,.72),(.76,.54),(.82,.58)],(24,110,86,255),1.2)
            return overlay(im,paint)
        if leg or arm or torso:
            return cloth(im,(53,60,75),True,True,False)
    if kind=='balloon':
        if '_top' in n:
            def paint(p,l,e,t):
                e((.04,.035,.96,.96),(18,23,44,255))
                e((.09,.08,.91,.91),(45,29,82,255))
                e((.145,.13,.86,.87),(19,43,66,255))
                l([(.12,.35),(.27,.14),(.61,.09),(.83,.26),(.90,.51),(.79,.78),(.55,.91),(.28,.85),(.12,.65),(.12,.35)],(247,58,190,255),2.0)
                l([(.22,.65),(.38,.43),(.49,.60),(.72,.32),(.81,.4)],(63,246,236,255),2.4)
                t(.5,.39,'CITY',10,(239,252,255,255))
                t(.51,.67,'24H',11,(250,240,210,255))
            return overlay(Image.new('RGBA',im.size),paint,False)
        if '_bottom' in n:return cloth(im,(230,72,178),False)
        if torso:return shirt(im,True)
        if arm or 'body2' in n:return cloth(im,(216,224,232),True,False,True)
        if leg:return cloth(im,(43,53,76),True)
    if kind=='gargantuar':
        if 'telephonepole' in n:
            def paint(p,l,e,t):
                p([(.13,.24),(.96,.83),(.97,.95),(.08,.38)],(32,37,52,255))
                p([(.16,.24),(.96,.84),(.96,.89),(.15,.30)],(128,151,170,255))
                p([(.01,.08),(.47,.04),(.58,.60),(.09,.70)],(24,26,43,255))
                p([(.035,.11),(.455,.07),(.55,.58),(.115,.65)],(21,47,65,255))
                l([(.035,.11),(.455,.07),(.55,.58),(.115,.65),(.035,.11)],(244,59,163,255),2.5)
                l([(.07,.16),(.42,.13),(.50,.53),(.15,.59),(.07,.16)],(70,238,228,255),1.4)
                t(.29,.28,'BUY',17,(250,247,233,255))
                t(.31,.46,'24H',13,(94,243,231,255))
            return overlay(Image.new('RGBA',im.size),paint,False)
        if '_head' in n and 'charred' not in n:
            def paint(p,l,e,t):
                p([(.08,.36),(.36,.31),(.44,.36),(.89,.32),(.94,.39),(.85,.58),(.55,.59),(.43,.45),(.30,.55),(.10,.51)],(9,16,23,255))
                l([(.12,.40),(.31,.37)],(106,158,174,255),1.3)
                l([(.51,.39),(.82,.36)],(106,158,174,255),1.4)
                l([(.91,.38),(.99,.34)],(196,166,95,255),1.3)
            return overlay(im,paint)
        if torso:
            im=cloth(im,(53,66,87),False,True,True)
            def paint(p,l,e,t):
                p([(.21,.18),(.36,.13),(.53,.56),(.57,.24),(.69,.19),(.55,.86),(.34,.79)],(233,233,224,255))
                p([(.39,.29),(.49,.28),(.51,.39),(.49,.64),(.44,.75),(.39,.62),(.44,.39)],(123,36,69,255))
                p([(.16,.17),(.29,.10),(.44,.49),(.34,.76),(.23,.44)],(64,84,107,255))
                p([(.67,.16),(.80,.24),(.69,.50),(.56,.79),(.55,.51)],(63,77,102,255))
                for y in (.56,.74):e((.50,y,.535,y+.045),(197,170,113,255))
            return overlay(im,paint)
        if arm or leg or 'body2' in n:return cloth(im,(48,62,82),False,True,True)
    return None

def main():
    manifest={}
    for ident,kind,scene,prefix in SPECS:
        scene_text=(ROOT/f"scenes/character/zombie/zombie_{scene}.tscn").read_text(encoding="utf-8")
        paths=sorted(set(re.findall(r'path="res://(assets/reanim/[^"]+\.png)"',scene_text)))
        mapping={}
        for source in paths:
            path=ROOT/source; name=path.name
            if not name.lower().startswith(prefix.lower()):continue
            im=Image.open(path).convert('RGBA')
            out=make(kind,name,im)
            if out is None:continue
            assert out.size==im.size,(name,out.size,im.size)
            target=DEST/kind/name
            target.parent.mkdir(parents=True,exist_ok=True)
            out.save(target,optimize=True)
            mapping['res://'+source]='res://'+target.relative_to(ROOT).as_posix()
        manifest[str(ident)]=mapping
        print(kind,len(mapping))
    (DEST/'urban_art_map.json').write_text(json.dumps(manifest,ensure_ascii=False,indent=2)+'\n',encoding='utf-8')
if __name__=='__main__':
    main()
    from bake_urban_visual_polish import clothing, props, effects
    clothing(); props(); effects()
    from bake_urban_identity_pass import run
    run()
