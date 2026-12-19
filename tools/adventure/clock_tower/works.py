"""钟楼五座工位。几何以真实轴承中心为原点，桁架、流槽、窥孔与铜钟有独立净空。"""
from forms import *

FLUX = 35  # 以本层矿物为灯色的夹持器。
FLOW = 37  # 熔流过闸后才炽亮的接料槽。


def basket():
    """双索横担，两端耳轴悬挂一对可张合的晶石钳。"""
    p=Part('basket')
    p.rect(.0,.869,-.113,1.442,.341,.542,BRONZE,.069,.088,BRASS)
    p.rect(.0,.854,.185,1.141,.19,.065,STEEL,.021,.048,BRASS)
    p.stripe(.0,.854,.221,.598,.048,FLUX)
    for side in (-1,1):
        p.rect(side*.376,1.136,-.12,.236,.317,.332,IRON,.033,.046,BRASS)
        p.bar(side*.376,1.194,-.12,side*.376,10.27,-.12,.042,BRASS)
        p.bar(side*.376,1.198,-.196,side*.376,10.27,-.196,.065,STEEL)
        with p.at(side*.559,.817,.174):
            p.ring(.179,.169,.0,.247,BRONZE,.024,12,GOLD)
            p.ring(.111,.105,.137,.083,STEEL,.016,8,BRASS)
            p.stripe(.0,.0,.181,.172,.031,GOLD_LINE)
    return p


def jaw():
    """晶石钳半爪，另半在镜像安装。从轴心向下留出一枚晶石的净空。"""
    p=Part('jaw')
    p.slab([(-.069,.021),(.076,.047),(.12,-.611),(-.058,-1.331),
            (-.278,-1.367),(-.28,-1.22),(-.179,-1.15),(-.043,-.631)],
           .0,.232,BRONZE,.021,BRASS)
    p.bar(.0,.0,.119,.043,-.581,.119,.044,GOLD,8)
    p.bar(.043,-.581,.119,-.121,-1.211,.119,.042,STEEL,8)
    p.rect(-.295,-1.296,.0,.233,.156,.36,BRASS,.027,.034,GOLD)
    with p.at(.037,-.604,.137):
        p.ring(.129,.123,.0,.106,STEEL,.021,12,BRASS)
        p.ring(.067,.062,.054,.082,GOLD,.009,6)
    return p


def setting():
    """竖向六棱石的旋转承窝。晶石从钳口沿轴线送入，两枚楔块扣住上下尖端。"""
    p=Part('setting')
    p.ring(.681,.104,.41,.179,BRONZE,.023,24,BRASS)
    p.ring(.573,.572,.372,.123,INK,.018,24,STEEL)
    for side in (-1,1):
        p.rect(.0,side*.657,.499,.271,.262,.232,BRONZE,.037,.054,BRASS)
        p.rect(.0,side*.732,.643,.189,.082,.164,BRASS,.018,.031,GOLD)
        p.rect(side*.514,.0,.487,.376,.303,.157,BRONZE,.029,.048,BRASS)
        p.stripe(side*.516,.0,.569,.135,.046,GOLD_LINE)
    p.bolts(.638,8,.512,.039,BRASS,pi*.125)
    return p


def bath():
    """浇道口。外层陶板分段拼合在钢箍里，内层走液，接住从转炉抛下的熔流。"""
    p=Part('hopper')
    p.turn([(.0,-2.43,INK,.41),(.471,-2.41,BRONZE,.68),(.477,-1.214,STEEL,.812),
            (.543,-1.158,GOLD,.813),(.552,-.69,BRONZE,.81),(.684,-.614,BRASS,.98),
            (.756,-.46,INK,.842),(.898,-.182,IRON,.844),(.927,-.168,BRASS,.99),
            (.941,-.054,BRONZE,1.),(.876,.014,GOLD,.97),(.766,.014,BRASS,.87),
            (.669,-.127,IRON,.713),(.619,-.164,FLOW,.86),(.0,-.164,FLOW,1.)],32)
    for pos in (-2.2,-1.411,-.85,-.296):
        p.ring(.542 if pos<-.95 else (.618 if pos<-.51 else .901),
               .12,pos,.125,BRONZE,.018,28,BRASS)
    for a in circle(12):
        with p.at(a=a):
            p.rect(.633,.0,-.487,.154,.143,.507,BRONZE,.025,.031,BRASS)
            p.rect(.708,.0,-.529,.042,.076,.261,FLOW,.007)
    return p


def ladle():
    """朝右开的耳轴浇包。弯曲的唇口越过外壳，收窄的槽壁将液柱引到接料孔。"""
    p=Part('ladle')
    p.turn([(.0,-1.066,BLACK,.38),(.83,-1.048,IRON,.65),(1.181,-.841,BRONZE,.73),
            (1.236,-.796,BRASS,.91),(1.278,-.423,IRON,.87),(1.387,.444,IRON,.97),
            (1.456,.512,BRASS,1.),(1.462,.716,BRONZE,1.),(1.411,.797,GOLD,1.),
            (1.173,.784,BRASS,.93),(1.115,.736,BRONZE,.839),(1.062,.296,38,.94),(.0,.296,38,1.)],44)
    for j,z in enumerate((-.847,-.433,.349)):
        p.ring(1.269+.088*j,.149,z,.093,BRONZE,.019,32,BRASS)
    for a in circle(14):
        with p.at(a=a):
            p.rect(1.294,.0,-.173,.149,.209,1.21,BRONZE,.022,.043,BRASS)
            p.rect(1.372,.0,-.173,.031,.081,.793,FLOW,.012)
            p.rect(1.392,.0,.261,.134,.233,.164,BRASS,.026,.038,GOLD)
    # 倒料唇在局部正 X。最远点与引流轨迹使用同一坐标。
    p.rect(1.421,.0,.619,.768,.547,.201,BRONZE,.045,.114,BRASS)
    p.rect(1.447,.0,.765,.721,.246,.157,38,.034,.041,AMBER)
    for side in (-1,1):
        p.rect(1.495,side*.229,.753,.725,.137,.27,BRASS,.041,.064,GOLD)
        p.bar(.0,side*1.162,.0,.0,side*1.464,.0,.258,BRONZE,16,True)
        p.bar(.0,side*1.461,.0,.0,side*1.541,.0,.186,BRASS,8,True)
    return p


def smelter():
    """三口转炉共用一根耳轴，分支沿侧轮传到竖直的齿条。黄铜罩下伸出两对支架。"""
    p=Part('mantle')
    p.rect(0.,3.7,-2.149,25.08,1.744,1.189,INK,.138,.147,BRONZE)
    p.rect(.0,2.414,-2.04,23.323,.433,.541,BRONZE,.062,.134,BRASS)
    p.rect(.0,-1.721,-.53,25.611,.84,1.316,INK,.063,.113,BRASS)
    p.rect(.0,-1.396,.074,25.161,.12,.367,BRONZE,.026,.038,GOLD)
    p.stripe(.0,-1.739,.145,25.22,.138,FLOW)
    p.bar(-11.646,2.159,-1.368,11.646,2.159,-1.368,.21,BRASS,12,True)
    for sign in (-1,1):
        p.bar(sign*10.997,1.549,-.429,sign*7.764-.979,2.16,-1.362,.294,STEEL,12)
        p.bar(sign*9.171,1.147,-.321,sign*6.042,-1.311,-.124,.212,BRONZE,8)
    for j in range(-1,2):
        with p.at(x=j*5.176-.979):
            for end in (-1,1):
                x=end*1.867
                p.rect(x,2.55,-1.939,.473,8.76,1.122,IRON,.059,.095,BRASS)
                p.rect(x,2.498,-1.304,.184,8.281,.193,BRONZE,.033,.075,BRASS)
                p.bar(x,2.16,-1.777,x,2.16,-.794,.24,BRONZE,12)
                with p.at(x,2.16,-.858):
                    p.ring(.56,.531,.0,.379,STEEL,.047,16,GOLD)
                    p.ring(.412,.164,.237,.184,BRONZE,.038,16,GOLD)
                    p.ring(.203,.203,.354,.139,BRASS,.026,8,GOLD)
                p.bar(x,-1.455,-.146,2.674+end*.41,-1.319,2.531,.122,BRONZE,8)
                p.bar(x,3.329,-1.399,x*.72,4.187,-1.133,.136,BRASS,8)
            # 圆顶炉门被耐火砖的纵缝分为十五瓣。
            with p.at(y=2.231,z=-1.129):
                for i in range(15):
                    with p.at(a=pi*(i+.5)/15):
                        p.rect(1.707,.0,.0,.574,.319,.635,BRONZE,.041,.033,BRASS)
                        p.rect(1.88,.0,.312,.139,.207,.142,STEEL,.017,.019,GOLD)
                        p.rect(1.414,.0,.129,.069,.267,.168,HOT,.014,.016)
                p.ring(1.376,1.342,-.394,.417,INK,.081,32,BRONZE)
                p.ink(1.222,.031,-.153,AMBER,32)
                for k in range(7):
                    p.rect((k-3)*.305,0.,-.149,.19,1.952-.056*(k-3)**2,.133,FLOW,.019,.061,BRASS)
        # 领口周围留出三口明亮的高烟道。
        x=j*5.176-.979
        p.rect(x,7.221,-2.111,2.169,7.473,1.583,IRON,.089,.272,BRONZE)
        for sign in (-1,1):
            p.bar(x+sign*.841,4.221,-1.183,x+sign*.841,12.417,-1.183,.174,BRASS,10)
            p.stripe(x+sign*.627,6.76,-1.301,.093,6.47,HOT)
    return p


def bell_beam():
    """两口钟挂在并列的桁架下，两种口径在不同高度的钟梁上。"""
    p=Part('belfry')
    p.rect(.0,4.407,-.394,24.27,1.147,1.119,INK,.118,.254,BRONZE)
    p.rect(.0,4.042,.189,24.517,.18,.271,BRONZE,.036,.06,GOLD)
    # 钟梁的贯通阴槽和塔壁固定螺栓，悬钟的吊耳位于下缘。
    p.rect(.0,4.813,.169,24.618,.111,.324,BRASS,.017,.051,GOLD)
    p.rect(0.,4.423,.168,24.04,.268,.169,BRONZE,.045,.073,BRASS)
    p.stripe(0.,4.447,.257,23.77,.033,GOLD_LINE)
    for x in range(-11,12):
        with p.at(x,4.423,.239):
            p.rect(.0,.0,.0,.261,.689,.217,STEEL,.037,.053,BRASS)
            p.ring(.101,.098,.117,.088,GOLD,.017,6,BRASS)
    for side in (-1,1):
        with p.at(side*4.47,4.112):
            p.bar(-2.374,.0,.0,2.374,.0,.0,.247,BRASS,16)
            for sign in (-1,1):
                p.rect(sign*.653,.087,.403,.267,1.221,.299,BRONZE,.047,.069,GOLD)
                with p.at(sign*.653,-.315,.637):
                    p.ring(.214,.213,.0,.155,STEEL,.026,12,BRASS)
                    p.ring(.094,.091,.101,.087,GOLD,.015,6,BRASS)
        p.bar(10.647*side,1.318,.0,7.413*side,4.225,.0,.386,BRONZE,8)
        p.bar(10.647*side,1.137,-.343,7.327*side,-1.71,-.343,.294,BRASS,8)
        for j in range(4):
            x=(8.851+1.221*j)*side
            p.bar(x,-5.65,-1.194,x,9.3,-1.194,.132,BRONZE)
            p.bar(x+.418,-5.65,-1.672,x+.418,9.3,-1.672,.074,BRASS)
    return p


def dial_arch():
    """横跨两端花键的双曲上弦。斜撑沿等弦长采样，大尺度看轮廓，近看铆钉与金丝分度。"""
    p=Part('sight')
    for sign in (-1,1):
        for offset in (0.,.634):
            prev=None
            for i in range(29):
                u=1.-i/28.
                # 双曲线的上支转为拱腹，中央为实顶，两端过渡到外轴。
                x=(11.646*sign)*u
                y=10.178-2.013*sqrt(1.+18.31*u*u)+offset
                if prev:
                    p.bar(*prev,-1.225,x,y,-1.225,.238 if not offset else .123,BRONZE,10)
                    p.bar(*prev,-1.019,x,y,-1.019,.069 if not offset else .032,GOLD,8)
                if not offset and i%2==0:
                    p.bar(x,y,-1.196,x,y+.689,-1.196,.092,BRASS)
                    with p.at(x,y,-.961):
                        p.ring(.149,.143,.0,.114,BRONZE,.034,8,GOLD)
                        p.ring(.072,.069,.057,.052,GOLD,.012,6)
                prev=(x,y)
        # 独立的轴承侧架，只在两边交给钟室测角仪，中央看得见井外的天空。
        with p.at(sign*8.17,1.337,-.692):
            p.rect(.0,.0,.0,1.256,6.22,1.037,IRON,.116,.415,BRASS)
            for flank in (-1,1):
                p.rect(.542*flank,.0,.617,.194,5.752,.301,BRONZE,.032,.064,GOLD)
                p.stripe(.542*flank,.0,.777,.047,5.427,FLUX)
            for y in (-2.256,1.953):
                p.rect(.0,y,.1,1.863,.451,1.341,BRONZE,.083,.109,BRASS)
            p.ring(.896,.748,.592,.471,BRONZE,.067,28,GOLD)
            p.ring(.644,.598,.863,.374,STEEL,.049,24,BRASS)
            p.ink(.451,.112,1.061,FLUX,32)
    return p


def meridian():
    """黄铜量角仪。圆环中部完全通透，只有外圈的三层差分刻度。"""
    p=Part('astrolabe')
    p.ring(1.,.039,.0,.071,BRONZE,.009,168,GOLD)
    p.ring(.962,.031,.023,.036,INK,.006,168,BRASS)
    p.ring(.916,.009,.031,.045,BRASS,.004,168,GOLD)
    p.ink(.935,.004,.045,FLUX,168)
    p.ink(.976,.003,.039,GOLD_LINE,168)
    for j,a in enumerate(circle(112)):
        with p.at(a=a):
            if not j%14:
                p.slab([(.906,.0),(.953,-.021),(1.038,.0),(.953,.021)],.034,.027,BRASS,.005,GOLD)
                p.slab([(.926,.0),(.967,-.009),(1.017,.0),(.967,.009)],.045,.021,FLUX,.004)
            elif not j%7:
                p.rect(.953,0.,.047,.092,.021,.019,BRASS,.004,.003,GOLD)
            else:
                p.stripe(.952,.0,.043,.039,.004,BRASS if j%2 else IVORY)
    return p


def spring():
    """阿基米德螺线发条。外端收入框架，内端卡在机轴的黄铜槽里。"""
    p=Part('spring')
    p.ring(1.,.032,.0,.091,BRONZE,.011,96,GOLD)
    p.ring(.229,.163,.024,.171,STEEL,.026,32,BRASS)
    prev=None
    for j in range(217):
        t=j/216
        x,y=polar(.183+.805*t,4.5*tau*t)
        if prev:
            p.bar(*prev,.033,x,y,.033,.044,BRONZE,8)
            p.bar(*prev,.069,x,y,.069,.013,GOLD,6)
        prev=(x,y)
    for a in circle(4):
        with p.at(a=a):
            p.rect(.984,.0,.042,.106,.173,.119,BRONZE,.021,.032,BRASS)
            p.ring(.092,.059,.054,.098,BRASS,.011,14)
    return p


def workshop_parts():
    yield spring()
    yield basket()
    yield jaw()
    yield setting()
    yield bath()
    yield smelter()
    yield ladle()
    yield bell_beam()
    yield dial_arch()
    yield meridian()
