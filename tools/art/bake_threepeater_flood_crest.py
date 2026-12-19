"""Bake the flood crest: one compact enamel bud, with a distinct completed crown."""
from pathlib import Path
from PIL import Image, ImageDraw

SIZE, SCALE, LIMIT = 32, 6, 11
OUT = Path(__file__).resolve().parents[2] / "assets/adventure/plants/threepeater/flood_stack_crest.png"


def p(x, y):
    return round(x*SCALE), round(y*SCALE)


def path(start, *curves):
    pts=[start]
    a=start
    for b,c,d in curves:
        for i in range(1,17):
            t=i/16
            q=1-t
            pts.append(tuple(q**3*a[j]+3*q*q*t*b[j]+3*q*t*t*c[j]+t**3*d[j] for j in (0,1)))
        a=d
    return pts


def poly(d, pts, fill):
    d.polygon([p(*v) for v in pts],fill=fill)


def line(d, pts, fill, width=1):
    d.line([p(*v) for v in pts],fill=fill,width=max(1,round(width*SCALE)),joint="curve")


def oval(d,x,y,rx,ry,fill):
    d.ellipse((*p(x-rx,y-ry),*p(x+rx,y+ry)),fill=fill)


def mask(pts):
    m=Image.new("L",(SIZE*SCALE,SIZE*SCALE))
    poly(ImageDraw.Draw(m),pts,255)
    return m


def gradient(canvas, pts, top, bottom):
    m=mask(pts)
    lo,hi=min(v[1] for v in pts),max(v[1] for v in pts)
    img=Image.new("RGBA",canvas.size)
    d=ImageDraw.Draw(img)
    for y in range(canvas.height):
        t=max(0,min(1,(y/SCALE-lo)/max(.01,hi-lo)))
        color=tuple(round(a*(1-t)+b*t) for a,b in zip(top,bottom))
        d.line((0,y,canvas.width,y),fill=color)
    canvas.paste(img,(0,0),m)


BUD=path((16,1.5),((21,5),(28.5,7),(29,14)),
         ((30,22),(24,28),(16,30.5)),((8,28),(2,22),(3,14)),((3.5,7),(11,5),(16,1.5)))
ENAMEL=path((16,4.6),((21,8),(25.4,9),(26.2,15)),
            ((26.8,21),(22.5,25),(16,27.8)),((9.5,25),(5.2,21),(5.8,15)),((6.6,9),(11,8),(16,4.6)))
DARK=(22,45,37,255)
RIM=(174,216,168,255)
RIM_SHADE=(70,121,84,255)
GOLD_EDGE=(99,49,20,255)


def wave_panel(y, half, height):
    # An engraved curved band, wider than four readable discrete facets.
    return path((16-half,y),((11,y-1.4),(21,y+1.4),(16+half,y)),
                ((16+half-.3,y+height-1),(16+half-.8,y+height),(16+half-1,y+height)),
                ((21,y+height+1.2),(11,y+height-1.2),(17-half,y+height)),
                ((16-half+.5,y+height),(16-half,y+1),(16-half,y)))


def band(canvas, y, half, n):
    pts=wave_panel(y,half,5.3)
    gradient(canvas,pts,(45,86,76,255),(25,54,55,255))
    if n:
        m=mask(pts)
        # Completed bands become a single polished ribbon; only the partial band is divided.
        layer=Image.new("RGBA",canvas.size)
        d=ImageDraw.Draw(layer)
        l=16-half
        r=l+2*half*n/4
        for iy in range(round((y-2)*SCALE),round((y+8)*SCALE)):
            t=max(0,min(1,(iy/SCALE-y)/5.3))
            color=tuple(round(a*(1-t)+b*t) for a,b in zip((194,255,225,255),(29,172,154,255)))
            d.line((round(l*SCALE),iy,round(r*SCALE),iy),fill=color,width=1)
        for k in range(1,n if n<4 else 1):
            x=l+2*half*k/4
            d.line((*p(x,y-2),*p(x,y+8)),fill=(28,91,78,255),width=round(.8*SCALE))
        # Clip the band and its filled fraction, leaving the recessed part intact.
        m2=Image.new("L",canvas.size)
        ImageDraw.Draw(m2).rectangle((0,0,round(r*SCALE),canvas.height),fill=255)
        from PIL import ImageChops
        canvas.paste(layer,(0,0),ImageChops.multiply(m,m2))
    line(ImageDraw.Draw(canvas),pts,(25,67,55,255),.62)


def normal(count):
    canvas=Image.new("RGBA",(SIZE*SCALE,SIZE*SCALE))
    d=ImageDraw.Draw(canvas)
    poly(d,BUD,DARK)
    gradient(canvas,[(16+(x-16)*.92,16+(y-16)*.92) for x,y in BUD],RIM,RIM_SHADE)
    gradient(canvas,ENAMEL,(45,101,91,255),(16,51,47,255))
    for i,(y,half) in enumerate(((20.0,7.2),(13.8,9.8),(7.6,7.2))):
        band(canvas,y,half,max(0,min(4,count-i*4)))
    # A small edge highlight reads as an in-world enamel ornament, not a HUD card.
    d=ImageDraw.Draw(canvas)
    line(d,[(5.2,14.4),(6,10.6),(10,7.1)],(218,246,200,255),.85)
    return canvas


CROWN=path((16,1.2),((18.5,4),(20,6.2),(20.4,9)),
           ((23,7),(25.5,4),(29.4,4.5)),((27.8,10),(30,15),(27.5,21.5)),
           ((25.5,27),(22,29),(16,30)),((10,29),(6.5,27),(4.5,21.5)),
           ((2,15),(4.2,10),(2.6,4.5)),((6.5,4),(9,7),(11.6,9)),
           ((12,6.2),(13.5,4),(16,1.2)))


def capped(count):
    canvas=Image.new("RGBA",(SIZE*SCALE,SIZE*SCALE))
    d=ImageDraw.Draw(canvas)
    poly(d,CROWN,GOLD_EDGE)
    gradient(canvas,[(16+(x-16)*.9,16+(y-16)*.92) for x,y in CROWN],
             (255,245,168,255),(174,93,26,255))
    # Complete crest: broad sculpted golden wings, not repeated stack icons.
    left=path((6,8),((8,10),(11.5,13),(14,21)),((10,21),(6,17),(6,8)))
    right=[(32-x,y) for x,y in left]
    gradient(canvas,left,(255,239,152,255),(201,119,37,255))
    gradient(canvas,right,(255,239,152,255),(201,119,37,255))
    d=ImageDraw.Draw(canvas)
    line(d,[(6,8),(9.5,13.5),(13,20)],(255,249,189,255),.75)
    line(d,[(26,8),(22.5,13.5),(19,20)],(255,249,189,255),.75)
    # A single large faceted jade heart.
    gem=[(16,6),(22.1,14),(20,20.8),(16,23.5),(12,20.8),(9.9,14)]
    poly(d,gem,(109,57,21,255))
    poly(d,[(16,7.9),(20.6,14),(18.8,19.8),(16,21.8),(13.2,19.8),(11.4,14)],(26,130,105,255))
    poly(d,[(16,7.9),(16,13.5),(11.4,14)],(217,255,192,255))
    poly(d,[(16,7.9),(20.6,14),(16,13.5)],(118,230,174,255))
    poly(d,[(16,13.5),(20.6,14),(18.8,19.8),(16,21.8)],(13,100,85,255))
    poly(d,[(16,13.5),(16,21.8),(13.2,19.8),(11.4,14)],(66,189,139,255))
    # The clasp itself indicates cap; its engraving preserves the exact paid count.
    # Current routes cap at 8..11 paid stacks, encoded as 8 + zero to three inlays.
    clasp=path((6.8,22),((11,24.4),(21,24.4),(25.2,22)),
               ((24,27),(19.5,29),(16,29)),((12.5,29),(8,27),(6.8,22)))
    poly(d,clasp,(126,65,21,255))
    gradient(canvas,[(16+(x-16)*.91,25.5+(y-25.5)*.77) for x,y in clasp],
             (255,238,153,255),(216,149,47,255))
    d=ImageDraw.Draw(canvas)
    extra=max(0,count-8)
    for i in range(extra):
        x=16+(i-(extra-1)/2)*4.2
        poly(d,[(x,24.3),(x+1.15,25.9),(x,27.1),(x-1.15,25.9)],(135,76,28,255))
        oval(d,x-.2,25.5,.4,.45,(255,243,174,255))
    line(d,[(13.2,5.2),(16,2.3),(18.8,5.2)],(255,251,191,255),.85)
    return canvas


def crest(count, cap):
    # The cap bank has only four reachable frames under current promotion rules.
    if cap and count>=8:
        return capped(count).resize((SIZE,SIZE),Image.Resampling.LANCZOS)
    return normal(count).resize((SIZE,SIZE),Image.Resampling.LANCZOS)


def main():
    atlas=Image.new("RGBA",(SIZE,2*LIMIT*SIZE))
    for cap in (False,True):
        for n in range(1,LIMIT+1):
            atlas.paste(crest(n,cap),(0,(int(cap)*LIMIT+n-1)*SIZE))
    frames=[crest(n,False).tobytes() for n in range(1,12)]+[crest(n,True).tobytes() for n in range(8,12)]
    assert len(set(frames))==15
    atlas.save(OUT,optimize=True)
    print("Flood crest:",atlas.size,OUT.stat().st_size,"bytes")


if __name__=="__main__":
    main()
