"""七处受击点是同一只垂直钟摆的擒纵器。坐标原点位于宝石轴孔，长轴沿天井向上。"""
from math import cos, sin, pi
from jewels import (Part, circle, jewel, GOLD, LIGHT, COPPER, INK, WINE, FIRE, BLUE,
                    STAR, ENAMEL, HEAVEN, BONE, pipe, ETHER, crown)


def ordinal():
    """带双侧飞扶壁的连杆。上端的莲叶与下端的钻座可以在装配时衔接起来。"""
    p=Part('ordinal')
    p.slab([(-.082,-.587),(.0,-.724),(.082,-.587),(.061,.493),(.0,.734),(-.061,.493)],
           -.138,.113,ENAMEL,.019,GOLD)
    for s in [-1,1]:
        x=s*.107
        p.bar(x,-.581,-.143,x,.586,-.143,.016,LIGHT,7)
        for t in [-1,1]:
            a=x*.84
            b=.562*t
            p.slab([(a,b),(.0,b*1.19),(-a,b),(.0,.361*t)],-.041,.043,GOLD,.007,LIGHT)
            stem=[(s*(.459-.418*u+.034*sin(pi*u)),t*(.091+.476*u),-.094+.019*sin(u*pi))
                  for u in [i/9 for i in range(10)]]
            pipe(p,stem,.031,GOLD,6)
            for j in range(2):
                x0=.19+j*.137
                p.slab([(s*x0,t*.097),(s*(x0+.064),t*.178),
                        (s*(x0+.201),t*(.392-.056*j)),(s*(x0+.007),t*.208)],
                       -.059,.046,BONE,.011,GOLD)
            p.bar(.0,t*.533,-.045,s*.256,t*.133,-.043,.014,LIGHT,6)
    for y in [-.523,.522]:
        jewel(p,.0,y,.022,.055,STAR,n=8)
    return p


def relic():
    """两层狭长杏仁形眼龛，最前端的金锥正对来弹。孔中的真眼球由战斗骨架装入。"""
    p=Part('tabernacle')
    with p.at(.0,.0,-.05):
        p.ring(.371,.072,.0,.114,ENAMEL,.013,48,GOLD)
        p.ring(.413,.014,.071,.021,LIGHT,.005,48)
        p.ring(.336,.028,.041,.038,COPPER,.006,48,LIGHT)
        crown(p,.404,.013,26,.047,.044,GOLD)
    for side in [-1,1]:
        # 花瓣内弧留空，视角变化时能看见背后的一条蓝色珐琅。
        for leaf in [-1,1]:
            blade=[(side*.048,.0),(side*.327,leaf*.247),(side*.689,leaf*.029),
                   (side*.817,.0),(side*.351,leaf*.073)]
            p.slab(blade,.044,.062,GOLD,.013,LIGHT)
            p.slab([(x*.877,y*.714) for x,y in blade],.089,.047,HEAVEN,.009,GOLD)
            points=[(side*.567*sin(pi*u*.5),leaf*.287*(1.-u**2),.128+.035*cos(u*pi))
                    for u in [i/12 for i in range(13)]]
            pipe(p,points,.027,GOLD,7)
        jewel(p,side*.582,.0,.135,.053,ETHER,n=9)
    p.slab([(-.505,.0),(-.647,-.062),(-.998,.0),(-.647,.062)],
           .091,.051,HEAVEN,.011,LIGHT)
    return p


def chain():
    """近七轨的竖梁带有可伸缩的束节。沿正 Y 从零到一拼接。"""
    p=Part('reliquary')
    for x in [-.076,.076]:
        p.bar(x,.0,.0,x,1.,.0,.025,GOLD,8)
        for a in [.038,.491,.939]:
            p.bar(x,a,.0,x,a+.051,.0,.041,LIGHT,8)
    p.bar(.0,.0,-.024,.0,1.,-.024,.059,ENAMEL,10)
    return p


def seals():
    yield ordinal()
    yield relic()
    yield chain()
