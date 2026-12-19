"""降临之门。以同一模数加工十二时门、十三分外环、二十四齿从动轮及水平的钟廊。"""
from math import cos, sin, atan2, hypot, pi, tau
from jewels import Part, circle, jewel, pipe, SHALE, STEEL, INK, COPPER, GOLD, LIGHT, BONE, STAR, ENAMEL, HEAVEN


def crown(p,r,teeth,z):
    """每齿两段肩台。主动轮节圆十二米，从动轮二米，二者模数均为 1/6。"""
    for a in circle(teeth):
        with p.at(a=a):
            outline=[(r-.217,-.162),(r-.018,-.138),(r+.147,-.091),(r+.147,.091),
                     (r-.018,.138),(r-.217,.162)]
            p.slab(outline,z-.25,.5,STEEL,.022,LIGHT)


def letter(p,glyphs,spacing=.133):
    """凸起的罗马时标。局部 Y 沿表盘径向，所有笔画都与刻圈有实际的遮挡。"""
    sizes={'X':.762,'V':.768,'I':.341}
    x=-(sum(sizes[c] for c in glyphs)+spacing*(len(glyphs)-1))*.5
    for mark in glyphs:
        width=sizes[mark]
        x+=width*.5
        strokes={'I':[(.0,.0)],'V':[(.0,-.346),(.0,.346)],'X':[(-.353,.353),(.353,-.353)]}
        for i,(a,b) in enumerate(strokes[mark]):
            with p.at(x+(a+b)*.5,.0,.0,atan2(a-b,1.123)):
                p.rect(.0,.0,.0,.113 if i else .179,hypot(1.142,b-a),.171,GOLD,.023,.009,BONE)
            for k,ox in enumerate((a,b)):
                p.rect(x+ox,-.556 if k==0 else .556,.018,.357,.071,.171,LIGHT,.014)
        x+=width*.5+spacing


def gate():
    p=Part('epoch')
    p.ring(11.661,.363,-.019,.498,SHALE,.057,144,COPPER)
    p.ring(11.721,.146,.269,.137,GOLD,.028,144,LIGHT)
    p.ring(11.436,.049,.214,.111,LIGHT,.019,144)
    p.ring(11.199,.334,.017,.377,ENAMEL,.038,120,GOLD)
    p.ring(10.982,.061,.216,.103,GOLD,.016,120)
    p.ring(10.159,1.531,-.146,.233,INK,.042,120,COPPER)
    p.ring(9.427,.136,.037,.582,COPPER,.028,144,LIGHT)
    p.ring(9.212,.184,.0,.357,STEEL,.059,144,GOLD)
    p.ring(9.053,.072,.08,.216,LIGHT,.013,144)
    crown(p,12.,144,.0)
    for i,a in enumerate(circle(120,pi*.5)):
        with p.at(a=a):
            if i%10:
                p.rect(11.219,.0,.241,.249 if i%2 else .391,.073 if i%2 else .094,.073,
                       GOLD if i%2 else LIGHT)
            else:
                p.slab([(10.946,.0),(11.204,-.097),(11.439,.0),(11.204,.097)],.236,.128,GOLD,.024,LIGHT)
    for i,g in enumerate(("XII","I","II","III","IV","V","VI","VII","VIII","IX","X","XI")):
        with p.at(a=pi*.5-i*pi/6.):
            with p.at(10.208,.0,.017,-pi*.5):
                letter(p,g)
            with p.at(a=pi/12.):
                p.rect(10.162,.0,.05,1.541,.079,.164,COPPER,.021)
                p.slab([(9.814,.0),(10.138,-.151),(10.477,.0),(10.138,.151)],.133,.142,GOLD,.028,LIGHT)
                jewel(p,10.138,.0,.283,.073,STAR,n=6)
            for s in (-1.,1.):
                p.bar(9.423,s*.393,-.233,8.654,s*.016,-.223,.056,GOLD,6)
            p.slab([(8.431,.0),(9.278,-.167),(9.288,.167)],-.22,.226,STEEL,.021,GOLD)
    return p


def pinion():
    p=Part('sun_drive')
    crown(p,2.,24,.0)
    p.ring(1.695,.299,.0,.594,SHALE,.042,48,LIGHT)
    p.ring(1.701,.049,.326,.091,GOLD,.014,48)
    p.ring(1.471,.099,.0,.253,COPPER,.023,48,GOLD)
    p.ring(.514,.357,.0,1.032,STEEL,.068,32,COPPER)
    p.ring(.493,.218,.518,.163,GOLD,.047,32,LIGHT)
    for a in circle(6):
        with p.at(a=a):
            p.slab([(.53,-.241),(1.613,-.091),(1.613,.091),(.53,.241)],-.134,.268,SHALE,.043,COPPER)
            p.rect(1.036,.0,.133,.787,.054,.083,GOLD)
    p.bolts(.493,6,.612,.069,HEAVEN)
    return p


def arcades():
    """双重肋拱。窗孔镂空，远处的平行机械和天光能透过来。"""
    p=Part('archivolt')
    p.ring(14.354,.293,-2.05,.382,STEEL,.052,156,GOLD)
    p.ring(14.787,.148,-2.123,.281,COPPER,.04,156,LIGHT)
    p.ring(16.613,.314,-2.417,.547,SHALE,.071,104,GOLD)
    p.ring(17.071,.096,-2.123,.287,GOLD,.015,104,LIGHT)
    p.ring(18.891,.757,-1.789,1.039,STEEL,.088,104,COPPER)
    for a in circle(13,pi*.5):
        with p.at(a=a):
            p.rect(15.174,.0,-2.117,6.313,.413,.658,STEEL,.062,.163,GOLD)
            p.rect(15.512,.0,-1.361,3.879,.173,.124,LIGHT,.031)
            p.slab([(11.411,.0),(13.886,-.423),(15.273,.0),(13.886,.423)],-1.331,.268,COPPER,.071,LIGHT)
            with p.at(14.,.0,-.313):
                p.ring(.622,.164,-.531,.343,SHALE,.045,20,GOLD)
                p.bar(.0,.0,-1.522,.0,.0,.897,.315,STEEL,12,True)
                jewel(p,.0,.0,.894,.237,GOLD,n=10)
            with p.at(a=pi/13.):
                with p.at(13.683,.0,-1.864):
                    p.ring(1.273,.126,.0,.214,COPPER,.026,24,LIGHT)
                    p.ring(.887,.072,.0,.152,GOLD,.019,24)
                    for r in circle(5):
                        with p.at(.492*cos(r),.492*sin(r)):
                            p.ring(.317,.058,.0,.138,STEEL,.009,12,GOLD)
                for s in (-1.,1.):
                    line=[(16.582,3.673*s,-2.174),(15.113,2.791*s,-2.07),(13.328,1.576*s,-1.943),
                          (12.221,.711*s,-1.687),(11.997,.0,-1.381)]
                    pipe(p,line,.111,STEEL,7)
                    pipe(p,[(x+.114,y,z+.089) for x,y,z in line],.042,LIGHT,5)
                    p.bar(15.43,.21*s,-2.317,16.711,2.924*s,-3.197,.079,GOLD,6)
    return p


def colonnade():
    """成对的纵向结构连接相邻两圈。在镜头边缘形成连续的消失线。"""
    p=Part('bay')
    for a in circle(13,pi*.5):
        with p.at(a=a):
            for side in (-1.,1.):
                p.rect(17.523,side*.713,.0,.386,.439,16.317,STEEL,.056,.111,COPPER)
                p.bar(17.23,side*.69,-8.,17.23,side*.69,8.,.058,GOLD,6)
                p.bar(17.193,side*.79,-7.733,16.636,side*3.479,.0,.108,COPPER,7)
                p.bar(16.636,side*3.479,.0,17.193,side*.79,7.733,.108,COPPER,7)
            for z in (-6.914,-6.482,6.192):
                p.rect(17.471,.0,z,.761,2.016,.283,SHALE,.044,.11,LIGHT)
            p.rect(19.74,.0,.0,.329,4.635,15.91,SHALE,.067,.134,STEEL)
            p.rect(17.831,.0,-.436,1.265,.232,13.312,SHALE,.046,.135,GOLD)
            for z in (-5.,-1.,3.):
                p.rect(17.172,.0,z,.162,.391,3.37,INK,.012,.045)
                p.rect(17.046,.0,z,.058,.137,2.947,STAR)
    return p


def pointer():
    """从外圈探向空心的秒针，指尖落在中央光孔之外。"""
    p=Part('extremity')
    p.slab([(3.071,.0),(7.338,-.136),(10.573,-.219),(11.971,.0),(10.573,.219),(7.338,.136)],
           -.064,.134,HEAVEN,.029,LIGHT)
    p.slab([(3.816,.0),(9.82,-.039),(11.41,.0),(9.82,.039)],.067,.063,STAR)
    p.slab([(5.343,.0),(6.822,-.212),(7.654,.0),(6.822,.212)],.064,.111,GOLD,.031,LIGHT)
    with p.at(10.623,.0,.099):
        p.ring(.347,.132,.0,.146,COPPER,.032,24,LIGHT)
    return p


def sleeve(p,r,z,count,metal,phase=0.):
    """门闸的同模数短齿，节距为 2π·4.86 / (78+39)。"""
    for a in circle(count,phase):
        with p.at(a=a):
            p.slab([(r-.16,-.074),(r-.019,-.061),(r+.081,-.032),
                    (r+.081,.032),(r-.019,.061),(r-.16,.074)],z,.384,metal,.013,LIGHT)


def turnstile():
    """十二点的止动横梁。升降台经过它时，背后的擒纵臂才允许第三枚 I 翻出。"""
    p=Part('night_lintel')
    p.rect(.0,.0,-.371,20.7,8.17,.733,INK,.126,.354,STEEL)
    p.rect(.0,.0,-.053,19.385,7.681,.221,SHALE,.071,.369,COPPER)
    for index in range(-7,8):
        with p.at(index*1.266,.0):
            p.rect(.0,.0,.068,1.243,7.02,.157,INK,.067,.127,STEEL)
            p.rect(.0,.0,.137,1.014,6.57,.061,ENAMEL,.027,.218,COPPER)
            for k in (-1,1):
                p.rect(k*.366,.0,.155,.059,5.849,.062,GOLD,.016,.028)
    for side in (-1,1):
        for z,y,w,h,d,mat in [(0.,3.827,20.41,.284,.389,GOLD),(.233,3.824,20.374,.088,.151,LIGHT),
                              (.224,3.573,20.161,.117,.097,COPPER),(.014,4.041,20.391,.156,.416,STEEL)]:
            p.rect(.0,side*y,z,w,h,d,mat,.031,.041,LIGHT)
        with p.at(side*4.86,.0):
            p.ring(1.139,1.139,.185,.147,INK,.031,64,GOLD)
            p.ring(.836,.113,.267,.241,COPPER,.035,48,LIGHT)
            p.ring(.331,.331,.607,.948,STEEL,.063,32,LIGHT)
            p.ring(.279,.279,1.084,.167,GOLD,.051,12,LIGHT)
            jewel(p,.0,.0,1.175,.163,HEAVEN,n=12)
            for i in range(2):
                k=-1 if i else 1
                p.slab([(-1.411,k*2.744),(-.092,k*1.999),(1.273,k*2.744),(.034,k*3.298)]
                       [::k],.372,.235,STEEL,.061,GOLD)
                jewel(p,.0,k*2.744,.493,.199,STAR,n=10)
                for j in range(2):
                    with p.at(2.419*side,k*1.843,.372,k*pi*.5):
                        p.rect(.0,.0,.0,2.836,.618,.464,STEEL,.09,.106,COPPER)
                        p.rect(.0,.0,.235,2.489,.233,.096,GOLD,.027,.108,LIGHT)
        for i in range(19):
            with p.at((i-9)*1.041,side*3.871,.34):
                p.ring(.114,.114,.0,.156,STEEL,.024,8,LIGHT)
                p.ring(.062,.062,.087,.049,GOLD,.011,6)
    # 固定于主轴的青黑色珐琅表面，锁舌和分钟刻度沿外圈固定。
    p.ring(2.454,2.454,.343,.467,STEEL,.051,112,LIGHT)
    p.ring(2.326,2.326,.552,.457,INK,.037,112,COPPER)
    p.ring(2.301,.102,.795,.146,GOLD,.029,112,LIGHT)
    p.ring(2.137,.024,.789,.067,LIGHT,.009,112)
    for i,a in enumerate(circle(60,pi*.5)):
        with p.at(a=a):
            if i%5:
                p.rect(2.021,.0,.815,.141,.027,.068,GOLD,.006)
            else:
                p.slab([(1.716,.0),(1.959,-.09),(2.082,.0),(1.959,.09)],.819,.081,LIGHT,.017,GOLD)
                if i%15==0:
                    jewel(p,1.968,.0,.869,.061,STAR,n=8)
    for side in (-1,1):
        with p.at(.0,side*1.243,.817,pi*.5*(side-1)):
            for j in range(5):
                w=.87 if j==2 else (.638 if j in (1,3) else .461)
                with p.at((j-2)*.218,.012):
                    p.slab([(-.061,.0),(.0,-w*.38),(.061,.0),(.0,w*.391)],.0,.076,STEEL,.014,GOLD)
        p.rect(.0,side*.926,.8,3.071,.077,.107,COPPER,.023,.027,LIGHT)
    yield p

    p=Part('night_drive')
    # 78 齿的大轮和 39 齿的两枚从轮以 2:1 反向闭合。主轴中心和铭文不随动。
    p.ring(3.116,.633,.463,.47,STEEL,.071,156,COPPER)
    p.ring(3.089,.063,.72,.097,GOLD,.016,156,LIGHT)
    p.ring(2.647,.093,.72,.098,LIGHT,.017,156,GOLD)
    p.ring(2.494,.039,.582,.327,COPPER,.014,156,GOLD)
    sleeve(p,3.24,.463,78,GOLD,pi/78.)
    for i,a in enumerate(circle(78,pi*.5)):
        with p.at(a=a):
            if i%6==0:
                jewel(p,2.828,.0,.762,.134,HEAVEN,n=8)
            else:
                p.slab([(2.703,.0),(2.829,-.037),(3.003,.0),(2.829,.037)],.726,.097,GOLD,.012,LIGHT)
    yield p

    p=Part('night_follower')
    p.ring(1.523,.258,.463,.418,COPPER,.039,78,GOLD)
    p.ring(1.463,.044,.701,.097,LIGHT,.011,78)
    sleeve(p,1.62,.463,39,STEEL)
    p.ring(.513,.163,.543,.617,COPPER,.036,39,LIGHT)
    p.ring(.462,.061,.864,.076,GOLD,.021,39,LIGHT)
    for i,a in enumerate(circle(13)):
        with p.at(a=a):
            p.slab([(.393,-.042),(1.311,-.159),(1.363,.139),(.523,.073)],.439,.314,STEEL,.044,GOLD)
            p.rect(.947,.0,.621,.634,.054,.079,GOLD,.011)
            p.bar(.761,-.276,.217,1.242,.483,.339,.084,COPPER,5)
    p.bolts(1.366,13,.693,.071,GOLD)
    yield p

    # 与门轮共用的同一套罗马字模。末枚 I 在独立辊上翻转，抬起时才正对机舱。
    p=Part('night_twelve')
    letter(p,"XII",.214)
    yield p
    p=Part('night_extra')
    p.rect(.0,.0,.0,.422,1.157,.271,INK,.018,.046,STEEL)
    with p.at(z=.157):
        letter(p,'I')
    yield p


def hall_parts():
    for item in (gate, pinion, arcades, colonnade, pointer):
        yield item()
    yield from turnstile()
