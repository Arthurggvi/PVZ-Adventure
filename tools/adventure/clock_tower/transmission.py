"""钟楼传动链。各件的正面朝局部 Z，由同一副装配轴给出真实行程。"""
from forms import *

FLUX = 35  # 充能时由蓝宝石变为与本次工序一致的透光色。


def collar():
    """抱住左右驱动链的离合器。留出链孔，能看清钢链插入和下端退出。"""
    p=Part("clutch")
    for side in (-1,1):
        p.rect(side*.489,0.,0.,.224,1.481,.77,IRON,.055,.052,BRASS)
        for y in (-.469,.469):
            p.rect(side*.627,y,0.,.259,.312,.67,BRONZE,.048,.035,GOLD)
            p.rect(side*.611,y,.343,.214,.079,.088,FLUX,.019,.017,BRASS)
    for side in (-1,1):
        p.rect(.0,0.,side*.309,1.13,1.082,.222,BRONZE,.077,.13,GOLD)
        p.rect(.0,0.,side*.41,.801,.912,.089,INK,.023,.092,BRASS)
    p.ring(.522,.156,.484,.122,BRONZE,.03,28,GOLD)
    p.ink(.434,.047,.551,FLUX,28)
    for i in range(3):
        with p.at(y=.231-i*.217):
            p.slab([(-.32,.09),(.0,-.065),(.32,.09),(.32,.0),(.0,-.154),(-.32,.0)],.534,.068,WHITE if i==2 else FLUX,.022)
    return p


def bearing():
    """曲柄球座。光学玻璃内藏六角棘爪，双侧联轴器和主轴盖共用。"""
    p=Part("bearing")
    p.turn([(.0,-.345,INK,.6),(.721,-.336,IRON,.83),(.766,-.172,BRONZE,1.),
            (.847,-.158,BRASS,1.),(.883,.0,GOLD,1.),(.837,.168,BRASS,.87),
            (.707,.181,STEEL,.91),(.692,.263,INK,.82),(.61,.291,GOLD,1.),
            (.585,.343,FLUX,1.),(.476,.424,FLUX,.89),(.383,.502,FLUX,.89),(.0,.548,FLUX,1.)],36)
    p.ring(.429,.052,.524,.041,BRASS,.01,24,GOLD)
    p.ink(.343,.027,.551,WHITE,24)
    p.ring(.173,.167,.559,.048,INK,.011,6,GOLD)
    for a in circle(12):
        with p.at(a=a):
            p.rect(.774,0.,.114,.116,.081,.191,BRONZE,.021,.014,GOLD)
            p.rect(.337,0.,.531,.096,.039,.055,GOLD,.009)
    return p


def spindle():
    """零至一米的伸缩花键轴，左右对称，每层在中线保留一条透光槽。"""
    p=Part("arbor")
    p.turn([(.0,.0,IRON,.68),(.5,.0,STEEL,.73),(.5,.154,BRONZE,.78),
            (.417,.186,BRASS,1.),(.294,.219,STEEL,.82),(.294,.76,IRON,.86),
            (.442,.797,GOLD,1.),(.442,.827,BRASS,.91),(.392,.863,INK,.85),
            (.392,1.,STEEL,.94),(.0,1.,BRONZE,.68)],20)
    for a in circle(8):
        with p.at(a=a):
            p.rect(.276,0.,.487,.091,.081,.572,BRONZE,.021,.01,BRASS)
            p.rect(.329,0.,.487,.006,.041,.421,FLUX)
    for height in (.112,.23,.703,.88):
        p.ring(.53 if height<.2 else .447,.183,height,.047,BRONZE,.014,24,GOLD)
    return p


def transfer():
    """码头的定子。三孔拱肋沿着差速轮背面的铸铁梁升起，轴心间距是一个列宽。"""
    p=Part('transfer')
    # 齿条下方两道燕尾座，横穿整座码头。中心的镂空让高窗仍可见。
    p.rect(0.,-.924,-.803,27.28,.735,.788,IRON,.089,.246,BRONZE)
    p.rect(0.,-1.303,-.409,27.32,.158,.29,BRONZE,.029,.064,BRASS)
    p.rect(0.,-.549,-.472,26.941,.093,.378,BRASS,.017,.033,GOLD)
    p.stripe(.0,-.946,-.387,26.739,.047,FLUX)
    p.rect(.0,1.336,-.902,25.04,.412,.567,INK,.063,.077,BRASS)
    for i in range(-3,4):
        x=i*2.588
        with p.at(x,0.,-.619):
            p.rect(0.,.273,.0,.584,3.177,.508,IRON,.067,.149,BRASS)
            p.rect(0.,-.076,.274,.414,1.988,.156,BRONZE,.034,.102,GOLD)
            for side in (-1,1):
                p.bar(.0,1.22,-.06,side*.953,-.71,-.077,.124,STEEL)
                p.rect(.671*side,-.963,.301,1.244,.071,.133,BRASS,.021)
            with p.at(0.,1.337):
                p.ring(.737,.204,.249,.378,BRONZE,.034,28,BRASS)
                p.ring(.496,.486,.224,.623,STEEL,.039,28,GOLD)
                p.bolts(.606,8,.439,.049,BRASS)
    # 拱券在正上方形成尖脊，细窄的加劲肋将整个轮组挂到塔壁上。
    for sign in (-1,1):
        for level in (0,1):
            points=[]
            for j in range(21):
                t=j/20
                x=sign*(12.6-12.6*t)
                y=1.26+4.795*(2*t-t*t)+1.16*t+level*(.518+.173*(1.-t))
                points.append((x,y))
                if j%2==0 and not level:
                    p.bar(x,y,-1.201,x,y+.534+.166*(1.-t),-1.201,.081,BRASS)
                    with p.at(x,y,-1.019):
                        p.ring(.134,.129,.0,.135,BRONZE,.023,8,GOLD)
                        p.ring(.069,.067,.082,.041,BRASS,.007,6)
            for a,b in zip(points,points[1:]):
                p.bar(*a,-1.236,*b,-1.236,.21 if not level else .125,BRONZE,10)
                p.bar(*a,-1.063,*b,-1.063,.061 if not level else .046,GOLD,8)
                if level:
                    p.bar(*a,-.991,*b,-.991,.024,FLUX,6)
        for j in range(1,4):
            x=sign*2.588*j
            t=1.-abs(x)/12.6
            y=1.26+4.795*(2*t-t*t)+1.16*t
            p.bar(x,y,-1.182,x,2.321,-1.182,.112,STEEL,10)
            p.bar(x+.073,y,-1.012,x+.073,2.395,-1.012,.042,BRASS,8)
            with p.at(x,y-.388,-1.023):
                p.rect(.0,.0,0.,.293,.849,.266,BRONZE,.043,.08,BRASS)
                p.stripe(.0,.0,.135,.063,.61,FLUX)
    return p


def platform():
    """井壁贯通的双侧承重骨架。上端接入吊索桁架，横向挑梁伸入井壁外。"""
    p=Part('pier')
    for sign in (-1,1):
        # 主柱的截面向下延伸，十字轴与前面的升降吊耳同轴接触。
        x=sign*11.646
        p.rect(x,.62,-1.39,1.263,11.677,1.74,INK,.149,.259,BRONZE)
        for flank in (-1,1):
            p.rect(x+.746*flank,.58,-1.473,.234,11.943,1.039,BRONZE,.069,.087,BRASS)
            p.bar(x+.712*flank,6.53,-.883,x+.712*flank,-5.323,-.883,.068,BRASS)
        for y in (-4.61,-2.983,3.749,5.362):
            p.rect(x,y,-1.264,2.139,.644,1.34,STEEL,.066,.11,BRASS)
            p.rect(x,y,-.477,1.701,.363,.289,INK,.039,.051,BRASS)
            p.stripe(x,y,-.321,1.513,.083,FLUX)
        for j in range(3):
            p.bar(sign*(11.3+j*.55),-3.56,-1.129,sign*(16.2+j*.55),-1.13,-1.129,.193,BRONZE,10)
            p.bar(sign*(11.3+j*.55),4.84,-1.129,sign*(16.2+j*.55),2.01,-1.129,.13,STEEL,10)
        p.rect(sign*16.254,1.,-1.04,1.212,7.,.96,IRON,.104,.144,BRASS)
        p.rect(sign*24.25,1.3,-1.112,25.93,.812,1.26,BRONZE,.092,.152,BRASS)
        p.rect(sign*24.25,1.137,-.431,25.97,.266,.258,INK,.039,.077,BRASS)
        p.stripe(sign*23.95,1.117,-.289,24.69,.044,FLUX)
        for j in range(5):
            with p.at(sign*(16.407+2.68*j),.0,-1.162):
                p.rect(0.,1.236,.0,1.04,5.183,1.131,INK,.092,.213,BRASS)
                p.rect(0.,1.223,.569,.506,5.179,.404,BRONZE,.09,.133,BRASS)
                p.bar(-1.397,-1.279,.0,1.397,3.722,.0,.177,STEEL)
        # 三角托座两端都铆在井架上，内外两层等厚的肋板夹住固定端。
        for direction in (-1,1):
            y=.614+direction*5.33
            for flank in (-1,1):
                a=x+flank*.407
                p.bar(a,y,-1.41,a,y+direction*2.684,-4.71,.201,BRONZE,10)
                p.bar(a,y,-1.41,a,y,-4.71,.214,STEEL,10)
                p.bar(a,y,-1.41,a,y+direction*1.935,-4.71,.075,BRASS,8)
            for dy in (.0,2.684):
                p.rect(x,y+direction*dy,-4.566,1.711,.67,.822,BRONZE,.065,.13,BRASS)
                p.rect(x,y+direction*dy,-4.094,1.47,.278,.222,INK,.03,.06,GOLD)
                p.stripe(x,y+direction*dy,-3.98,1.114,.044,GOLD_LINE)
    return p


def well_guide():
    """井筒中贯穿八站的铸铁双轨。六段是一站，接头的固定齿给升程一个绝对参照。"""
    p=Part('well_guide')
    p.rect(0.,0.,-.348,1.347,6.25,.731,INK,.028,.03,BRONZE)
    for side in (-1,1):
        p.rect(side*.562,.0,.139,.223,6.25,.362,STEEL,.032,.04,BRASS)
        p.rect(side*.61,.0,.34,.045,6.25,.055,BRASS)
        p.rect(side*.862,.0,-.362,.116,6.25,.233,BRONZE)
        p.bar(side*.827,-3.13,-.011,side*.827,3.13,-.011,.061,BRASS)
        p.bar(side*.557,-1.771,-.33,side*1.106,.0,-.33,.095,BRONZE)
        p.bar(side*.557,1.771,-.33,side*1.106,.0,-.33,.095,BRONZE)
    for j in range(10):
        p.rect(.0,(j-4.5)*.625,.114,.721,.279,.146,BRONZE,.036,.046,STEEL,False)
        p.stripe(.0,(j-4.5)*.625+.087,.191,.577,.035,GOLD_LINE)
    p.rect(.0,.0,.0,2.226,.48,1.058,IRON,.042,.104,BRASS)
    p.rect(.0,.0,.521,1.922,.235,.098,BRONZE,.021,.06,BRASS)
    for side in (-1,1):
        with p.at(side*.797,.0,.567):
            p.ring(.135,.12,.014,.089,BRASS,.012,8,GOLD)
    p.stripe(.0,.0,.573,.879,.046,GOLD_LINE)
    return p


def balance():
    """卷扬机的回程砝码，叠合的铅铁饼锁在两支黄铜拉杆上。"""
    p=Part('counterweight')
    p.rect(.0,.0,-.446,1.283,5.713,.556,INK,.087,.216,BRASS)
    for side in (-1,1):
        p.rect(.0,side*2.118,.0,1.991,.323,1.317,BRONZE,.061,.137,BRASS)
        p.rect(.0,side*1.893,.0,1.814,.157,1.262,STEEL,.036,.045,BRASS)
        p.rect(.0,side*2.439,.0,1.341,.302,.957,IRON,.049,.123,BRASS)
        p.bar(side*.726,-2.312,.639,side*.726,2.312,.639,.123,BRASS,10,True)
        with p.at(.0,side*2.719,.072):
            p.ring(.484,.21,.0,.462,BRONZE,.04,20,GOLD)
            p.ring(.302,.139,.107,.27,STEEL,.024,20,BRASS)
    for j in range(7):
        y=(j-3)*.487
        p.rect(.0,y,.0,1.642,.467,1.131,IRON,.055,.071,BRONZE)
        p.rect(.0,y,.577,1.189,.201,.08,STEEL,.025,.042,BRASS)
    p.ring(.609,.585,.592,.291,BRONZE,.026,28,BRASS)
    p.ring(.481,.479,.753,.036,INK,.009,28,GOLD)
    p.bolts(.536,8,.782,.04,BRASS)
    for a in circle(4):
        with p.at(a=a):
            p.slab([(.0,.416),(-.092,.079),(.0,.0),(.092,.079)],.821,.057,GOLD,.009)
    return p


def counterdrum():
    """分速轴端的绞盘。绳槽按七等分车制，轴座后端埋入底梁。"""
    p=Part('drum')
    p.turn([(.0,-.75,INK,.7),(.23,-.75,STEEL,.81),(.23,-.1,BRONZE,.82),
            (.431,-.061,BRASS,1.),(.476,.053,STEEL,.79),(.487,.193,BRASS,.94),
            (.512,.236,GOLD,1.),(.513,.266,BRONZE,.89),(.462,.303,BRASS,.94),
            (.433,.365,STEEL,.81),(.372,.381,INK,.97),(.0,.381,INK,1.)],28)
    for a in circle(7):
        with p.at(a=a):
            p.rect(.397,0.,.348,.167,.071,.127,BRASS,.024,.014,GOLD)
    p.stripe(.0,.413,.424,.083,.127,WHITE)
    p.ink(.324,.021,.384,FLUX,28)
    return p


def vice_rail():
    """压机驻留在边梁背面。双导向槽的长度覆盖两种进给终点。"""
    p=Part('vice_rail')
    p.rect(0.,0.,.0,5.72,.466,.311,INK,.061,.103,BRASS)
    for sign in (-1,1):
        p.rect(.0,.186*sign,.187,5.661,.088,.192,BRASS,.014,.031,GOLD)
        p.rect(2.758*sign,.0,.124,.293,.728,.45,STEEL,.052,.083,BRASS)
    for j in range(30):
        p.rect((j-14.5)*.171,0.,.167,.117,.143,.063,BRONZE,.013,.01,BRASS)
    return p


def transmission_parts():
    yield collar()
    yield bearing()
    yield spindle()
    yield transfer()
    yield platform()
    yield well_guide()
    yield balance()
    yield counterdrum()
    yield vice_rail()
