"""Bake the two new Rift explosive payload icons, sharing the resulting texture with flight art."""
from pathlib import Path
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "assets/rift/ui/icons"
SCALE = 4
im = Image.new("RGBA", (96*SCALE,96*SCALE))
d = ImageDraw.Draw(im)
def ellipse(box, fill, outline=None, width=1):
    d.ellipse(tuple(round(x*SCALE) for x in box), fill=fill, outline=outline, width=round(width*SCALE))
def poly(points, fill):
    d.polygon([(round(x*SCALE),round(y*SCALE)) for x,y in points], fill=fill)
def line(points, fill, width):
    d.line([(round(x*SCALE),round(y*SCALE)) for x,y in points], fill=fill, width=round(width*SCALE), joint="curve")
# Blackened iron shell with a brass shock band and burning fuse, intentionally not an ordinary pea reskin.
ellipse((13,23,80,83),"#352a25","#211b17",2.5)
ellipse((18,28,75,78),"#60564a")
ellipse((22,29,66,69),"#8b7b63")
ellipse((30,32,56,49),"#b5a58b")
poly([(28,27),(38,25),(65,29),(73,39),(70,45),(59,38),(32,34)],"#b67b38")
line([(29,29),(39,27),(61,31),(70,38)],"#efd092",2)
poly([(32,25),(35,15),(48,12),(57,21),(54,27)],"#3b3025")
poly([(37,23),(39,17),(47,15),(52,22)],"#ca9c57")
line([(44,16),(46,9),(54,8),(60,12)],"#422b20",3.5)
poly([(58,15),(55,5),(60,8),(64,1),(65,9),(73,8),(67,15),(63,20)],"#d45521")
poly([(60,13),(59,8),(63,10),(66,5),(65,13)],"#ffe0a0")
ellipse((65,53,71,60),"#c3a675")
im.resize((96,96),Image.Resampling.LANCZOS).save(OUT/"ammo_explosive.webp",lossless=True)
# The cannon is the genuine native cob art, fitted into the existing icon aperture.
cob = Image.open(ROOT/"assets/reanim/CobCannon_cob.png").convert("RGBA")
cob = cob.crop(cob.getbbox())
cob.thumbnail((84,76),Image.Resampling.LANCZOS)
im = Image.new("RGBA",(96,96))
im.alpha_composite(cob,((96-cob.width)//2,(96-cob.height)//2))
im.save(OUT/"ammo_cob_cannon.webp",lossless=True)
print("Baked 2 transparent payload icons")
