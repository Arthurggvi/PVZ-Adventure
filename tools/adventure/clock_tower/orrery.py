"""钟楼天文机构。星图、黄道仪、行星、摆锤、金质报时钟。"""
from math import cos, pi, sin, tau
from random import Random

from forms import (BRASS, BRONZE, GOLD, GOLD_LINE, HOUR, ICE, INK, IRON, IVORY,
                   JADE, LENS, SECONDS, STEEL, WATER, WHITE, AMBER, CROWN,
                   Part, circle, polar)


def sky_map():
    """星盘保留完整的深蓝底。小星为镀金丸，大星带四芒，黄道圈与北极不等心。"""
    p = Part('firmament')
    p.ring(.702,.702,-.058,.033,LENS,n=144)
    p.ring(.64,.033,-.042,.024,BRONZE,.004,144,GOLD)
    for radius in [.255,.417,.537,.584,.688]:
        p.ink(radius,.0024,-.037,GOLD_LINE,128)
    with p.at(.033,.068):
        p.ink(.515,.005,-.036,BRASS,120)
        p.ink(.431,.004,-.0365,BRASS,120)
        for i,a in enumerate(circle(144)):
            with p.at(a=a):
                p.stripe(.499,0,-.035,.033 if i%3==0 else .013,.0027,GOLD)
    rng = Random(60)
    for i in range(452):
        x,y = polar(.67*rng.random()**.5,rng.random()*tau)
        radius = .0018+.0064*rng.random()**4
        with p.at(x,y,-.033):
            if radius>.007:
                star(p,radius*2.61,.36,WHITE)
            else:
                with p.at(a=pi/4):
                    p.stripe(0,0,0,radius,radius,ICE if i%3 else WHITE)
    return p


def star(p, radius, notch, metal):
    """对角四芒。形尖的明暗由折面给出。"""
    for a in circle(4):
        with p.at(a=a):
            p.face([(radius,0.,0.),(0.,radius*notch,0.),(0.,-radius*notch,0.)],metal)


def ecliptic():
    """黄道仪。两道黄铜轨夹着 120 条长短分度和十二颗报时星。"""
    p = Part('ecliptic')
    p.ring(1.013,.019,0.,.021,BRASS,.004,144,GOLD)
    p.ring(.963,.012,0.,.023,BRONZE,.003,144,BRASS)
    for z in [-.011,.011]:
        p.ink(1.011,.004,z,GOLD_LINE,144)
        p.ink(.985,.005,z,AMBER,144)
    for i,a in enumerate(circle(120)):
        with p.at(a=a):
            if i%10==0:
                p.rect(.984,0.,0.,.116,.039,.039,BRONZE,.008,.012,GOLD)
                with p.at(.994,0.,.023):
                    star(p,.051,.343,WHITE)
            else:
                p.stripe(.974,0.,.003,.033 if i%5==0 else .014,.004,GOLD_LINE)
    return p


def globe(name, mat):
    """用经纬法线生成球体。极点不发退化三角形，UV 保存工艺材质而非贴图坐标。"""
    p = Part(name)
    sides = 64
    for j in range(sides//2):
        lo,hi = [tau*k/sides-pi*.5 for k in (j,j+1)]
        for a in circle(sides):
            b = a+tau/sides
            ring = [(cos(u)*cos(v),sin(v),sin(u)*cos(v)) for u,v in [(a,lo),(a,hi),(b,hi),(b,lo)]]
            if not j:
                ring=ring[:3]
            elif j==sides//2-1:
                ring.pop(1)
            p.face(ring,mat,norms=ring)
    return p


def corona():
    """太阳的两圈长短射线，内外焊缝各有独立的计时刻度。"""
    p=Part('corona')
    p.ring(1.1,.125,0.,.116,BRONZE,.027,96,GOLD)
    p.ring(1.14,.027,0.,.061,BRASS,.01,96,GOLD)
    p.ink(1.051,.016,.06,WHITE,112)
    p.ink(1.329,.011,.0,GOLD_LINE,120)
    for i,a in enumerate(circle(48)):
        with p.at(a=a):
            end = 1.808 if i%4==0 else (1.509 if i%2==0 else 1.304)
            p.slab([(1.055,0.),(1.212,-.056),(end,0.),(1.212,.056)],-.016,.06,BRASS,.014,GOLD)
            p.face([(1.089,0.,.016),(1.225,-.013,.016),(end-.076,0.,.016),(1.225,.013,.016)],AMBER)
            if i%4==0:
                with p.at(1.375,0.,.02):
                    p.ring(.053,.053,0.,.047,INK,.007,12,GOLD)
                    p.ink(.027,.027,.026,WHITE,12)
    return p


def bell():
    """报时钟外壁由钟肩、钟腰与喇叭口连续车削，留出真实内腔和钟舌。"""
    p=Part('bell')
    p.turn([(0.,1.309,IRON,.65),(.21,1.309,BRASS,.85),(.33,1.101,BRASS,1.),
            (.464,1.07,BRONZE,.81),(.571,.908,BRASS,.74),(.61,.58,BRASS,.9),
            (.63,.151,BRASS,.67),(.71,-.369,BRASS,.89),(.807,-.596,BRASS,.97),
            (.967,-.774,BRASS,1.),(1.,-.853,GOLD,1.),(1.,-.911,BRASS,.91),
            (.912,-.911,GOLD,.92),(.783,-.689,BRONZE,.57),(.53,-.228,BRONZE,.34),
            (0.,.321,INK,.24)],64)
    for r,z in [(.384,1.128),(.631,.761),(.632,.674),(.676,.07),(.762,-.392),(.806,-.516),(.981,-.794)]:
        p.ring(r,.061,z,.056,BRONZE,.012,56,GOLD)
    p.ring(.64,.04,.426,.254,INK,.016,64,BRASS)
    for angle in circle(24):
        with p.at(a=angle):
            p.rect(.642,0.,.425,.021,.04,.16,GOLD,.006)
            p.rect(.652,0.,.426,.014,.068,.049,AMBER,.002)
    p.bar(0.,0.,.116,0.,0.,-1.21,.079,BRONZE,12)
    p.turn([(0.,-1.29,INK,.8),(.161,-1.257,BRONZE,.85),(.227,-1.118,BRASS,1.),
            (.154,-.967,BRASS,.71),(0.,-.893,BRONZE,.6)],24)
    return p


def astro_parts():
    yield sky_map()
    yield ecliptic()
    yield corona()
    yield bell()
    yield globe('solar', HOUR)
    yield globe('lapis', WATER)
    yield globe('moon', SECONDS)
    yield globe('aurum', CROWN)
