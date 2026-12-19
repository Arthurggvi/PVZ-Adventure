"""交叉滑床、伸缩立柱和配重架。竖向构件沿局部正 Z 一米安装，台架的外露倒角都具有厚度。"""
from forms import *


def bed():
    """三层床身。只有上下桥同时开合时，从夹缝向下才能看到下层的防坠格栅。"""
    p=Part("slideway")
    p.rect(0.,0.,-3.022,18.531,1.716,.609,INK,.065,.166,BRONZE)
    for flank in (-1,1):
        y=flank*.651
        p.rect(0.,y,-2.71,18.452,.134,.17,STEEL,.031,.05,BRASS)
        p.stripe(.0,y,-2.623,18.331,.031,GOLD_LINE)
        p.rect(.0,flank*.801,-2.637,18.307,.044,.066,BRONZE,.014,.023)
    for i in range(-3,4):
        with p.at(x=i*2.588):
            p.rect(.0,.0,-2.688,2.451,1.315,.143,IRON,.012,.214,BRONZE)
            p.ring(.583,.291,-2.584,.156,BRONZE,.031,24,STEEL)
            p.ink(.508,.074,-2.5,35,24)
            p.ink(.388,.081,-2.496,BLACK,24)
            for side in (-1,1):
                p.rect(1.173*side,.0,-2.617,.129,1.714,.207,STEEL,.016,.03,BRASS)
                p.stripe(1.175*side,.0,-2.512,.037,1.68,GOLD_LINE)
                for j in range(6):
                    p.rect(side*.82,(j-2.5)*.186,-2.616,.334,.081,.119,BRONZE,.014,.016,BRASS)
    return p


def lift_shoe():
    """轴向平移的钢制滑座。不是铰接在碰撞层上的独立装饰物。"""
    p=Part('bogie')
    p.rect(0.,.0,.0,.847,.831,.127,IRON,.013,.227,BRASS)
    p.ring(.412,.412,.084,.151,BRONZE,.017,16,BRASS)
    p.ring(.304,.129,.178,.116,GOLD,.014,16,STEEL)
    p.ink(.212,.082,.239,35,16)
    for sign in [-1,1]:
        p.rect(sign*.476,.0,-.037,.172,.572,.19,STEEL,.022,.015,BRASS)
        for k in [-1,1]:
            p.bar(sign*.608,k*.21,-.04,sign*.479,k*.21,-.04,.124,BRASS,10,True)
    return p


def stanchion():
    """实心承重柱套一个表面经过抛光的黄铜箍，伸缩时半径不变。"""
    p=Part('stanchion')
    p.turn([(.0,.0,INK,.6),(.277,.0,BRONZE,.7),(.277,.13,BRONZE,.795),
            (.244,.161,GOLD,1.),(.221,.163,STEEL,.9),(.221,.383,STEEL,.97),
            (.245,.391,BRASS,.96),(.245,.445,BRONZE,.95),(.18,.454,GOLD,.99),
            (.18,.78,STEEL,1.),(.237,.8,BRASS,.96),(.237,.933,IRON,.95),
            (.314,.948,GOLD,.96),(.314,1.,BRONZE,.97),(.0,1.,INK,.74)],16)
    for a in circle(6):
        with p.at(a=a):
            p.rect(.208,.0,.287,.046,.057,.174,BRASS,.006)
    return p


def strut():
    """在相邻石板间隙内滑行的外侧承架。构件横截面归一，长度沿 Z 方向。"""
    p=Part('tie')
    p.rect(0.,0.,.5,.662,.77,1.,BRONZE,.017,.081,BRASS,False)
    p.rect(.0,.0,.51,.785,.833,.491,STEEL,.018,.072,GOLD,False)
    for z in [.139,.825]:
        p.rect(.0,.0,z,.935,.983,.092,BRASS,.017,.084,GOLD,False)
    return p


def bolster():
    """落在两根导柱上的铸造拱腹，上缘承托回程桥，下缘容纳传动销。"""
    p=Part('bolster')
    p.rect(.0,.0,.0,1.,.72,.113,BRONZE,.019,.052,BRASS)
    p.rect(.0,.0,.04,.948,.517,.077,STEEL,.021,.032,GOLD)
    p.stripe(.0,.0,.082,.739,.097,GOLD_LINE)
    for sign in (-1,1):
        p.rect(sign*.447,0.,.019,.088,.978,.137,IRON,.019,.036,BRASS)
        p.rect(sign*.45,.0,.073,.053,.422,.037,BRASS,.007)
    return p


def zodiac():
    """每条金质星轨有 8 个大角位，各细分成 7 个游标。"""
    p=Part('zodiac')
    p.ring(1.,.042,.0,.059,BRONZE,.011,96,GOLD)
    p.ring(1.048,.009,.0,.021,BRASS,.003,96,GOLD)
    p.ink(.986,.008,.032,WHITE,96)
    p.ink(.89,.004,.007,ICE,96)
    for i,a in enumerate(circle(56)):
        with p.at(a=a):
            if i%7==0:
                p.rect(.96,0.,.0,.238,.045,.041,BRASS,.009,.006,GOLD)
                p.slab([(.949,.0),(1.125,-.03),(1.18,0.),(1.125,.03)],0.,.021,GOLD,.005)
            else:
                p.stripe(.937,0.,.016,.101,.008,AMBER)
    return p


def ram():
    """靠近托盘的止逆齿。红釉仅用于会实际压到植物的压杆。"""
    p=Part('vice')
    p.turn([(.0,.0,BLACK,.58),(.72,.0,IRON,.61),(.872,.038,BRONZE,.76),(.912,.113,BRASS,1.),
            (.94,.174,RED,1.),(.94,.248,RED,.78),(.922,.301,GOLD,1.),(.911,.403,BRASS,.83),
            (.796,.518,INK,.72),(.788,.737,IRON,.86),(.897,.744,GOLD,.98),(.919,.833,BRONZE,1.),
            (.812,.93,BRASS,.91),(.624,1.02,INK,.63),(.618,1.333,BRONZE,1.),(.447,1.423,GOLD,1.),
            (.385,1.576,IRON,.78),(.346,2.42,STEEL,.93),(.28,2.549,GOLD,.8),(.0,2.549,INK,.61)],36)
    for a in circle(12):
        with p.at(a=a):
            p.rect(.803,0.,.572,.136,.245,.453,BRONZE,.039,.072,GOLD)
            p.rect(.874,0.,.59,.039,.111,.258,ROSE,.009,.025,BRASS)
    p.ink(.427,.069,1.463,RED,32)
    return p


def seal(number):
    """六条星轨的余数。阴刻墨底和独立的金丝笔画在缩略画面里也能分辨。"""
    p = Part('seal_%d' % number)
    p.ring(1., .18, .0, .161, BRONZE, .025, 48, GOLD)
    p.ring(.865, .848, .0, .18, INK, .017, 48, BRASS)
    p.ink(.931, .03, .087, GOLD_LINE)
    p.ink(.791, .033, .097, AMBER if number in (2, 5) else ICE)
    p.ink(.709, .012, .097, BRASS)
    for index, angle in enumerate(circle(24)):
        with p.at(a=angle):
            p.stripe(.864, .0, .117, .079 if index % 3 == 0 else .044, .023, WHITE if index % 3 == 0 else BRASS)
    letters = ('I', 'II', 'III', 'IV', 'V', 'VI')[number-1]
    widths = [.317 if letter == 'I' else .563 for letter in letters]
    cursor = -sum(widths)*.5
    for letter, width in zip(letters, widths):
        with p.at(cursor+width*.5, 0., .113):
            if letter == 'I':
                p.stripe(0.,0.,.0,.109,.696,WHITE)
                for end in (-1, 1):
                    p.stripe(.0,end*.363,.003,.269,.055,GOLD_LINE)
            else:
                for side in (-1,1):
                    with p.at(side*.109,0.,.0,-side*.292):
                        p.stripe(.0,.0,.0,.121 if side==-1 else .078,.745,WHITE)
                    p.stripe(side*.215,.363,.004,.195,.055,GOLD_LINE)
        cursor += width
    return p


def stringer():
    """工字梁两侧间距恒定。X 缩放到每组的总跨度，端头在两根侧轨内闭合。"""
    p=Part('stringer')
    p.rect(.0,.0,.0,1.,.336,.054,BRONZE,.009,.008,BRASS)
    p.rect(.0,.0,.0,.997,.151,.074,INK,.011,.006,BRASS)
    for sign in (-1,1):
        p.rect(.0,.153*sign,.0,.991,.062,.084,BRASS,.012,.007,GOLD)
        p.stripe(.0,.004,.04*sign,.964,.044,35)
    return p


def keeper():
    """沿桥两侧升起的包铜压条。按整根桥长缩放，榫缝中只占一半宽度。"""
    p=Part('keeper')
    p.rect(.0,.0,-.342,.994,.042,.622,IRON,.006,.012,BRONZE)
    for z in (-.471,-.162):
        p.rect(.0,.0,z,.995,.058,.055,STEEL,.004,.006,BRASS)
    p.rect(.0,.0,-.047,1.,.069,.122,BRONZE,.007,.008,BRASS)
    p.rect(.0,.0,.008,.991,.068,.048,BRASS,.005,.007,GOLD)
    p.stripe(.0,.0,.0327,.976,.041,39)
    return p


def ferrule():
    """压条前端的钢制止口。窄尾与整根压条接合，箭尖朝真实行进方向。"""
    p=Part('ferrule')
    p.slab([(-.245,.059),(.028,.098),(.217,.0),(.028,-.098),(-.245,-.059)],
           .035,.062,BRONZE,.012,BRASS)
    p.slab([(-.192,.041),(.027,.064),(.159,.0),(.027,-.064),(-.192,-.041)],
           .069,.013,39,.002)
    for x in (-.141,-.104):
        p.stripe(x,.0,.078,.018,.117,GOLD)
    return p


def receiver():
    """由井底接上来的升降叉头，有空窗让人看见两侧即时交换的热量。"""
    p=Part('receiver')
    p.turn([(.0,-1.226,IRON,.45),(.371,-1.226,IRON,.57),(.462,-1.175,BRASS,.87),
            (.462,-1.093,GOLD,1.),(.401,-1.024,BRONZE,.61),(.363,-.99,INK,.72),
            (.362,-.926,STEEL,.89),(.232,-.887,BRONZE,.87),(.0,-.887,BLACK,.51)],24)
    p.ring(.477,.19,-.222,.117,BRONZE,.025,24,BRASS)
    p.ring(.457,.116,-.117,.103,BRASS,.023,24,GOLD)
    p.ring(.379,.337,-.038,.138,STEEL,.026,16,GOLD)
    p.ink(.261,.071,.036,35,24)
    p.turn([(.0,.0,INK,1.),(.175,.0,BRONZE,.95),(.137,.157,GOLD,1.),(.0,.157,BRONZE,.83)],16)
    for a in circle(4,pi*.25):
        with p.at(a=a):
            p.rect(.421,.0,-.659,.153,.188,.841,BRONZE,.033,.042,GOLD)
            p.rect(.502,.0,-.672,.051,.083,.514,STEEL,.015)
            for z in (-.357,-.948):
                p.rect(.438,.0,z,.203,.231,.158,BRASS,.023,.038,GOLD)
    return p


def power_cell():
    """一个高温晶格。进炉前蓝晶完好，熔化时从中心向外炽亮。"""
    p=Part('charge')
    profile=[(.022,-1.184,36,.51),(.934,-.784,36,.76),(1.11,-.408,36,.91),
             (.992,.628,36,1.),(.443,1.187,36,.89),(.0,1.54,36,.94)]
    p.turn(profile,8)
    return p


def escapement_parts():
    yield stringer()
    yield keeper()
    yield ferrule()
    yield receiver()
    yield power_cell()
    yield bed()
    yield lift_shoe()
    yield stanchion()
    yield strut()
    yield bolster()
    yield zodiac()
    yield ram()
    for number in range(1,7):
        yield seal(number)
