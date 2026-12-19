"""Bake the Midnight City HUD's native-size nine-slice and card textures."""
from pathlib import Path
from PIL import Image, ImageDraw, ImageFilter
import math
import random

ROOT = Path(__file__).resolve().parents[4]
SRC = ROOT / "assets/image/ui/ui_card"
OUT = ROOT / "assets/adventure/midnight_city/ui"
OUT.mkdir(parents=True, exist_ok=True)
S = 3

def plate(w, h, top, bottom, radius=5, border=(96, 119, 133), alpha=250):
    """Build a satin glass face, two distinct machined edges, no baked lighting streak."""
    rng = random.Random(16)
    img = Image.new("RGBA", (w*S, h*S))
    mask = Image.new("L", img.size)
    ImageDraw.Draw(mask).rounded_rectangle((1, 1, w*S-2, h*S-2), radius*S, fill=alpha)
    px = img.load()
    for y in range(h*S):
        t = y / max(1, h*S-1)
        sheen = 7*math.exp(-((t-.10)/.10)**2) + 3*math.exp(-((t-.75)/.32)**2)
        grain = rng.uniform(-1.6, 1.6)
        for x in range(w*S):
            px[x,y] = tuple(max(0,min(255,round(a*(1-t)+b*t+sheen+grain))) for a,b in zip(top,bottom))+(255,)
    img.putalpha(mask)
    d = ImageDraw.Draw(img)
    d.rounded_rectangle((1,1,w*S-2,h*S-2), radius*S, outline=(*border,230), width=S)
    d.rounded_rectangle((S*2,S*2,w*S-S*2-1,h*S-S*2-1), max(1,radius-2)*S, outline=(8,14,22,210), width=S)
    d.line((radius*S+S, S*3, (w-radius-1)*S, S*3), fill=(169,189,199,100), width=max(1,S//2))
    d.line((radius*S+S, (h-3)*S, (w-radius-1)*S, (h-3)*S), fill=(5,10,17,200), width=S)
    return img

def save(img, name):
    img.resize((img.width//S, img.height//S), Image.Resampling.LANCZOS).save(OUT/name, optimize=True)

def rounded(d, box, radius, fill, outline=None, width=1):
    d.rounded_rectangle(tuple(round(v*S) for v in box), radius*S, fill=fill, outline=outline, width=width*S)

bank=plate(446,87,(44,58,70),(13,22,32),6)
d=ImageDraw.Draw(bank)
rounded(d,(6,7,71,80),4,(15,25,35,255),(72,94,108,230))
rounded(d,(12,58,65,80),3,(7,15,23,255),(83,104,115,210))
d.line((75*S,8*S,75*S,79*S), fill=(124,148,161,185),width=S)
d.line((77*S,10*S,77*S,77*S), fill=(5,12,20,220),width=S)
# Preserve the recognizable original solar emblem; isolate the illuminated disc.
orig=Image.open(SRC/"SeedBank.png").convert("RGBA")
sun=orig.crop((20,15,59,54)).resize((39*S,39*S),Image.Resampling.LANCZOS)
circle=Image.new("L",sun.size)
ImageDraw.Draw(circle).ellipse((0,0,sun.width-1,sun.height-1),fill=255)
sun.putalpha(circle)
d.ellipse((16*S,9*S,63*S,56*S),fill=(14,21,28,255),outline=(151,129,78,255),width=S)
bank.alpha_composite(sun,(20*S,13*S))
save(bank,"seed_bank.png")

for name,mid,edge in [
    ("card_normal",(69,91,96),(100,130,133)),
    ("card_purple",(79,70,100),(159,132,190)),
    ("card_imitater",(75,83,94),(163,173,185)),
]:
    card=plate(100,140,(40,54,65),(15,25,34),7,edge)
    d=ImageDraw.Draw(card)
    rounded(d,(6,6,94,107),4,(*mid,255),(12,25,34,255))
    # Subtle glass highlight. The artwork and its original positioning remain native.
    for y in range(8*S,105*S):
        t=(y-8*S)/(97*S)
        color=tuple(round(v+12*(1-t)-10*t) for v in mid)+(255,)
        d.line((8*S,y,92*S,y),fill=color)
    d.line((9*S,8*S,91*S,8*S),fill=(*edge,245),width=S)
    rounded(d,(6,109,94,134),3,(13,22,31,255),(57,75,89,255))
    # Keep the small solar price symbol, redrawn without paper fringe.
    cx,cy=84*S,122*S
    pts=[]
    for i in range(24):
        a=math.pi*i/12
        r=(9 if i%2==0 else 5.7)*S
        pts.append((cx+math.cos(a)*r,cy+math.sin(a)*r))
    d.polygon(pts,fill=(217,177,76,255))
    d.ellipse((cx-4*S,cy-4*S,cx+4*S,cy+4*S),fill=(255,228,143,255))
    save(card,name+".png")

slot=plate(50,70,(29,41,50),(13,23,31),4,(55,76,87))
d=ImageDraw.Draw(slot)
rounded(d,(4,4,46,66),3,(17,27,35,255),(44,60,71,255))
save(slot,"empty_slot.png")
save(plate(70,72,(45,60,72),(15,24,33),6),"tool_bank.png")
# Exact native atlas geometry: top 27 px under, bottom 27 px fill.
wave=Image.new("RGBA",(158*S,54*S))
for i in range(2):
    bar=plate(158,27,(37,50,62),(12,21,30),4,(97,119,130))
    if i:
        dr=ImageDraw.Draw(bar)
        rounded(dr,(5,5,153,22),2,(52,117,126,255),(131,194,190,255))
        dr.line((7*S,7*S,151*S,7*S),fill=(171,221,215,180),width=S)
    wave.alpha_composite(bar,(0,i*27*S))
save(wave,"wave_meter.png")
