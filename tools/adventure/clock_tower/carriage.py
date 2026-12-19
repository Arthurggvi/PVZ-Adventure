"""升降台。石板嵌在铸铜滑床里，滚轮、护脚和两向齿条都属于同一个刚体。"""
from gears import *


def tile(kind):
    """每块石座是升降桥的一节。两边各留出一对升降架能穿过的纵槽。"""
    p = Part('tile_'+str(kind))
    # 刚性深腹箱梁。切边过渡到四只叉口，深色的收底露出实际高度。
    p.rect(0,0,-.58,1.634,1.568,.228,INK,.036,.172,BRONZE)
    p.rect(0,0,-.34,1.71,1.642,.408,IRON,.057,.113,BRASS)
    p.rect(0,0,-.178,1.784,1.729,.117,BRONZE,.021,.103,BRASS)
    p.rect(0,0,-.097,1.754,1.71,.095,INK,.019,.067,STEEL)
    p.rect(0,0,-.031,1.787,1.734,.159,BRASS,.029,.058,GOLD)
    p.rect(0,0,.026,1.731,1.68,.071,TILE if not kind else TILE_B,.015,.057,SLATE,False)
    # 顺两轴排列榫槽。成对丝杆在接缝两侧贴着吊耳升高，檐下嵌入成排陶瓷隔片。
    for j,a in enumerate(circle(4)):
        outward = .854 if j%2==0 else .82
        with p.at(a=a):
            p.rect(outward,0.,-.392,.051,1.392,.274,BRONZE,.024,.021,GOLD)
            p.rect(outward+.027,0.,-.388,.034,1.257,.212,INK,.015,.014,STEEL)
            for sign in (-1,1):
                p.rect(outward+.043,.46*sign,-.386,.025,.094,.313,BRASS,.008,.005)
                p.rect(outward+.051,0.,-.398+sign*.072,.018,.815,.019,BRASS)
                p.rect(outward-.038,sign*.7,-.422,.129,.138,.427,STEEL,.026,.032,BRASS)
                p.rect(outward+.012,sign*.703,-.468,.056,.099,.107,GOLD,.014,.023)
                p.rect(outward-.024,sign*.566,-.201,.113,.31,.118,BRONZE,.014,.022,BRASS)
                p.rect(outward-.009,sign*.574,-.176,.105,.112,.118,GOLD,.016)
            p.rect(outward+.044,0.,-.398,.022,.617,.076,35,.008)
            # 内外层嵌条在接缝处成对对接，连成完整的导轨。
            p.stripe(.818,.0,.0624,.011,1.48,BRONZE)
            p.stripe(.798,.0,.0627,.008,1.51,RUNE)
            p.stripe(.77,.0,.063,.027,.17,BRASS)
            with p.at(.777,.737,.0635,a=.7854):
                p.rect(0,0,.001,.109,.105,.022,BRONZE,.005,.024,BRASS)
                p.ring(.035,.035,.011,.018,GOLD,.004,6,full=False)
                p.stripe(0,0,.021,.056,.008,INK)
    p.ring(.474,.191,-.691,.079,STEEL,.009,20,BRASS)
    return p


def beam():
    p = Part('gantry')
    p.rect(0,0,-2.346,22,1.34,.652,INK,.087,.22,trim=STEEL)
    for i in range(18):
        x = (i-8.5)*1.163
        p.rect(x,0.,-2.04,1.114,1.38,.268,BRONZE,.048,.113,BRASS)
        with p.at(x,0,-1.981,a=pi*.25*(-1)**i):
            p.rect(0,0,0,.231,1.577,.411,STEEL,.034)
    for sign in [-1,1]:
        p.bar(-10.88,.856*sign,-2.077,10.88,.856*sign,-2.077,.123,BRASS,10)
        p.bar(-10.88,.986*sign,-2.192,10.88,.986*sign,-2.192,.035,ICE,6)
    return p


def shuttle():
    """七条接驳履带。铸铁槽边留出驱动轮，黄铜镶面只在托盘的切换端收口。"""
    p = Part('shuttle')
    p.rect(0.,0.,-.764,4.614,12.44,.973,IRON,.147,.371,BRONZE)
    p.rect(0.,0.,-.308,4.67,12.511,.294,BRONZE,.059,.244,BRASS)
    for i in range(7):
        y=(i-3)*1.77
        with p.at(y=y):
            p.rect(.0,.0,-.154,4.572,1.746,.234,INK,.034,.128,STEEL)
            p.rect(.269,.0,-.018,3.942,1.516,.119,SAND,.031,.116,STEEL)
            for side in (-1,1):
                p.rect(.0,.826*side,-.071,4.619,.098,.189,STEEL,.026,.034,BRASS)
                p.stripe(.0,.817*side,.026,4.49,.014,GOLD)
                for j in range(3):
                    x=j*1.483-1.381
                    p.rect(x,.818*side,.009,.583,.133,.074,BRONZE,.021,.026,BRASS)
                    p.stripe(x,.811*side,.051,.348,.027,BRASS)
                    for offset in (-.21,.21):
                        with p.at(x+offset,.817*side,.051):
                            p.ring(.03,.029,.0,.022,GOLD,.004,6)
            p.rect(-1.981,.0,-.216,.599,1.668,.412,STEEL,.072,.117,BRONZE)
            for yoke in (-.658,.658):
                p.rect(-1.929,yoke,.0,.744,.214,.289,BRONZE,.032,.047,BRASS)
                with p.at(-1.954,yoke,.151):
                    p.ring(.065,.064,.0,.046,GOLD,.007,8)
    return p


def roller():
    """沿进攻线走的包铁辊。轴心位于局部正 Z，旋转方向与履带线速度一致。"""
    p=Part('roller')
    p.turn([(.0,-.661,INK,.59),(.147,-.661,STEEL,.73),(.147,-.546,BRASS,.87),
            (.253,-.516,GOLD,.941),(.276,-.464,BRONZE,.83),(.269,-.393,BRASS,.89),
            (.226,-.373,STEEL,1.),(.226,.37,STEEL,1.),(.273,.385,BRASS,.93),
            (.278,.455,IRON,.83),(.253,.521,GOLD,.98),(.147,.527,STEEL,.893),
            (.147,.699,BRASS,.796),(.0,.699,INK,.67)],16)
    for a in circle(8):
        with p.at(a=a):
            p.rect(.224,.0,.0,.027,.049,.742,BRONZE,.007)
            p.rect(.243,.0,.0,.013,.023,.278,BRASS,.004)
    return p


def splice():
    """接合相邻两石座的成对锁榫。亮面比石面稍低，长度沿局部 X。"""
    p=Part('splice')
    for x in (-1,1):
        p.rect(.104*x,.0,-.063,.179,.188,.131,BRONZE,.019,.036,BRASS)
        p.rect(.148*x,.0,.007,.058,.129,.036,STEEL,.007,.017,GOLD)
    p.rect(.0,.0,-.011,.311,.106,.077,BRASS,.014,.027,GOLD)
    p.stripe(.0,.0,.03,.164,.047,35)
    return p


def feeder():
    """实战接驳侧的履带凹槽。七个模组在原生进攻线外向井壁延伸，最远一排也延伸到画幅之外。"""
    p = Part('feeder')
    p.rect(0.,0.,-.59,5.83,2.044,.99,INK,.101,.177,BRONZE)
    p.rect(0.,0.,-.104,5.863,2.04,.156,BRONZE,.057,.07,BRASS)
    p.rect(0.,0.,-.05,5.809,1.918,.112,BLACK,.028,.074,STEEL)
    p.rect(0.,0.,.009,5.793,1.58,.029,SAND,.013,.044,INK)
    for side in [-1.,1.]:
        p.rect(.0,side*.919,-.041,5.795,.116,.181,IRON,.034,.053,BRASS)
        p.stripe(.0,side*.918,.054,5.723,.027,BRONZE)
        for i in range(4):
            x=-2.33+i*1.468
            p.rect(x,side*.884,.049,.613,.132,.053,BRONZE,.017,.032,BRASS)
            p.stripe(x,side*.882,.077,.293,.061,AMBER)
    return p


# 拨针环的圆心和压座旋转销由同一跨的尺寸确定。两止点的弦恰等于钟楼的一列。
SELECT_RADIUS = 1.482
SELECT_HALF = 2.588 / 2.
SELECT_HEIGHT = sqrt(SELECT_RADIUS**2 - SELECT_HALF**2)
SELECT_ANGLE = atan2(SELECT_HALF, SELECT_HEIGHT)


def rack_stops(p):
    """跨在秒轮上方的弧形刻度桥。两枚有色珐琅座留在架上，针环沿弧槽套住其中一枚。"""
    # 机座从侧缘抱紧窗桥。底缘高过秒针，正面不封死下面镂空的擒纵轮。
    for sign in (-1, 1):
        with p.at(sign*1.451,.577):
            p.ring(.286,.286,.561,.765,BRONZE,.062,20,BRASS)
            for z in (.352,.791):
                p.ring(.311,.074,z,.08,STEEL,.023,20,GOLD)
    a = pi/2.-SELECT_ANGLE
    p.turn([(1.276,.807,BRONZE,.42),(1.691,.807,BRONZE,.48),(1.691,.927,BRONZE,.76),
            (1.645,.974,GOLD,1.14),(1.309,.974,INK,.81),(1.276,.943,BRASS,.87),
            (1.276,.807,BRONZE,.6)],48,a,SELECT_ANGLE*2.)
    for radius in (1.318,1.637):
        p.ink(radius,.027,.977,GOLD,40,a,SELECT_ANGLE*2.)
    # 每步刻线横向等距，弧上不等距，读数直接对应滑靴的直线位置。
    for n in range(-9,10):
        x = n*SELECT_HALF/14.
        y = sqrt(SELECT_RADIUS**2-x*x)
        with p.at(x,y,.982,atan2(y,x)):
            p.stripe(.0,.0,.0,.226 if n%7==0 else .108,.046 if n%7==0 else .027,IVORY if n%7==0 else BRASS)
    for sign in (-1,1):
        with p.at(sign*SELECT_HALF,SELECT_HEIGHT):
            glass = 42 if sign<0 else 43
            p.ring(.488,.488,.845,.253,BRONZE,.056,32,GOLD)
            p.ring(.404,.385,.974,.052,BLACK,.017,32,STEEL)
            p.ink(.321,.049,1.005,glass,32)
            p.ink(.267,.267,1.008,INK,32)
            # 左止点为 II 轨，右止点为 V 轨，驻车时仍能从针环的窗口看见刻字。
            for edge in (-1,1):
                with p.at(edge*(.092 if sign<0 else .081),.0,1.016,.0 if sign<0 else -edge*.412):
                    p.stripe(.0,.0,.0,.063,.399 if sign<0 else .414,glass)
                    p.stripe(.0,.18,.002,.126,.041,glass)
                    if sign<0:
                        p.stripe(.0,-.179,.002,.126,.041,glass)


def selector():
    """黄铜叉杆、滴形配重和包住轨号的活动读数环。主销从中心轮穿出，拨动时露出后面的扇形标尺。"""
    p=Part('selector')
    p.ring(.154,.154,.896,.391,STEEL,.025,24,BRASS)
    p.ring(.286,.286,1.065,.163,BRONZE,.049,32,GOLD)
    p.ring(.186,.186,1.147,.052,INK,.021,24,BRASS)
    p.ring(.114,.114,1.185,.071,44,.019,10,BRASS)
    p.ring(.049,.049,1.229,.022,IVORY,.006,12)
    # 外叉下方是中空的，摆动不遮挡盘心内同轴的秒针。
    for sign in (-1,1):
        with p.at(sign*.146,.656,1.093,-sign*.074):
            p.rect(.0,.0,.0,.129,1.088,.113,BRASS,.028,.04,GOLD)
            p.stripe(.0,.0,.06,.044,.786,44)
        with p.at(sign*.187,.964,1.159):
            p.ring(.068,.068,.0,.056,STEEL,.014,8,GOLD)
    p.ink(.641,.048,1.142,BRASS,12,pi/2.-.248,.496)
    with p.at(y=SELECT_RADIUS):
        p.ring(.438,.139,1.092,.134,BRASS,.031,40,GOLD)
        p.ink(.402,.061,1.162,44,40)
        for k in (-1,1):
            with p.at(a=k*pi*.5):
                p.slab([(-.093,.409),(.093,.409),(.0,.552)],1.092,.086,GOLD,.019,IVORY)
    p.rect(.0,-.382,1.053,.17,.697,.117,BRASS,.022,.065,GOLD)
    with p.at(y=-.659):
        p.ring(.269,.269,1.069,.169,BRONZE,.04,24,GOLD)
        p.ring(.199,.194,1.153,.053,INK,.022,20,BRASS)
        p.ring(.121,.121,1.193,.092,BRASS,.033,8,GOLD)
        p.stripe(0.,.0,1.242,.139,.034,BLACK)
    return p


def regulator():
    """主控端的小型摆轮和上下对称的液压罩。"""
    p = Part('regulator')
    p.rect(0,0,-.973,2.94,12.568,1.24,INK,.206,.513,BRONZE)
    p.rect(0,0,-.414,2.785,12.365,.55,BRONZE,.089,.45,GOLD)
    p.rect(0,0,-.16,2.648,12.272,.244,IRON,.077,.387,STEEL)
    p.rect(.996,0,-.026,.114,11.533,.139,BRASS,.024)
    for i in range(7):
        p.rect(1.274,(i-3)*1.77,.012,.069,1.49,.092,ICE,.014)
    for sign in [-1,1]:
        y = sign*4.119
        p.rect(-.219,y,.011,1.929,3.63,.428,BLACK,.069,.215,BRASS)
        for i in range(4):
            x = -.822+i*.396
            p.bar(x,y-1.484,.275,x,y+1.484,.275,.172,STEEL,12,True)
            if i%2==0:
                p.bar(x,y-1.319,.417,x,y+1.319,.417,.05,ICE,8)
        for k in [-1.,-.68,.68,1.]:
            p.rect(-.22,y+1.496*k,.265,1.941,.223,.635,BRONZE,.041,.04,GOLD)
            for x in [-1.021,.566]:
                with p.at(x,y+1.496*k,.596):
                    p.ring(.067,.067,0,.039,STEEL,n=6,full=False)
        with p.at(-.19,sign*1.984,.104):
            p.ring(.377,.377,0.,.355,BRONZE,.05,24,BRASS)
            p.ring(.266,.266,.207,.118,GOLD,.023,24)
            p.ring(.185,.185,.272,.066,GEM,.024,8)
    p.ring(1.684,1.684,.126,.425,BRONZE,.121,72,GOLD)
    p.ring(1.51,1.51,.362,.123,INK,.038,72,STEEL)
    p.ring(1.395,.078,.423,.07,BRASS,.017,72,GOLD)
    p.ink(1.264,.036,.426,44,72)
    rack_stops(p)
    p.bolts(1.536,16,.365,.061,GOLD,slot=True)
    for a in circle(60):
        with p.at(a=a):
            p.stripe(1.165,0.,.426,.11,.015,IVORY)
    return p


def lantern():
    p = Part('lamp')
    p.ring(.317,.317,.016,.286,BRONZE,.039,16,GOLD)
    p.ring(.232,.232,.278,.368,STEEL,.029,16,BRASS)
    p.ring(.215,.215,.606,.355,WHITE,.033,12)
    for a in circle(4):
        with p.at(a=a):
            p.rect(.21,0,.619,.049,.057,.42,BRONZE)
    p.ring(.244,.244,.806,.116,BRASS,.027,20,GOLD)
    p.ring(.122,.122,.884,.085,INK,.025,12,BRASS)
    return p


def housing():
    """横跨七跨的前机匣与吊链支座。"""
    p=Part('fascia')
    p.rect(.58,0.,-.34,24.826,1.03,.61,BRONZE,.066,.245,BRASS)
    p.rect(.58,-.028,-.038,24.467,.873,.229,IRON,.043,.263,STEEL)
    for y in [-.456,.449]:
        p.bar(-11.62,y,.072,12.831,y,.072,.066,BRASS,8,True)
        p.stripe(.6,y*.81,.088,23.7,.027,GOLD_LINE)
    for j in range(-5,6):
        x = j*2.065
        p.rect(x,0.,.113,1.891,.69,.111,BLACK,.047,.166,BRONZE)
        for sign in [-1.,1.]:
            p.rect(x,.222*sign,.155,1.51,.041,.059,BRASS,.012)
            p.rect(x,sign*.126,.152,1.294,.044,.061,STEEL,.012)
            with p.at(x+sign*.87,0.,.088,a=.447*sign):
                p.rect(0.,0.,0.,.179,1.065,.291,BRONZE,.031,.041,GOLD)
        p.stripe(x,0.,.182,1.122,.072,ICE)
    for sign in [-1,1]:
        for x in [3.1,9.35]:
            with p.at(sign*x,0.,.161):
                p.ring(.904,.904,-.03,.211,IRON,.072,28,BRASS)
                p.ring(.782,.067,.084,.098,GOLD,.017,28)
                p.ring(.716,.716,.055,.081,BLACK,n=24,full=False)
    p.rect(-1.294,.049,.174,5.997,1.142,.29,INK,.069,.268,BRASS)
    for x in (0.,-2.588):
        with p.at(x,.046,.312):
            p.ring(.468,.066,.0,.148,BRONZE,.017,24,BRASS)
            p.ring(.397,.384,.0,.124,STEEL,.017,24,GOLD)
            p.ink(.294,.037,.076,ROSE,24)
            p.ring(.192,.189,.099,.122,INK,.014,8,BRASS)
            p.bolts(.423,8,.07,.032,BRASS)
    return p


def yoke():
    """索道的铆接承重耳、配重短臂和藏在外壳后的承力轴。"""
    p=Part('yoke')
    p.rect(0.,-.298,-.318,1.812,4.093,1.338,IRON,.156,.428,BRONZE)
    p.rect(0.,-.443,.302,1.689,3.732,.23,BRONZE,.091,.414,GOLD)
    p.ring(1.178,1.178,.197,.532,INK,.102,36,BRASS)
    p.ring(1.073,.088,.468,.144,BRASS,.014,36,GOLD)
    p.ink(.958,.031,.471,ICE,40)
    for sign in [-1,1]:
        p.rect(.502*sign,-1.363,.486,.243,2.105,.385,STEEL,.026,.036,BRASS)
        with p.at(.511*sign,-2.177,.697):
            p.ring(.123,.123,0,.096,GOLD,.025,n=8,full=False)
            p.stripe(0.,0.,.05,.158,.023,IRON)
    p.rect(0.,-1.491,.456,.534,1.268,.236,INK,.048,.12,BRASS)
    for i in range(4):
        p.stripe(0.,-1.246-i*.19,.578,.261,.075,AMBER)
    p.rect(0.,1.438,.01,2.115,.312,1.788,BRONZE,.081,.093,GOLD)
    p.rect(0.,1.699,.01,1.455,.296,1.428,STEEL,.082,.109,BRASS)
    p.rect(0.,1.917,.01,1.031,.173,1.185,BRONZE,.066,trim=BRASS)
    return p


def drive():
    """双排销轴链。长度 4.8 米，模型闭合后沿 Y 循环推进。"""
    p=Part('drive')
    for i in range(8):
        y=(i-3.5)*.6
        for side in (-1,1):
            p.rect(side*.206,y,0.,.132,.573,.288,BRONZE,.047,.045,BRASS)
            p.rect(side*.206,y,.144,.056,.291,.063,GOLD,.017)
        p.bar(-.303,y-.299,0.,.303,y-.299,0.,.087,STEEL,8,True)
        p.rect(0.,y,0.,.305,.451,.134,INK)
    return p


def pinion():
    p=Part('pinion')
    rim(p,24,.682,.24,True,BRONZE)
    p.ring(.721,.721,.0,.271,INK,.055,44,BRASS)
    for a in circle(6):
        with p.at(a=a):
            p.rect(.463,0.,.151,.515,.128,.118,BRASS,.026,.025,GOLD)
    p.ring(.355,.355,.143,.293,STEEL,.054,20,BRASS)
    p.ring(.241,.241,.288,.068,BRASS,.02,16,GOLD)
    p.ring(.153,.153,.32,.073,ICE,.02,12)
    return p


def gauge():
    p=Part('meter')
    p.ring(1.,1.,.0,.311,BRONZE,.077,72,GOLD)
    p.ring(.941,.041,.166,.027,BRASS,.009,64,GOLD)
    p.ring(.905,.905,.158,.059,INK,.017,64,STEEL)
    p.ink(.774,.012,.197,GOLD_LINE,64)
    p.ink(.608,.011,.199,ICE,64)
    p.ink(.344,.022,.199,BRASS,52)
    for i,a in enumerate(circle(60)):
        with p.at(a=a):
            p.stripe(.825,0.,.2,.112 if i%5==0 else .057,.027 if i%5==0 else .015,AMBER if i%5==0 else IVORY)
            if i%5==0:
                p.rect(.664,0.,.193,.061,.045,.03,BRASS)
    p.bolts(.966,12,.164,.022,GOLD)
    return p


def signal_case():
    """装在入场侧卷扬机前的双扇信号箱。开口内保留一整面搪瓷透光字盘。"""
    p = Part('signal_case')
    p.rect(0.,0.,-.33,5.91,1.642,.871,IRON,.088,.272,BRASS)
    p.rect(0.,0.,.067,5.857,1.534,.297,BRONZE,.059,.212,GOLD)
    p.rect(0.,0.,.191,5.628,1.427,.112,INK,.026,.16,STEEL)
    p.rect(0.,0.,.252,4.305,1.259,.077,BRASS,.016,.088,GOLD)
    p.rect(0.,0.,.281,4.221,1.148,.065,41,.013,.065,BRONZE)
    for side in (-1,1):
        with p.at(x=side*2.478,z=.264):
            # 两端各自一只牛眼灯。灯罩的中心透红，边缘由钢丝圈锁住。
            p.ring(.387,.387,.011,.241,BRONZE,.043,24,GOLD)
            p.ring(.328,.328,.12,.111,BLACK,.02,28,BRASS)
            p.ring(.258,.043,.191,.104,BRASS,.017,32,GOLD)
            p.turn([(.209,.193,40,.57),(.201,.251,40,.84),(.171,.298,40,1.),(.087,.331,40,1.),(.0,.339,40,1.)],28)
            p.bolts(.293,8,.174,.022,STEEL)
            for s in (-1,1):
                with p.at(0.,s*.529,.065):
                    p.ring(.096,.093,0.,.089,BRASS,.017,10,GOLD)
                    p.stripe(0.,0.,.048,.126,.023,INK)
        p.bar(-2.342,.581*side,.47,2.342,.581*side,.47,.071,STEEL,12,True)
        for x in (-2.127,-1.484,-.801,.0,.801,1.484,2.127):
            p.bar(x-.083,.581*side,.47,x+.083,.581*side,.47,.096,BRASS,12,True)
        p.rect(.0,.748*side,.181,4.44,.087,.115,BRONZE,.024,.029,GOLD)
        p.rect(2.329*side,.0,-.738,.484,2.291,.47,BRONZE,.069,.138,BRASS)
    return p


def signal_leaf():
    """半扇百叶的上缘绕长销向外折。下半扇绕屏幕法线旋转半周装配。"""
    p = Part('signal_leaf')
    p.rect(0.,-.289,0.,4.186,.558,.112,BRONZE,.029,.039,BRASS)
    p.rect(0.,-.313,.058,4.093,.436,.053,INK,.014,.036,STEEL)
    p.stripe(.0,-.515,.087,4.017,.024,BRASS)
    # 七根箭羽和两片半轮。合起后中心刻线落在相对的另一扇上。
    for side in (-1,1):
        for n in range(3):
            with p.at(side*(.826+.423*n),-.323,.092,a=side*.82):
                p.rect(.0,.0,.0,.339,.053,.022,BRASS,.008,.017,GOLD)
        p.stripe(side*1.955,-.336,.09,.063,.198,BRASS)
    for r,w,m in ((.372,.044,BRASS),(.279,.016,GOLD),(.155,.046,STEEL)):
        with p.at(y=-.571):
            p.ink(r,w,.104,m,32,.028,pi-.056)
    with p.at(y=-.571):
        for i in range(7):
            with p.at(a=(i+.5)*pi/7.):
                p.stripe(.212,0.,.109,.122 if i==3 else .071,.027,GOLD)
    return p


def deck_parts():
    yield signal_case()
    yield signal_leaf()
    yield housing()
    yield yoke()
    yield drive()
    yield pinion()
    yield gauge()
    yield tile(0)
    yield tile(1)
    yield beam()
    yield regulator()
    yield selector()
    yield roller()
    yield splice()
    yield feeder()
    yield shuttle()
    yield lantern()
