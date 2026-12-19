"""Neon District authored art contract. World metres, original fictional brands.
The district is intentionally local; other parts of Midnight City retain their
own light, architecture, ads and cinematic identity.
"""
from pathlib import Path
import math
import numpy as np

ROOT=Path(__file__).resolve().parents[4]
ART=ROOT/"assets/adventure/midnight_city/world3d"
START,END=640.,900.
CORE=(665.,890.)
BLUE=(.22,.55,1.)
CYAN=(.25,.87,1.)
VIOLET=(.65,.30,1.)
PINK=(1.,.17,.65)
def contains(x):return START<=float(x)<END
def fixture_rgb(x,y,theme=0):
    """Physical lobby/architectural fixture tint, not a screen grade."""
    i=int((float(x)-START)//27)
    return list((BLUE,VIOLET,CYAN,PINK,BLUE,CYAN)[i%6] if y<34 else (BLUE,CYAN,VIOLET)[i%3])

# Native aspect compositions and color-managed moving product illustrations.
# A mix of digital human services, hardware, and everyday future commerce.
CAMPAIGNS={
"elysium":("pack","ELYSIUM","DREAMS ON DEMAND","dream",((12,15,65),(118,45,219),(231,230,255)),3),
"memoria":("pack","MEMORIA","KEEP EVERY SECOND","memory",((7,36,83),(24,164,243),(218,250,255)),3),
"synapse":("pack","SYNAPSE","DIRECT TO MIND","implant",((19,14,55),(127,43,224),(239,227,255)),3),
"rebody":("pack","RE:BODY","UPGRADE YOURSELF","optic",((32,11,55),(232,36,153),(255,226,251)),3),
"afterlife":("pack","AFTERLIFE","NEVER DISCONNECT","core",((8,19,53),(34,91,204),(205,239,255)),3),
"velvet_ai":("portrait","VELVET AI","YOU ARE NOT ALONE","tiramisu_flower_crown",((40,9,59),(218,31,154),(255,223,251)),3),
"neon_whale":("portrait","BLUE HOUR AI","YOUR WORLD, RESTORED","deepseek_whale",((10,18,67),(31,139,238),(216,250,255)),3),
"nocturne_x":("sign","NOCTURNE","VIRTUAL CLUB / 24H","",((26,8,51),(207,25,168),(255,130,239)),1),
"implant_lab":("sign","CYBERLAB","IMPLANTS / 5F","",((8,24,60),(23,129,236),(143,239,255)),1),
"dream_hotel":("sign","DREAM","SLEEP / REPEAT","",((24,12,63),(144,61,226),(211,158,255)),1),
"neon_cinema":("sign","CINEMA","IMMERSIVE / 8F","",((12,22,61),(65,89,236),(138,207,255)),1),
"memory_shop":("sign","MEMORY","RESTORE / 24H","",((16,21,63),(31,139,218),(141,232,255)),1),
"future_food":("sign","NIGHT BITE","SYNTH FOOD / 24H","",((38,9,63),(197,30,165),(255,155,242)),1),
"neon_credit":("sale","0%","LIFE ON CREDIT","",((14,14,54),(82,56,215),(224,234,255)),2),
"pulse":("sign","PULSE","NEURAL ARCADE","",((20,10,50),(150,48,220),(232,142,255)),1),
"nova_link":("sign","NOVA LINK","ALWAYS ONLINE","",((7,27,57),(33,131,222),(143,244,255)),1),
}
SIGN_KEYS=("nocturne_x","implant_lab","dream_hotel","neon_cinema","memory_shop","future_food","pulse","nova_link")
PLANS={
62:("neon_whale","memoria",["implant_lab","nocturne_x","dream_hotel","nova_link","memory_shop","pulse","future_food","neon_cinema"],15),
63:("velvet_ai","synapse",["nocturne_x","pulse","implant_lab","neon_cinema","nova_link","dream_hotel","future_food"],14),
64:("rebody","elysium",["implant_lab","memory_shop","nova_link","nocturne_x","pulse","future_food"],14),
65:("afterlife","neon_credit",["dream_hotel","nocturne_x","neon_cinema","nova_link","memory_shop","pulse","future_food"],14),
66:("memoria","neon_credit",["memory_shop","implant_lab","nova_link","dream_hotel"],8),
67:("elysium","velvet_ai",["nocturne_x","neon_cinema","pulse","dream_hotel"],8),
68:("synapse","rebody",["implant_lab","memory_shop","future_food","nova_link"],8),
69:("afterlife",None,["nova_link","memory_shop","implant_lab"],3),
70:("memoria",None,["dream_hotel","pulse","nocturne_x"],3),
}
# Physical surfaces have cool, violet, and pink light independently.
NEON_GLYPHS=set(SIGN_KEYS)
OBJECTS={"dream","memory","implant","optic","core"}

def product(size,kind,variant=0):
    """Draw shaded industrial sci-fi product illustrations at native pixel
    resolution. These are ad artwork, never pre-rendered city lighting."""
    from PIL import Image,ImageDraw
    w,h=size; im=Image.new("RGBA",(w,h)); d=ImageDraw.Draw(im)
    def p(x,y):return (round(x*w),round(y*h))
    def poly(q,c):d.polygon([p(*v) for v in q],fill=c)
    def line(q,c,th=.012):d.line([p(*v) for v in q],fill=c,width=max(1,round(w*th)),joint="curve")
    def ell(q,c,outline=None,th=.012):d.ellipse((*p(q[0],q[1]),*p(q[2],q[3])),fill=c,outline=outline,width=max(1,round(w*th)))
    def rect(q,c,r=.02,outline=None,th=.008):d.rounded_rectangle((*p(q[0],q[1]),*p(q[2],q[3])),radius=max(1,int(w*r)),fill=c,outline=outline,width=max(1,round(w*th)))
    hue={"dream":(163,99,252),"memory":(55,204,255),"implant":(167,94,255),"optic":(250,65,159),"core":(80,149,255)}[kind]
    pale=tuple(min(255,int(v*.65+93)) for v in hue)
    dark=(24,30,60); steel=(91,113,148); black=(9,15,35)
    if kind=="dream":
        # Clinical dream capsule, a chrome shell surrounding luminous fluid.
        poly([(.28,.17),(.61,.09),(.77,.17),(.79,.70),(.68,.89),(.34,.95),(.21,.84),(.20,.28)],steel)
        rect((.25,.16,.73,.90),dark,.11,outline=pale,th=.014)
        for i in range(35):
            a=i/34; x=.29+a*.39; f=.38+.62*math.sin(math.pi*a)**.6
            line([(x,.27),(x,.76)],tuple(int(v*f) for v in hue),.013)
        ell((.31,.30,.67,.70),(22,22,65),pale,.014)
        for i in range(5):
            rr=.05+i*.028; ell((.49-rr,.50-rr*1.2,.49+rr,.50+rr*1.2),None,tuple(int(v*(1-i*.12)) for v in pale),.008)
        rect((.34,.76,.64,.82),(13,20,47),.015,outline=pale)
    elif kind=="memory":
        # Faceted memory crystal in a socketed cartridge.
        poly([(.50,.08),(.81,.29),(.77,.66),(.50,.91),(.18,.66),(.19,.29)],steel)
        poly([(.50,.10),(.74,.30),(.50,.40),(.25,.30)],pale)
        poly([(.25,.30),(.50,.40),(.50,.83),(.25,.63)],(25,96,180))
        poly([(.50,.40),(.74,.30),(.70,.64),(.50,.83)],hue)
        poly([(.18,.66),(.50,.91),(.77,.66),(.72,.82),(.50,.97),(.22,.82)],dark)
        for a in range(5):
            t=.27+a*.10;line([(t,.32),(t+.02,.61)],pale,.008)
        ell((.42,.42,.58,.61),(236,253,255))
    elif kind=="implant":
        # Printed neuro-interface module, dense machined traces and contacts.
        poly([(.24,.18),(.70,.12),(.80,.24),(.77,.75),(.64,.87),(.20,.82),(.14,.71),(.17,.30)],steel)
        rect((.20,.19,.72,.80),black,.04,outline=pale)
        rect((.35,.31,.60,.65),hue,.035,outline=(221,234,255),th=.015)
        for i in range(8):
            a=.24+i*.061
            line([(a,.24),(a,.33),(.38+.027*i,.43)],steel,.009)
            line([(a,.76),(a,.67),(.38+.027*i,.54)],hue,.010)
            rect((a-.01,.17,a+.022,.24),(180,197,218),.004)
            rect((a-.01,.77,a+.022,.84),(180,197,218),.004)
        ell((.42,.38,.54,.58),dark,pale,.013)
    elif kind=="optic":
        # Augmented eye / camera module. Lens concentric facets, brackets.
        poly([(.22,.22),(.76,.17),(.88,.32),(.84,.69),(.69,.82),(.24,.79),(.11,.66),(.13,.35)],steel)
        ell((.16,.17,.82,.84),dark,pale,.016)
        for i in range(14):
            q=i*.014; c=tuple(int(v*(.32+.58*(i%3==0))) for v in hue)
            ell((.22+q,.23+q,.76-q,.78-q),c,steel,.006)
        ell((.39,.40,.60,.61),(20,16,48),pale,.015)
        ell((.43,.44,.54,.55),(239,207,251))
        for i in range(12):
            t=i*math.tau/12;line([(.49+.30*math.cos(t),.5+.31*math.sin(t)),(.49+.33*math.cos(t),.5+.34*math.sin(t))],pale,.013)
    else:
        # Data-life core with segmented rings and suspended center.
        ell((.17,.12,.83,.88),dark,steel,.018)
        for i in range(16):
            t=i*math.tau/16; u=t+.18
            poly([(.5+.31*math.cos(t),.5+.35*math.sin(t)),(.5+.37*math.cos(t),.5+.41*math.sin(t)),(.5+.37*math.cos(u),.5+.41*math.sin(u)),(.5+.31*math.cos(u),.5+.35*math.sin(u))],pale if i%3 else steel)
        for i in range(6):
            q=.04*i;ell((.22+q,.20+q,.78-q,.80-q),None,hue,.009)
        poly([(.5,.30),(.67,.50),(.50,.70),(.33,.50)],pale)
        poly([(.50,.34),(.61,.50),(.50,.66),(.39,.50)],hue)
    return im

def hologram_art():
    """Game-owned Blue Hour AI character. The open/closed pair shares alpha
    and crop. Eyelid art is redrawn only within the eye apertures."""
    from PIL import Image,ImageDraw
    im=Image.open(ROOT/"assets/adventure/ui/player/portraits/deepseek_whale.png").convert("RGBA")
    im=im.crop(im.getbbox()); im.thumbnail((600,900),Image.Resampling.LANCZOS)
    # Match the original character's eyes in this exact normalized artwork.
    closed=im.copy(); draw=ImageDraw.Draw(closed)
    draw.polygon([(177,207),(195,195),(221,197),(232,212),(222,227),(203,231),(189,224)],fill=(245,200,184,255))
    draw.line([(178,209),(191,215),(208,218),(225,211)],fill=(48,39,67,255),width=4)
    draw.polygon([(266,178),(282,173),(308,177),(316,187),(307,204),(284,209),(268,199)],fill=(246,201,183,255))
    draw.line([(267,190),(281,196),(298,197),(313,187)],fill=(48,39,67,255),width=4)
    # Large projection is upper body: face rather than tiny entire sprite.
    for a,n in ((im,"open"),(closed,"closed")):
        # The active game strip is below the card bar. Compose an enormous
        # head-and-shoulders figure, with the face near the middle of the
        # physical projection. Transparent top space is deliberate.
        a=a.crop((52,0,420,500)); a=a.resize((512,696),Image.Resampling.LANCZOS)
        out=Image.new("RGBA",(512,896));out.alpha_composite(a,(0,165))
        out.save(ART/f"hologram_neon_{n}.png")
