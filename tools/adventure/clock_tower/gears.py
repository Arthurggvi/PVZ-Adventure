"""钟楼主轮、万年盘与擒纵机构。传动级的节圆半径以 1 米为单位。"""
from forms import *


def rim(p, teeth, inside=.79, t=.134, fine=True, face=BRASS):
    """20 度压力角的渐开线近似。背部封口，齿根和齿顶有不同的接触色。"""
    m = 2. / teeth
    root, tip = 1. - 1.23*m, 1. + .94*m
    base = cos(pi/9)
    # 分度圆两侧各略留齿隙。
    def side(r):
        u = sqrt(max(0., (r/base)**2 - 1))
        return .234*tau/teeth + (tan(pi/9)-pi/9) - (u-atan(u))
    shape = []
    for a in circle(teeth):
        shape.extend([(root,a-side(root)-.085*m),(root+.08*m,a-side(root))])
        if fine:
            shape.append((1.,a-side(1.)))
        shape.extend([(tip,a-side(tip)),(tip,a+side(tip))])
        if fine:
            shape.append((1.,a+side(1.)))
        shape.extend([(root+.08*m,a+side(root)),(root,a+side(root)+.085*m)])
    outline = [polar(r,a) for r,a in shape]
    inset = bevel_path(outline, min(.105*m,.007)) if fine else outline
    hole = [polar(inside,a) for _,a in shape]
    z, back = t*.5, -t*.5
    flank = z - (.1*m if fine else 0.)
    for j, (r,a) in enumerate(shape):
        i = j-1
        x,y = outline[i],outline[j]
        prev,cur = inset[i],inset[j]
        oa,ob = hole[i],hole[j]
        s0,s1 = 1. if shape[i][0] >= 1. else .65, 1. if r>=1. else .65
        p.face([(*x,back),(*y,back),(*y,flank),(*x,flank)],face,(s0*.56,s1*.56,s1,s0))
        if fine:
            p.face([(*x,flank),(*y,flank),(*cur,z),(*prev,z)],GOLD if face==BRASS else STEEL)
        p.face([(*prev,z),(*cur,z),(*ob,z),(*oa,z)],face,(s0,s1,.57,.57))
        p.face([(*ob,back),(*y,back),(*x,back),(*oa,back)],BRONZE if face==BRASS else IRON,.63)
        p.face([(*ob,back),(*oa,back),(*oa,z),(*ob,z)],face,.65)


def wheel(teeth, spokes, finish, detail=True):
    """主传动轮的外圈、减重风窗、嵌线、分段刻度和联轴器。"""
    p = Part('wheel_%d' % teeth)
    brass = finish==BRASS
    light = GOLD if brass else STEEL
    support = BRONZE if brass else INK
    r = .79 if teeth>=24 else .73
    rim(p,teeth,r,.15,detail,finish)
    seg = max(32,teeth*2)
    p.ring(r+.078,.116,.0,.178,support,.012,seg,finish)
    p.ring(r+.073,.021,.092,.012,light,.003,seg,full=False)
    p.ring(r-.012,.022,.091,.014,finish,.004,seg,light,False)
    p.ink(r+.059,.014,.091,BLACK,seg)
    p.ink(r+.004,.004,.092,GOLD_LINE,seg)
    for a in circle(spokes):
        with p.at(a=a):
            # 两支叉臂在齿圈下分开，内侧沿翼缘钉铆。
            for sign in [-1,1]:
                with p.at(.35,0.,a=sign*.245):
                    p.slab([(-.22,-.065),(.49,-.034),(.49,.034),(-.22,.065)],0,.088,finish,.012,light)
                    if detail:
                        p.slab([(-.11,-.030),(.424,-.014),(.424,.014),(-.11,.030)],.0445,.002,support)
                        p.stripe(.186,0.,.046,.41,.006,light)
                    with p.at(.385,0.,.052):
                        p.ring(.046,.046,0,.026,support,n=10)
                        p.ring(.024,.024,.019,.017,GOLD,n=6,full=False)
            p.rect(.326,0,.002,.134,.135,.121,finish,.01,.025,light)
            p.rect(.335,0,.065,.073,.078,.016,support,.004,.015)
            p.rect(.335,0,.074,.031,.031,.008,GOLD_LINE if brass else ICE,cut=.01)
            if detail:
                with p.at(r+.026,0.,.098):
                    p.ring(.035,.035,0,.016,BRONZE,n=12,full=False)
                    p.ring(.021,.021,.011,.018,light,.004,n=8,full=False)
                    p.stripe(0.,0.,.021,.026,.005,IRON)
                p.ink(r+.034,.009,.09,AMBER if brass else ICE,9,.072,tau/spokes*.54)
    if detail:
        for i,a in enumerate(circle(teeth*2)):
            with p.at(a=a):
                p.stripe(.90,0,.076,.047 if i%4==0 else .021,.009 if i%4==0 else .005,IVORY if i%4==0 else BRONZE)
        p.bolts(r+.015,spokes*4,.09,.0104,GOLD,pi/(4*spokes))
    p.ring(.282,.156,.0,.184,support,.017,seg,finish)
    p.ring(.243,.059,.097,.033,finish,.009,seg,light)
    p.ring(.172,.07,.103,.095,IRON,.011,32,finish)
    p.ring(.145,.036,.151,.036,light,.009,32)
    p.bolts(.216,spokes,.124,.018,STEEL,slot=detail)
    p.ring(.112,.112,.127,.124,INK,.012,24,BRASS)
    p.ink(.096,.010,.19,ICE if brass else AMBER,32)
    p.ring(.069,.069,.191,.018,GOLD,.005,16)
    return p


def dial_marks(p,r,ink,small=False):
    """罗马字按每个时标的切线排版；四点用传统钟面的 IIII。"""
    numbers = ('XII','I','II','III','IIII','V','VI','VII','VIII','IX','X','XI')
    for h,label in enumerate(numbers):
        with p.at(a=-h*tau/12):
            widths = [.031 if k=='I' else .061 for k in label]
            pos = -sum(widths)*.5
            for w,k in zip(widths,label):
                with p.at(pos+w/2,r):
                    for direction in ([0] if k=='I' else [-1,1]):
                        x = (.0105*direction if k=='V' else 0)
                        slope = (-direction*(.185 if k=='V' else .355))
                        with p.at(x,0.,a=slope):
                            p.stripe(0.,0.,0.,.010 if direction==1 else .015,.116,ink)
                            if not small:
                                p.stripe(.0039,0.,.0003,.001,.112,BRASS)
                    for sign in [-1,1]:
                        p.stripe(0.,sign*.058,0.,w*.91 if k!='V' or sign>0 else .019,.005,ink)
                pos += w
            p.stripe(0.,r+.094,0.,.016,.036,ink)
            with p.at(0., r-.095,a=pi/4):
                p.stripe(0.,0.,0.,.013,.013,ink)


def dial():
    """透光珐琅钟面，镂空的星历环、十二扇花窗和中心小秒盘。"""
    p = Part('dial')
    p.ring(1.036,.095,-.02,.080,BRONZE,.009,144,GOLD)
    p.ring(1.002,.326,-.036,.036,DIAL,.004,144)
    p.ring(.96,.016,.002,.032,BRASS,.003,144,GOLD)
    p.ink(.932,.004,.0,BRONZE,144)
    p.ink(.746,.003,.0,BRONZE,144)
    p.ring(.724,.038,.01,.046,BRASS,.008,144,GOLD)
    p.ring(.673,.019,.002,.026,IRON,.004,120,BRASS)
    p.ink(.986,.005,.024,WHITE,144)
    p.ink(.708,.004,.034,WHITE,144)
    p.ink(.609,.004,.002,GOLD_LINE,120)
    p.ink(.479,.003,-.002,GOLD,112)
    p.ring(1.058,.026,-.034,.095,BRASS,.006,144,GOLD)
    p.ink(1.049,.004,.015,AMBER,144)
    p.bolts(1.023,60,.024,.007,GOLD)
    for i,a in enumerate(circle(240)):
        with p.at(a=a):
            p.stripe(.982,0.,.024,.026 if i%5==0 else .012,.0035 if i%5==0 else .0018,WHITE if i%5==0 else GOLD)
            if i%4==0:
                p.stripe(.752,0.,.003,.023,.003,BRONZE)
                p.stripe(.628,0.,.003,.031,.003,GOLD_LINE)
            if i%20==0:
                with p.at(.505,0.,-.013):
                    p.ink(.177,.009,.0,BRASS,40)
                    p.ink(.161,.003,.0,GOLD_LINE,40)
                p.rect(.402,0.,-.019,.56,.018,.04,INK,.004,trim=BRASS)
                p.stripe(.412,0.,.002,.525,.004,GOLD_LINE)
                p.slab([(.491,0),(.592,-.026),(.655,0),(.592,.026)],.02,.023,GOLD,.004)
    dial_marks(p,.836,INK)
    p.ring(.33,.079,-.014,.072,BRONZE,.012,96,GOLD)
    p.ring(.288,.023,.02,.022,BRASS,.006,80,GOLD)
    p.ink(.316,.005,.024,AMBER,88)
    p.bolts(.305,24,.025,.009,GOLD)
    p.ring(.142,.142,.019,.1,IRON,.013,48,BRASS)
    p.ring(.093,.093,.068,.041,GOLD,.011,44)
    return p


def hand(fine=False):
    p = Part('second' if fine else 'hand')
    w = .008 if fine else .025
    p.rect(0.,.243,0.,w,1.078,.014,ROSE if fine else BLACK,.003,trim=GOLD)
    if not fine:
        for sign in [-1,1]:
            with p.at(0.,.454,a=sign*.043):
                p.rect(sign*.026,0.,0.,.012,.481,.018,BRASS,.003,trim=GOLD)
        p.slab([(-.017,.584),(.0,.55),(.017,.584),(.042,.695),(.0,.861),(-.042,.695)],0.,.03,INK,.007,GOLD)
        p.stripe(0.,.716,.016,.007,.145,AMBER)
    else:
        p.stripe(0.,.821,.009,.009,.178,ROSE)
        with p.at(0.,.877,.012):
            p.ring(.041,.011,.0,.011,GOLD,.002,24)
            p.ink(.016,.016,.006,ROSE,20)
    with p.at(0.,-.246):
        p.ring(.046 if fine else .074,.014,.002,.019,BRASS,.003,32,GOLD)
    p.ring(.058,.058,0,.042,BRONZE,.008,32,GOLD)
    p.ring(.029,.029,.02,.021,GOLD,.007,24)
    return p


def gear_parts():
    yield wheel(72,12,BRASS)
    yield wheel(48,8,STEEL)
    yield wheel(32,8,BRASS)
    yield wheel(24,6,STEEL,False)
    yield wheel(16,4,BRASS,False)
    yield dial()
    yield hand()
    yield hand(True)
