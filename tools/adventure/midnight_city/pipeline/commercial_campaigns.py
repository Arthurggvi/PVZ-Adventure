"""Original commercial art direction for the city. No external brands, no baked glow.
A single packed texture feeds every physical LED, printed box and blade sign.
Project-owned character illustrations are composed as in-world commercial art.
"""
from pathlib import Path
import math,json
import numpy as np
from PIL import Image,ImageDraw,ImageFont,ImageFilter,ImageOps
import neon_district as Neon
from foreground_precincts import CAMPAIGNS as WAYFINDING
ROOT=Path(__file__).resolve().parents[4]
ART=ROOT/"assets/adventure/midnight_city/world3d"
PORTRAITS=ROOT/"assets/adventure/ui/player/portraits"
FONT=Path("C:/Windows/Fonts")
FONTS={"heavy":"impact.ttf","sans":"arialbd.ttf","normal":"segoeui.ttf",
       "light":"segoeuil.ttf","serif":"georgia.ttf","italic":"georgiai.ttf","cjk":"msjhbd.ttc","mono":"bahnschrift.ttf"}
def font(n,face="sans"):
    return ImageFont.truetype(str(FONT/FONTS[face]),max(8,int(n)))
def text(d,x,y,s,size,color,face="sans",anchor=None,maxw=None):
    f=font(size,face)
    if maxw:
        while d.textlength(s,font=f)>maxw and size>8:
            size-=1;f=font(size,face)
    d.text((int(x),int(y)),s,font=f,fill=color,anchor=anchor)
def gradient(size,a,b,axis=.6,spot=None):
    w,h=size; yy,xx=np.mgrid[:h,:w].astype(np.float32)
    u=xx/max(w-1,1);v=yy/max(h-1,1)
    f=np.clip(u*axis+v*(1-axis),0,1)
    if spot is not None:
        sx,sy=spot;f=np.exp(-((u-sx)*1.9)**2-((v-sy)*1.9)**2)
    arr=np.array(a)[None,None,:]+(np.array(b)-np.array(a))[None,None,:]*f[...,None]
    return Image.fromarray(np.uint8(np.clip(arr,0,255)),"RGB")
def paste_alpha(im,art,box,fit="contain"):
    x,y,w,h=map(int,box)
    s=max(w/art.width,h/art.height) if fit=="cover" else min(w/art.width,h/art.height)
    a=art.resize((max(1,int(art.width*s)),max(1,int(art.height*s))),Image.Resampling.LANCZOS)
    im.paste(a,(x+(w-a.width)//2,y+(h-a.height)//2),a if a.mode=="RGBA" else None)
def portrait(key,close=False):
    a=Image.open(PORTRAITS/(key+".png")).convert("RGBA")
    if close:
        # Authored crop per portrait: chest/head instead of tiny full-body face.
        bounds={"tiramisu_flower_crown":(.28,.010,.72,.305),
                "spring_cattail":(.08,.02,.85,.61),
                "sunflower_girl":(.15,.015,.85,.57),
                "rainy_postman_miro":(.12,.02,.82,.58),
                "snow_train_conductor_eve":(.11,.015,.82,.57),
                "midnight_clockmaker_koro":(.23,.05,.87,.59),
                "unemployed_reaper_moi":(.06,.02,.80,.58),
                "deepseek_whale":(.10,.02,.80,.58)}
        b=bounds.get(key,(.12,.02,.88,.60))
        a=a.crop(tuple(int(v*(a.width if i%2==0 else a.height)) for i,v in enumerate(b)))
    else:a=a.crop(a.getbbox())
    return a
def image_object(size,kind,variant=0):
    # High-resolution, shaded packshots. Perspective, specular and typography
    # belong to the art, never to a baked city light effect.
    if kind in Neon.OBJECTS:return Neon.product(size,kind,variant)
    w,h=size
    a=Image.new("RGBA",(w,h));d=ImageDraw.Draw(a)
    def xy(x,y):return (int(x*w),int(y*h))
    def rect(b,fill,r=0,outline=None,width=1):
        b=(*xy(b[0],b[1]),*xy(b[2],b[3]))
        if r:d.rounded_rectangle(b,radius=int(r*min(w,h)),fill=fill,outline=outline,width=width)
        else:d.rectangle(b,fill=fill,outline=outline,width=width)
    def ell(b,fill,outline=None,width=1):d.ellipse((*xy(b[0],b[1]),*xy(b[2],b[3])),fill=fill,outline=outline,width=width)
    def poly(p,fill):d.polygon([xy(x,y) for x,y in p],fill=fill)
    if kind=="can":
        lo,hi=.26,.74;top,bot=.12,.86
        base=[(202,19,43),(16,161,178),(255,161,19)][variant%3]
        for j in range(int(lo*w),int(hi*w)):
            u=(j/w-lo)/(hi-lo); spec=math.exp(-((u-.24)/.12)**2)*.42+math.exp(-((u-.82)/.045)**2)*.33
            light=.52+.48*max(0.0,math.sin(math.pi*u))**.45
            c=tuple(int(min(255,k*light+spec*135)) for k in base)
            d.line((j,int(top*h),j,int(bot*h)),fill=c,width=1)
        ell((lo,top-.035,hi,top+.055),(188,195,198),(72,78,85),max(1,w//150))
        ell((lo+.035,top-.016,hi-.035,top+.033),(84,93,103))
        ell((.46,top-.005,.58,top+.021),(226,231,232))
        ell((lo,bot-.030,hi,bot+.038),(124,130,139))
        rect((lo,bot-.025,hi,bot),(137,144,153))
        poly([(.30,.56),(.70,.33),(.70,.47),(.30,.70)],(248,237,220))
        text(d,.50*w,.42*h,"FIZZ",.135*w,(255,255,255),"heavy","mm")
        text(d,.50*w,.73*h,["RED","ICE","GOLD"][variant%3],.056*w,(255,255,255),"mono","mm")
        for k in range(18):
            x=.31+.37*((k*0.618)%1);y=.22+.56*((k*.417)%1);r=.005+.006*((k*.31)%1)
            ell((x-r,y-r*1.4,x+r,y+r*1.4),(255,255,255,95))
    elif kind=="perfume":
        rect((.36,.12,.64,.27),(32,28,37),.02)
        for k in range(11):rect((.37+k*.022,.14,.38+k*.022,.25),(86+k*7,78+k*7,82+k*5))
        rect((.23,.265,.77,.89),(202,149,132),.07,outline=(247,223,204),width=max(2,w//100))
        rect((.26,.30,.74,.85),(128,44,69),.055)
        for j in range(int(.28*w),int(.72*w)):
            u=(j/w-.28)/.44;light=math.exp(-((u-.15)/.17)**2)*.6+math.exp(-((u-.85)/.08)**2)*.38
            d.line((j,int(.32*h),j,int(.83*h)),fill=(int(121+115*light),int(37+129*light),int(65+108*light)),width=1)
        rect((.32,.47,.68,.70),(240,225,211),.01)
        text(d,.50*w,.54*h,"VELVET",.062*w,(62,20,36),"serif","mm")
        text(d,.50*w,.64*h,"EAU DE NUIT",.038*w,(62,20,36),"normal","mm")
    elif kind=="phone":
        poly([(.28,.1),(.68,.055),(.75,.09),(.75,.88),(.32,.93),(.25,.89)],(112,128,139))
        rect((.25,.1,.70,.91),(17,22,33),.025,outline=(228,239,243),width=max(2,w//100))
        screen=gradient((max(2,int(.41*w)),max(2,int(.76*h))),(11,22,49),(29,222,220),spot=(.85,.45))
        a.paste(screen,xy(.27,.125))
        for i in range(7):
            rr=.07+i*.04;ell((.48-rr,.49-rr*.65,.48+rr,.49+rr*.65),None,(126,245,244),max(1,w//270))
        rect((.42,.15,.55,.17),(6,12,17),.01)
        text(d,.48*w,.78*h,"NOVA",.075*w,(245,255,255),"light","mm")
    elif kind=="watch":
        rect((.40,.025,.60,.96),(40,37,41),.04)
        for y in np.linspace(.08,.91,20):rect((.41,y,.59,y+.016),(94,84,77),.006)
        for i in range(24):
            r=.26-i*.003;v=int(130+90*math.sin((i+4)*.36))
            ell((.5-r,.5-r*.82,.5+r,.5+r*.82),(v,int(v*.73),int(v*.48)))
        ell((.29,.328,.71,.672),(13,16,24))
        for i in range(12):
            t=i*math.pi/6
            d.line((xy(.5+.167*math.sin(t),.5-.137*math.cos(t)),xy(.5+.188*math.sin(t),.5-.156*math.cos(t))),fill=(250,226,172),width=max(1,w//110))
        for t,r in ((-1,.11),(1.1,.16)):
            d.line((xy(.5,.5),xy(.5+math.sin(t)*r,.5-math.cos(t)*r*.82)),fill=(250,224,185),width=max(2,w//95))
        ell((.489,.49,.511,.51),(245,213,146))
    elif kind=="ramen":
        ell((.06,.36,.94,.95),(56,21,16));ell((.10,.31,.90,.89),(205,55,24))
        ell((.08,.18,.92,.71),(239,229,211));ell((.12,.21,.88,.65),(165,86,34))
        for i in range(52):
            t=i*2.399;rad=.31*math.sqrt((i+.5)/52);cx=.5+rad*math.cos(t);cy=.43+rad*.59*math.sin(t)
            d.arc((*xy(cx-.085,cy-.034),*xy(cx+.085,cy+.034)),0,330,fill=(245,191+i%4*10,91),width=max(2,w//130))
        for x,y in ((.32,.31),(.47,.52),(.65,.29)):
            ell((x-.075,y-.05,x+.075,y+.05),(244,236,215));ell((x-.034,y-.024,x+.034,y+.024),(255,163,32))
        for k in range(18):
            x=.27+(k*.618%1)*.46;y=.32+(k*.732%1)*.23
            rect((x,y,x+.015,y+.018),(39,135,54))
        poly([(.63,.26),(.95,.0),(.962,.015),(.65,.28)],(153,57,29))
        poly([(.59,.28),(.88,0),(.891,.014),(.61,.29)],(211,115,55))
    elif kind=="burger":
        ell((.13,.57,.87,.87),(147,66,26));ell((.15,.55,.85,.80),(238,154,64))
        for k in range(9):ell((.11+k*.085,.49+math.sin(k)*.018,.24+k*.085,.62+math.sin(k)*.018),(48,132+k%3*25,36))
        rect((.16,.43,.84,.56),(78,31,22),.035)
        poly([(.16,.43),(.84,.43),(.73,.54),(.53,.48),(.38,.55),(.22,.47)],(254,177,31))
        ell((.13,.19,.87,.52),(223,124,39));ell((.18,.17,.82,.46),(247,171,76))
        for i in range(30):
            x=.28+.44*((i*.618)%1);y=.23+.14*((i*.732)%1)
            ell((x,y,x+.012,y+.009),(255,232,179))
    elif kind=="headphone":
        d.arc((*xy(.19,.10),*xy(.81,.78)),180,360,fill=(219,225,231),width=max(5,int(w*.08)))
        d.arc((*xy(.24,.15),*xy(.76,.73)),180,360,fill=(53,60,86),width=max(4,int(w*.045)))
        for x in (.23,.77):
            rect((x-.13,.43,x+.13,.80),(18,23,42),.075,outline=(121,152,202),width=max(2,w//120))
            rect((x-.105,.47,x+.105,.76),(54,63,95),.065)
            ell((x-.057,.54,x+.057,.66),(121,235,239))
    elif kind=="train":
        # Three-quarter electric intercity nose, original illustration.
        poly([(.16,.75),(.22,.31),(.48,.13),(.82,.20),(.92,.53),(.88,.81)],(168,198,219))
        poly([(.25,.35),(.49,.18),(.79,.24),(.87,.49),(.28,.48)],(18,38,62))
        poly([(.16,.60),(.92,.51),(.90,.64),(.17,.72)],(230,44,87))
        poly([(.19,.76),(.87,.72),(.85,.82),(.23,.86)],(62,75,90))
        for x in (.29,.72):ell((x,.62,x+.10,.70),(251,250,201))
    elif kind=="game":
        # Arcade joystick and buttons on colored cabinet.
        poly([(.10,.69),(.27,.36),(.82,.36),(.93,.69),(.83,.88),(.16,.88)],(44,30,86))
        poly([(.10,.69),(.27,.36),(.82,.36),(.93,.69)],(114,87,202))
        rect((.31,.26,.35,.60),(202,208,223),.01);ell((.23,.17,.43,.36),(248,72,118))
        for x,y,c in ((.57,.52,(251,222,76)),(.72,.50,(59,242,193)),(.65,.62,(250,77,137)),(.79,.60,(72,203,255))):
            ell((x-.063,y-.035,x+.063,y+.055),(25,20,55));ell((x-.060,y-.055,x+.060,y+.035),c)
    return a

# name: visual family, primary headline, second line, product/portrait,
# (base color, highlight color, ink), animation frames. Deliberately mix
# premium, discount, food, public transit, entertainment and service typography.
CAMPAIGNS={
"velvet":("portrait","VELVET","FEEL SOMETHING","tiramisu_flower_crown",((21,12,29),(198,64,115),(255,232,227)),3),
"eternal":("portrait","ETERNAL","YOU, FOREVER","tiramisu_flower_crown",((24,16,21),(185,146,114),(255,241,216)),3),
"cattail":("idol","CATTAIL","LIVE TONIGHT!","spring_cattail",((193,20,90),(255,148,190),(255,250,230)),3),
"sunny":("idol","SUNNY!","MAKE THE NIGHT GOLD","sunflower_girl",((217,102,9),(255,219,49),(38,27,24)),3),
"moi":("idol","MOI","AFTER THE LAST TRAIN","unemployed_reaper_moi",((24,12,58),(121,50,207),(251,230,255)),3),
"miro":("portrait","MIRO POST","ANYWHERE. ANYTIME.","rainy_postman_miro",((21,70,105),(112,198,231),(246,251,255)),2),
"eve":("portrait","EVE EXPRESS","LAST TRAIN  02:40","snow_train_conductor_eve",((17,44,69),(151,222,235),(255,253,225)),3),
"koro":("portrait","KORO & CO.","TIME IS EVERYTHING","midnight_clockmaker_koro",((17,14,15),(137,88,47),(248,228,181)),2),
"whale":("idol","BLUE HOUR","THE SEA IN YOUR HAND","deepseek_whale",((15,45,143),(28,163,227),(241,249,255)),3),
"fizz":("pack","FIZZ!","OPEN THE NIGHT","can",((128,2,19),(249,40,53),(255,244,214)),3),
"ice":("pack","ICE FIZZ","ZERO / LIMITS","can",((8,83,129),(37,223,234),(246,255,255)),3),
"noodles":("food","夜食","HOT RAMEN  24H","ramen",((150,25,13),(244,91,31),(255,240,200)),2),
"burger":("food","STACK","LATE NIGHT COMBO","burger",((252,192,37),(255,91,22),(60,22,14)),2),
"nova":("pack","NOVA X","A BETTER TOMORROW","phone",((14,30,60),(50,191,212),(245,252,255)),3),
"aurum2":("luxury","AURUM","OWN THE HOURS","watch",((8,9,13),(77,48,25),(252,224,163)),2),
"perfume":("luxury","VELVET","EAU DE NUIT","perfume",((40,8,39),(182,51,99),(255,231,216)),3),
"sonic":("pack","SONIC","HEAR THE CITY","headphone",((21,16,65),(80,68,205),(250,235,255)),3),
"metro":("pack","N / LINE","THE CITY NEVER STOPS","train",((7,43,64),(22,139,167),(240,250,239)),3),
"play":("pack","PLAY!","GAME FLOOR  8F","game",((34,16,88),(184,41,198),(252,246,99)),3),
"credits":("sale","0%","24 MONTHS / CREDIT","",((14,44,103),(40,112,216),(255,254,242)),1),
"sale":("sale","70%","MIDNIGHT SALE","",((250,217,19),(255,165,18),(32,18,16)),2),
"mart":("sign","24 MART","OPEN ALL NIGHT","",((8,92,71),(18,174,105),(255,248,202)),1),
"hotel":("sign","AUREL","ROOMS / SKY LOUNGE","",((15,18,34),(109,80,48),(245,220,160)),1),
"karaoke":("sign","KARAOKE","歌 / 6F","",((123,7,70),(232,41,153),(255,241,233)),1),
"cinema":("sign","CINEMA","NOW SHOWING","",((19,32,74),(82,77,158),(253,239,200)),1),
"club":("sign","NOCTURNE","23:00  /  B2","",((37,6,26),(211,31,83),(255,222,229)),1),
"pharmacy":("sign","+ PHARMACY","薬 / 24 HOURS","",((5,91,89),(29,184,169),(232,255,246)),1),
"taxi":("sign","NIGHT TAXI","RIDE / 5 MIN","",((245,188,18),(255,219,74),(27,27,29)),1),
"foodcourt":("sign","食堂","FOOD COURT / 3F","",((128,18,12),(209,44,19),(255,237,197)),1),
"district":("sign","MIDNIGHT","CENTRAL / EAST","",((19,40,65),(30,105,142),(234,248,253)),1),
"arcade":("sign","GAME","ゲーム / 4F","",((53,14,98),(174,42,199),(255,244,99)),1),
"bank":("sign","PRISM","PRIVATE BANKING","",((18,24,45),(36,72,109),(228,236,252)),1),
}
CAMPAIGNS.update(Neon.CAMPAIGNS)
CAMPAIGNS.update(WAYFINDING)
RATIOS={"wide":(440,176),"landscape":(352,198),"portrait":(198,344),"blade":(96,266),"strip":(352,88),"square":(224,224)}
def style_frame(key,shape,frame):
    typ,title,sub,obj,palette,n=CAMPAIGNS[key];bg,hi,ink=palette
    w,h=RATIOS[shape];portrait_mode=h>w*1.1;strip=h<w*.38
    im=gradient((w,h),bg,hi,spot=(.74 if not portrait_mode else .52,.47))
    d=ImageDraw.Draw(im);margin=max(8,int(min(w,h)*.055))
    if key in WAYFINDING:
        # Metro signage uses its own functional graphic hierarchy: route
        # badge, arrow, destination and platform. No generic ad wordmark.
        d.rectangle((0,0,w,h),fill=bg)
        d.rectangle((3,3,w-4,h-4),outline=hi,width=max(1,min(w,h)//32))
        if portrait_mode:
            badge=int(w*.64)
            d.rounded_rectangle((int(w*.18),int(h*.08),int(w*.82),int(h*.08)+badge),radius=badge//5,fill=hi)
            text(d,w*.5,h*.08+badge*.5,title,badge*.53,ink,"sans","mm",badge*.90)
            for i,line in enumerate(sub.split(" / ")):
                text(d,w*.5,h*.44+i*h*.085,line,h*.054,ink,"sans","mm",w*.88)
            d.line((int(w*.19),int(h*.65),int(w*.81),int(h*.65)),fill=hi,width=2)
            # Clear directional chevron and night service emblem.
            d.line([(int(w*.30),int(h*.76)),(int(w*.69),int(h*.76)),(int(w*.56),int(h*.70))],fill=ink,width=max(2,w//18),joint="curve")
            d.line([(int(w*.69),int(h*.76)),(int(w*.56),int(h*.82))],fill=ink,width=max(2,w//18))
            text(d,w*.5,h*.93,"MIDNIGHT TRANSIT",h*.030,ink,"mono","mm",w*.92)
        else:
            badge=int(h*.72)
            d.rounded_rectangle((margin,int(h*.14),margin+badge,int(h*.14)+badge),radius=badge//6,fill=hi)
            text(d,margin+badge*.5,h*.5,title,badge*.42,ink,"sans","mm",badge*.9)
            xx=margin+badge+int(h*.17)
            text(d,xx,h*.15,sub.split(" / ")[0],h*.34,ink,"sans",maxw=w-xx-h*.65)
            text(d,xx,h*.66,sub.split(" / ")[-1],h*.17,ink,"mono",maxw=w-xx-h*.66)
            d.line([(int(w-h*.54),int(h*.50)),(int(w-h*.19),int(h*.50)),(int(w-h*.34),int(h*.34))],fill=ink,width=max(2,int(h*.045)),joint="curve")
            d.line([(int(w-h*.19),int(h*.50)),(int(w-h*.34),int(h*.66))],fill=ink,width=max(2,int(h*.045)))
        return im
    if typ in ("portrait","idol"):
        # Editorial/Idol imagery is original project art, not generated
        # geometric stand-ins. The crop changes between advertising shots.
        if portrait_mode:
            art=portrait(obj,close=(frame!=2 or typ=="portrait"))
            art_h=int(h*.76);art_w=int(w*1.12)
            paste_alpha(im,art,(-int(w*.06),int(h*.01),art_w,art_h),"cover" if typ=="portrait" else "contain")
            fade=Image.new("RGBA",(w,int(h*.28)),(0,0,0,0))
            a=np.zeros((fade.height,w,4),np.uint8);a[:,:,:3]=bg;a[:,:,3]=np.uint8(np.linspace(5,247,fade.height))[:,None]
            im.paste(Image.fromarray(a,"RGBA"),(0,h-fade.height),Image.fromarray(a,"RGBA"))
            d=ImageDraw.Draw(im)
            text(d,w*.50,h*.78,title,h*.087,ink,"serif" if typ=="portrait" else "heavy","mm",w*.94)
            text(d,w*.50,h*.90,sub if frame%3!=1 else "TONIGHT / 2097",h*.033,ink,"normal","mm",w*.94)
        else:
            art=portrait(obj,close=typ=="portrait" or frame==1)
            paste_alpha(im,art,(int(w*.46),-int(h*.18),int(w*.57),int(h*1.22)),"cover" if typ=="portrait" else "contain")
            a=np.zeros((h,int(w*.59),4),np.uint8);a[:,:,:3]=bg;a[:,:,3]=np.uint8(np.linspace(250,0,a.shape[1]))[None,:]
            overlay=Image.fromarray(a,"RGBA");im.paste(overlay,(0,0),overlay);d=ImageDraw.Draw(im)
            text(d,margin,h*.13,["NEW CAMPAIGN","MIDNIGHT EXCLUSIVE","CITY / 2097"][frame%3],h*.073,ink,"light",maxw=w*.49)
            text(d,margin,h*.35,title,h*.26,ink,"serif" if typ=="portrait" else "heavy",maxw=w*.54)
            text(d,margin,h*.69,sub if frame!=2 else "ONLY TONIGHT.",h*.075,ink,"sans",maxw=w*.49)
        if typ=="idol":
            d.rectangle((0,0,w-1,h-1),outline=ink,width=max(1,h//90))
    elif typ in ("pack","food","luxury"):
        var=1 if key=="ice" else 0
        art=image_object((max(256,w),max(256,h*2)),obj,var)
        if portrait_mode:
            paste_alpha(im,art,(int(-w*.10),int(h*.20),int(w*1.20),int(h*.64)),"contain")
            d=ImageDraw.Draw(im)
            text(d,w*.50,h*.11,title,h*.116,ink,"cjk" if key=="noodles" else ("heavy" if typ!="luxury" else "serif"),"mm",w*.92)
            text(d,w*.50,h*.90,sub if frame!=2 else "AVAILABLE NOW",h*.041,ink,"mono","mm",w*.92)
        else:
            # Deliberate asymmetry. Big recognizable product, not vector logos.
            if typ=="food":d.polygon([(int(w*.46),0),(w,0),(w,h),(int(w*.31),h)],fill=hi)
            paste_alpha(im,art,(int(w*.46),-int(h*.10),int(w*.57),int(h*1.18)),"contain")
            d=ImageDraw.Draw(im)
            text(d,margin,h*.09,"NEW / 2097" if frame==1 else ("OPEN 24H" if typ=="food" else "MIDNIGHT EDITION"),h*.075,ink,"mono",maxw=w*.44)
            text(d,margin,h*.29,title,h*.28,ink,"cjk" if key=="noodles" else ("serif" if typ=="luxury" else "heavy"),maxw=w*.55)
            text(d,margin,h*.67,sub if frame!=2 else "AVAILABLE NOW",h*.082,ink,"sans",maxw=w*.51)
            if typ=="food" or key in ("fizz","ice"):
                text(d,margin,h*.86,"$ 4.90" if typ=="food" else "TRY IT.",h*.088,ink,"heavy",maxw=w*.44)
    elif typ=="sale":
        d.polygon([(0,int(h*.20)),(w,int(h*.03)),(w,int(h*.67)),(0,int(h*.85))],fill=hi)
        text(d,w*.50,h*.43,title,h*.45 if not portrait_mode else h*.26,ink,"heavy","mm",w*.94)
        text(d,w*.50,h*.78,sub if frame==0 else "ENDS AT 02:00",h*.12,ink,"heavy","mm",w*.94)
        if not portrait_mode:text(d,w*.93,h*.10,"NOW",h*.075,ink,"mono","rm")
    else:
        # Physical retail fascia/vertical blades: bold legible wordmarks.
        if portrait_mode:
            if shape=="blade" and len(title.replace(" ",""))<=10 and title.isascii():
                letters=title.replace(" ","")
                step=(h*.77)/len(letters);fs=min(w*.78,step*.98)
                for i,c in enumerate(letters):text(d,w*.5,h*.08+(i+.5)*step,c,fs,ink,"heavy","mm")
            else:
                for i,word in enumerate(title.split()):
                    text(d,w*.5,h*(.32+i*.17),word,h*.16,ink,"cjk" if not word.isascii() else "heavy","mm",w*.90)
            text(d,w*.5,h*.92,sub,h*.035,ink,"cjk" if not sub.isascii() else "mono","mm",w*.92)
        else:
            text(d,margin,h*.10,title,h*.53,ink,"cjk" if not title.isascii() else "heavy",maxw=w*.94)
            text(d,margin,h*.72,sub,h*.15,ink,"cjk" if not sub.isascii() else "mono",maxw=w*.94)
        d.rectangle((3,3,w-4,h-4),outline=ink,width=max(1,min(w,h)//100))
    if key in Neon.CAMPAIGNS and shape not in ("strip","blade"):
        d=ImageDraw.Draw(im)
        # Fine metadata and serial band, contained inside the native advertisement.
        if typ=="pack":
            line_color=tuple(int(v*.55+40) for v in ink)
            yy=int(h*.91)
            d.line((int(w*.05),yy,int(w*.94),yy),fill=line_color,width=max(1,h//160))
            text(d,w*.06,h*.95,"2097 / "+str(frame+1).zfill(2)+"  |  NEON",h*.033,ink,"mono","lm",w*.85)
        if key=="neon_credit" and portrait_mode:
            text(d,w*.5,h*.94,"PAY LATER",h*.042,ink,"mono","mm",w*.9)
    return im

def build_atlas(uses):
    """Only generate requested (campaign, native ratio) variants; multiple
    media units use a single atlas and sample frame rectangles with gutters."""
    tiles=[]
    for key,shape in sorted(set(uses)):
        count=CAMPAIGNS[key][-1] if shape not in ("blade","strip") else 1
        for frame in range(count):
            im=style_frame(key,shape,frame)
            tiles.append((key,shape,frame,im))
    # MaxRects pack without rotations. Native aspect and image direction
    # remain invariant; use the smallest power-of-two texture that fits.
    pad=8;W=4096
    def pack(H):
        free=[(0,0,W,H)];out=[]
        for key,shape,frame,im in sorted(tiles,key=lambda q:(-q[3].width*q[3].height,-max(q[3].size),q[0],q[1],q[2])):
            a,b=im.size;tw,th=a+2*pad,b+2*pad
            candidates=[(min(fw-tw,fh-th),max(fw-tw,fh-th),fy,fx) for fx,fy,fw,fh in free if fw>=tw and fh>=th]
            if not candidates:return None
            _,_,y,x=min(candidates)
            out.append((key,shape,frame,im,x+pad,y+pad))
            split=[]
            for fx,fy,fw,fh in free:
                if x>=fx+fw or x+tw<=fx or y>=fy+fh or y+th<=fy:
                    split.append((fx,fy,fw,fh));continue
                if x>fx:split.append((fx,fy,x-fx,fh))
                if x+tw<fx+fw:split.append((x+tw,fy,fx+fw-x-tw,fh))
                if y>fy:split.append((fx,fy,fw,y-fy))
                if y+th<fy+fh:split.append((fx,y+th,fw,fy+fh-y-th))
            free=[]
            for f in sorted(set(split),key=lambda f:-f[2]*f[3]):
                fx,fy,fw,fh=f
                if not any(ax<=fx and ay<=fy and ax+aw>=fx+fw and ay+ah>=fy+fh for ax,ay,aw,ah in free):
                    free.append(f)
        return out
    H=2048;placements=pack(H)
    if placements is None:H=4096;placements=pack(H)
    if placements is None:raise ValueError("commercial atlas exceeds 4096 squared")
    atlas=Image.new("RGB",(W,H),(8,8,12));records={}
    for key,shape,frame,im,x,y in placements:
        a,b=im.size;atlas.paste(im,(x,y))
        # Pad with edge texels to avoid bleeding at mip transitions.
        arr=np.pad(np.asarray(im),((pad,pad),(pad,pad),(0,0)),mode="edge")
        atlas.paste(Image.fromarray(arr),(x-pad,y-pad))
        rgb=np.asarray(im.resize((32,24)),np.float32)/255.
        mean=np.mean(rgb**2.2,axis=(0,1))
        item=dict(uv=[(x+.5)/W,(y+.5)/H,(a-1)/W,(b-1)/H],rgb=mean.round(6).tolist())
        records.setdefault(key+"|"+shape,[]).append((frame,item))
    atlas.save(ART/"commercial_atlas.webp",quality=93,method=5)
    records={k:[v for _,v in sorted(values)] for k,values in records.items()}
    print("COMMERCIAL_ATLAS",W,H,"campaign variants",len(records),"frames",len(tiles),flush=True)
    return records
if __name__=="__main__":
    # Standalone review of authored campaign set, not runtime data.
    build_atlas([(k,"landscape") for k in CAMPAIGNS])
