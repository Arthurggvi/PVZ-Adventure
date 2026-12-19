"""Urban costume/prop/FX second pass. Uses the project's original painted parts,
preserves contour ink and texture anchors, and bakes effects offline."""
from pathlib import Path
import math, random, json
from PIL import Image, ImageOps, ImageDraw, ImageFont, ImageFilter, ImageChops, ImageEnhance

ROOT=Path(__file__).resolve().parents[2]
SRC=ROOT/"assets/reanim"
DEST=ROOT/"assets/adventure/zombies/urban"
FX=DEST/"fx"
FX.mkdir(parents=True,exist_ok=True)
def read(name):return Image.open(SRC/name).convert("RGBA")
def save(im,kind,name):im.save(DEST/kind/name,optimize=True)
def clamp(x):return max(0,min(255,round(x)))
def font(size,face="arial.ttf"):
    try:return ImageFont.truetype(face,size)
    except OSError:return ImageFont.load_default(size=size)
def recolor(im,fn):
    out=im.copy(); px=out.load();w,h=out.size
    for y in range(h):
        for x in range(w):
            r,g,b,a=px[x,y]
            if a: px[x,y]=(*fn(r,g,b,x,y,w,h),a)
    return out
def remap_red(r,g,b,x,y,w,h,color,stripe=False):
    lum=.299*r+.587*g+.114*b
    if r>g*1.18 and r>b*1.18:
        # Preserve the original ink, folds and directional fabric illumination.
        light=min(1.14,.19+.82*(r/255)**.68)
        if stripe and (x+round(y*.12))%6==1:light+=.12
        return tuple(clamp(c*light) for c in color)
    return r,g,b
def tint(im,color,stripe=False):
    return recolor(im,lambda r,g,b,x,y,w,h:remap_red(r,g,b,x,y,w,h,color,stripe))
def hair(im,blonde=False):
    def f(r,g,b,x,y,w,h):
        # Preserve individual strands and black contour, rather than drawing a
        # silhouette of a different hairstyle over the entire original sprite.
        if r>g*1.35 and r>b*1.2: # original red headband
            lum=.299*r+.587*g+.114*b
            shine=.32+lum/190
            if (x+round(y*.7))%14 in (1,2):return (clamp(198*shine),clamp(160*shine),clamp(110*shine))
            return (clamp(140*shine),clamp(29*shine),clamp(55*shine))
        lum=.299*r+.587*g+.114*b
        if blonde:return (clamp(12+lum*.42),clamp(8+lum*.31),clamp(8+lum*.23))
        return (clamp(lum*1.19+3),clamp(lum*.97+2),clamp(lum*.89+2))
    return recolor(im,f)
def clothing():
    # Native Jackson jacket has authentic lapels, wrinkles, pocket and ink.
    # Its matching dancer rig uses the same dimensions/anchor.
    name="Zombie_Jackson_body1.png"
    save(tint(read(name),(193,204,218),True),"jackson",name)
    save(hair(read("Zombie_Jackson_hair.png")),"jackson","Zombie_Jackson_hair.png")
    shirt=tint(read(name),(245,241,228))
    # Existing black lapel boundary remains, but the red fabric is now a
    # textured warm white. No checkerboard pattern and no pasted geometry.
    assert shirt.size==read("Zombie_dancer_body1.png").size
    save(shirt,"dancer","Zombie_dancer_body1.png")
    save(hair(read("Zombie_dancer_hair.png"),True),"dancer","Zombie_dancer_hair.png")
    # Collar is part of the original arm animation, so preserve its outlines.
    save(tint(read("Zombie_Jackson_colar.png"),(219,226,228)),"dancer","Zombie_dancer_colar.png")
    # Financier's newspaper: original ink and wrinkles remain visible in all
    # three damaged states, with salmon paper and correctly inset masthead.
    for i in (1,2,3):
        n=f"Zombie_paper_paper{i}.png";src=read(n); w,h=src.size
        def pink(r,g,b,x,y,w,h):
            lum=.299*r+.587*g+.114*b
            return (clamp(lum*1.12),clamp(lum*.90),clamp(lum*.80))
        im=recolor(src,pink)
        mask=im.getchannel('A');o=Image.new("RGBA",(w*4,h*4));d=ImageDraw.Draw(o)
        d.rounded_rectangle((int(w*.23*4),int(h*.40*4),int(w*.79*4),int(h*.58*4)),radius=5,fill=(224,177,154,245))
        d.text((int(w*.51*4),int(h*.43*4)),"FINANCIAL",font=font(max(8,int(w*.088*4)),"timesbd.ttf"),anchor="mt",fill=(52,38,31,255))
        d.text((int(w*.51*4),int(h*.51*4)),"TIMES",font=font(max(9,int(w*.12*4)),"timesbd.ttf"),anchor="mt",fill=(52,38,31,255))
        o=o.resize(im.size,Image.Resampling.LANCZOS);o.putalpha(ImageChops.multiply(o.getchannel('A'),mask))
        save(Image.alpha_composite(im,o),"paper",n)
    # Round advertising balloon: the native latex has a painted specular
    # reflection, creases and volume; colorize it instead of flattening it.
    n="Zombie_balloon_top.png";orig=read(n);w,h=orig.size
    def latex(r,g,b,x,y,w,h):
        lum=.299*r+.587*g+.114*b;light=.18+.80*(max(r,g,b)/255)**.9
        mix=(math.sin(x/w*math.pi-.4)+1)*.5
        col=(130+75*(1-mix),62+95*mix,210+26*mix)
        if lum<28:return (clamp(lum*.8),clamp(lum*.8),clamp(lum*1.1))
        return tuple(clamp(c*light) for c in col)
    im=recolor(orig,latex)
    # The logo is wrapped over the native balloon's painted shading.
    overlay=Image.new("RGBA",(w*4,h*4));d=ImageDraw.Draw(overlay)
    d.text((w*2,h*1.43),"AUREL",font=font(38,"arialbd.ttf"),anchor="mm",fill=(233,246,249,240),stroke_width=1,stroke_fill=(61,31,87,230))
    d.text((w*2,h*2.10),"24H",font=font(30,"arialbd.ttf"),anchor="mm",fill=(140,246,232,245))
    overlay=overlay.resize(im.size,Image.Resampling.LANCZOS)
    overlay.putalpha(ImageChops.multiply(overlay.getchannel('A'),orig.getchannel('A')))
    save(Image.alpha_composite(im,overlay),"balloon",n)
    # Giant suit: use the painted newspaper suit as a full garment panel over
    # the native textured anatomy. Preserve torn shoulders and ripped hems.
    jacket=read("Zombie_paper_body.png")
    for name in ("Zombie_gargantuar_body1.png","Zombie_gargantuar_body1_2.png","Zombie_gargantuar_body1_3.png"):
        src=read(name);w,h=src.size
        def suit(r,g,b,x,y,w,h):
            lum=.299*r+.587*g+.114*b
            if lum<26:return r,g,b
            # The giant's exposed green arms are separate native pieces;
            # this body sprite now reads as a tailored charcoal garment.
            light=.32+lum/170
            stripe=1.14 if (x+round(y*.11))%8==1 else 1.
            return tuple(clamp(c*light*stripe) for c in (76,88,108))
        im=recolor(src,suit);mask=src.getchannel("A")
        panel=jacket.resize((int(w*.67),int(h*.98)),Image.Resampling.LANCZOS)
        panel=ImageEnhance.Brightness(panel).enhance(1.34)
        overlay=Image.new("RGBA",im.size);overlay.alpha_composite(panel,(int(w*.18),int(h*.02)))
        overlay.putalpha(ImageChops.multiply(overlay.getchannel("A"),mask))
        save(Image.alpha_composite(im,overlay),"gargantuar",name)
    # Billboard: retain the painted native shaft, bolts, cap and mounting
    # silhouette. Inset the same AUREL campaign texture used by city buildings.
    name="Zombie_gargantuar_telephonepole.png";orig=read(name);w,h=orig.size
    im=recolor(orig,lambda r,g,b,x,y,w,h:(clamp((r+g+b)/3*.87),clamp((r+g+b)/3*.99),clamp((r+g+b)/3*1.08)))
    ad=Image.open(ROOT/"assets/adventure/midnight_city/world3d/metro_ad_lux.webp").convert("RGBA")
    ad=ImageOps.fit(ad,(45,59),method=Image.Resampling.LANCZOS)
    # Detailed metal housing with an actual textured ad, attached to the pole.
    case=Image.new("RGBA",(55,66));d=ImageDraw.Draw(case)
    d.rounded_rectangle((0,0,54,65),radius=3,fill=(21,26,34),outline=(8,12,17),width=2)
    d.rounded_rectangle((3,3,51,62),radius=2,fill=(107,123,143),outline=(179,194,209),width=1)
    case.alpha_composite(ad,(5,4));d.line((4,4,49,4),fill=(223,167,241),width=1)
    for pt in [(3,3),(51,3),(3,61),(51,61)]:d.point(pt,fill=(221,228,235))
    case=case.rotate(19,Image.Resampling.BICUBIC,expand=True)
    im.alpha_composite(case,(0,0))
    save(im,"gargantuar",name)
    # Damage stage textures referenced by native animation keys must remain
    # urban too, not revert to the original straitjacket.
    p=DEST/"urban_art_map.json";manifest=json.loads(p.read_text(encoding="utf-8"))
    for n in ("Zombie_gargantuar_body1_2.png","Zombie_gargantuar_body1_3.png"):
        manifest["51"]["res://assets/reanim/"+n]="res://assets/adventure/zombies/urban/gargantuar/"+n
    p.write_text(json.dumps(manifest,indent=2)+"\n",encoding="utf-8")
def props():
    # The original is split into two actual painted pole parts. Compose and
    # crop their union, retaining black outline and endcaps.
    a=read("Zombie_polevaulter_pole.png")
    a.alpha_composite(read("Zombie_polevaulter_pole2.png"))
    a=a.crop(a.getbbox()).resize((408,20),Image.Resampling.LANCZOS)
    def carbon(r,g,b,x,y,w,h):
        lum=.299*r+.587*g+.114*b
        if lum<30:return (clamp(lum*.9),clamp(lum*.95),clamp(lum*1.1))
        weave=6*math.sin(x*.34+y*.8)*math.sin(x*.46-y*.75)
        spec=14*math.exp(-((y-h*.31)/(h*.15))**2)
        if x<24 or x>w-24: return tuple(clamp(lum*c+spec) for c in (.98,1.06,1.14))
        if 34<x<43 or w-43<x<w-34:return (clamp(lum*.37),clamp(lum*.95+30),clamp(lum*1.08+30))
        return tuple(clamp(lum*c+weave+spec) for c in (.59,.71,.79))
    prop=recolor(a,carbon);prop.save(FX/"carbon_pole.png")
    # Both carried source halves receive the same material; no visible switch
    # from red training rod to carbon prop during the jump.
    for n in ("Zombie_polevaulter_pole.png","Zombie_polevaulter_pole2.png"):
        save(recolor(read(n),carbon),"pole",n)
def effects():
    # Offline compositing of the game's hand-painted electric arc and impact
    # sprites. No runtime polylines. The original texture is treated as a
    # branching discharge with a soft bloom and a separate contact flash.
    arc=Image.open(ROOT/"assets/adventure/zombies/arbiter_x/energy_arc.png").convert("RGBA")
    atlas=Image.open(ROOT/"assets/adventure/plants/electric_peashooter/electric_peashooter_hit_atlas.png").convert("RGBA")
    bolt=atlas.crop((0,0,108,168))
    flare=atlas.crop((110,130,181,207))
    rng=random.Random(371)
    frame_size=(384,128);sheet=Image.new("RGBA",(frame_size[0]*4,frame_size[1]*2))
    for i in range(8):
        im=Image.new("RGBA",frame_size);t=i/7
        for j in range(4):
            sprite=arc.rotate(72+rng.uniform(-25,25),Image.Resampling.BICUBIC,expand=True)
            sprite=sprite.resize((int(102+26*rng.random()),int(40+14*rng.random())),Image.Resampling.LANCZOS)
            if j%2:sprite=ImageOps.mirror(sprite)
            sprite.putalpha(sprite.getchannel("A").point(lambda a:round(a*(1-t)**.6)))
            im.alpha_composite(sprite,(j*84+int(rng.uniform(-9,9)),44+int(rng.uniform(-10,13))))
        for j in range(3):
            b=bolt.resize((25,44),Image.Resampling.LANCZOS).rotate(rng.uniform(-35,35),Image.Resampling.BICUBIC,expand=True)
            b.putalpha(b.getchannel("A").point(lambda a:round(a*.68*(1-t))))
            im.alpha_composite(b,(55+j*122,19+int(rng.uniform(0,18))))
            f=flare.resize((70,22),Image.Resampling.LANCZOS)
            f.putalpha(f.getchannel("A").point(lambda a:round(a*.67*(1-t)**2)))
            im.alpha_composite(f,(32+j*124,80))
        # Retain the crisp illustrated discharge above a spread of its actual
        # texture, not a separately drawn abstract line.
        glow=im.filter(ImageFilter.GaussianBlur(5))
        glow.alpha_composite(im)
        sheet.alpha_composite(glow,((i%4)*384,(i//4)*128))
    sheet.save(FX/"electric_discharge.png")
    # Reuse the original illustrated spark, with an additive-looking feather
    # baked from its alpha. Used for the dance snap and ad-balloon blackout.
    flare=Image.open(ROOT/"assets/reanim/GoldMagnet_bigspark1.png").convert("RGBA")
    flare=flare.resize((96,96),Image.Resampling.LANCZOS)
    base=flare.filter(ImageFilter.GaussianBlur(5));base.alpha_composite(flare)
    base.save(FX/"snap_flash.png")
if __name__=="__main__":
    clothing();props();effects();print("Urban painted costume, carbon pole, electric atlas and flash baked.")
