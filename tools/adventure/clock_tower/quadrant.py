"""星仪的双面分度盘、弧尺与悬架。盘面为 XY 平面，轴向从背向前。"""
from forms import *

STAR = 45  # 双面销阵。活销在从动面上反射日光，死孔只有暗色内壁。
FIBRE = 46  # 表面嵌在黄铜槽里的透光石髓，随传动顺序变亮。
ENAMEL = 47  # 夜蓝色珐琅底，凹槽不反射直射光。


def annulus(p, inner, outer, depth, z, mat, start, sweep, steps, edge=0., trim=BRASS):
    """保留两端封口以及内外倒角的扇弧。"""
    base, top = z-depth*.5, z+depth*.5
    band=[(outer,base,mat,.56),(outer,top-edge,mat,.88)]
    if edge:
        band.append((outer-edge,top,trim,1.1))
    band.append((inner+edge,top,mat,.96))
    if edge:
        band.append((inner,top-edge,trim,.83))
    band.extend([(inner,base,mat,.52),(outer,base,mat,.42)])
    p.turn(band,steps,start,sweep)
    for a in (start,start+sweep):
        p.face([(r*cos(a),r*sin(a),h) for r,h,_,_ in band[:-1]],trim,.75)


def limb():
    """七座经纬仪的叉座。轴耳内的程序轮能够在半圈内翻到背面。"""
    p=Part("limb")
    p.rect(0.,-1.291,-.175,.592,1.073,.683,IRON,.081,.107,BRONZE)
    p.rect(0.,-1.393,.194,.377,.558,.109,BRONZE,.029,.081,BRASS)
    p.stripe(.0,-1.372,.254,.108,.381,FIBRE)
    p.bar(0.,-1.,-.162,0.,-4.724,-.162,.209,BRASS,12)
    for s in (-1,1):
        p.bar(s*.147,-1.313,-.226,s*.917,-.773,-.226,.099,BRONZE,8)
        p.bar(s*.37,-1.422,.04,s*.37,-4.788,.04,.064,STEEL,8)
        p.rect(s*1.19,0.,-.01,.181,.461,.531,BRONZE,.037,.063,BRASS)
        p.bar(s*1.014,.0,.0,s*1.265,.0,.0,.106,BRASS,12)
        with p.at(s*1.168,0.,.249):
            p.ring(.147,.147,.0,.181,STEEL,.022,12,BRASS)
            p.ring(.091,.091,.097,.061,BRASS,.021,10,GOLD)
            p.ink(.037,.037,.131,FIBRE,8)
    p.ring(1.223,.134,-.006,.224,BRONZE,.037,56,BRASS)
    p.ring(1.188,.065,.097,.055,INK,.011,56,STEEL)
    p.ink(1.18,.021,.127,GOLD,56)
    p.ink(1.119,.014,.106,FIBRE,56)
    # 量角标在固定框上。每隔十五度露出一枚切面不同的指针。
    for i,a in enumerate(circle(72)):
        with p.at(a=a):
            p.stripe(1.144,.0,.132,.112 if i%3==0 else .049,.026 if i%3==0 else .013,IVORY)
            if i%9==0:
                p.rect(1.204,.0,.049,.118,.152,.277,BRONZE,.024,.032,BRASS)
                p.stripe(1.228,.0,.196,.064,.047,GOLD_LINE)
    p.slab([(-.126,1.226),(.0,1.006),(.126,1.226),(.0,1.414)],.161,.119,BRASS,.022,GOLD)
    p.slab([(-.067,1.223),(.0,1.101),(.067,1.223),(.0,1.328)],.234,.042,FIBRE,.008,BRONZE)
    return p


def register():
    """双面星图的基板和外缘的七枚索引。每一面销阵与星图一同绕法线转动。"""
    p=Part("star_register")
    p.ring(1.072,1.072,-.046,.106,BRONZE,.028,56,BRASS,False)
    p.ring(1.023,.128,.021,.075,STEEL,.019,56,BRASS)
    p.ring(.931,.931,.019,.066,ENAMEL,.027,56,BRONZE)
    p.ink(.993,.012,.061,GOLD_LINE,56)
    p.ink(.867,.019,.055,BRASS,56)
    p.ink(.674,.011,.055,BRONZE,48)
    p.ink(.232,.011,.055,BRASS,24)
    for a in circle(7,pi*.5):
        with p.at(a=a):
            p.slab([(.821,.0),(.951,-.108),(1.06,.0),(.951,.108)],.062,.06,BRASS,.012,GOLD)
            p.slab([(.881,.0),(.953,-.061),(1.012,.0),(.953,.061)],.095,.02,FIBRE)
            for i in range(1,6):
                with p.at(a=i*tau/42):
                    p.stripe(.969,.0,.067,.084,.018,BRASS)
    for k in range(-3,4):
        p.stripe(.199*k,.0,.056,.008,1.291,BRONZE)
        p.stripe(.0,.199*k,.056,1.291,.008,BRONZE)
    return p


def tumbler():
    """每个星位一枚蓝钢衬套与带切面的活动销。"""
    p=Part("tumbler")
    p.ring(.084,.084,.0,.062,BRONZE,.012,8,BRASS,False)
    # 连到下一枚活销的拉线。刻度末端和跨缝的拉线都缩到星盘内侧。
    with p.at(a=pi*.25):
        p.rect(.141,.0,.015,.182,.044,.025,53,.007,.012,53,False)
    p.turn([(.067,.032,INK,.41),(.063,.051,STAR,.84),(.039,.068,STAR,1.12),(.0,.073,STAR,1.07)],8)
    return p


def carriage_pin():
    """承盘夹的转动轴颈。套圈正面有可见的双侧白陶止挡。"""
    p=Part("acorn")
    p.ring(.316,.316,-.015,.298,BRONZE,.041,16,BRASS)
    p.ring(.249,.129,.137,.062,STEEL,.019,16,GOLD)
    p.ink(.208,.035,.171,FIBRE,16)
    p.ring(.142,.142,.144,.148,BRASS,.039,10,GOLD)
    p.ring(.081,.081,.21,.051,INK,.013,8)
    p.ink(.059,.059,.238,FIBRE,8)
    for s in (-1,1):
        p.stripe(s*.266,.0,.149,.071,.071,IVORY)
    return p


def ruled_link():
    """每段平行尺的两根受力边中间开槽。局部 X 正方向长一米，连接相邻铰心。"""
    p=Part("alidade")
    p.rect(.5,.0,.0,.974,.284,.132,BRONZE,.026,.061,BRASS)
    p.rect(.5,.0,.07,.816,.153,.041,ENAMEL,.009,.058,STEEL)
    for s in (-1,1):
        p.rect(.5,s*.141,.041,.887,.053,.125,BRASS,.012,.017,GOLD)
        p.stripe(.5,s*.063,.093,.584,.013,GOLD_LINE)
    p.stripe(.5,.0,.095,.653,.057,FIBRE)
    for x in (.146,.854):
        p.rect(x,.0,.086,.061,.312,.093,BRONZE,.017,.017,BRASS)
        p.stripe(x,.0,.137,.039,.132,IVORY)
    return p


def yoke():
    """下梁托住两端的万向节，截面保持厚度。中心有双向离合的退让空间。"""
    p=Part("stirrup")
    p.rect(.0,.0,.0,.988,.26,.338,IRON,.042,.076,BRASS)
    for side in (-1,1):
        p.rect(side*.385,.113,.0,.169,.383,.309,BRONZE,.047,.064,BRASS)
        p.rect(side*.459,.167,.024,.071,.506,.247,STEEL,.033,.027,GOLD)
        p.rect(side*.253,-.141,.0,.247,.052,.247,BRASS,.014,.03,BRONZE)
        p.stripe(side*.268,.0,.172,.306,.069,FIBRE)
    return p


def strut():
    """局部 +Y 从滑靴伸到侧轴。对向连杆用相邻两层沟槽。"""
    p=Part("parallel_rod")
    p.rect(.0,.5,.0,.225,1.,.076,BRONZE,.016,.022,BRASS)
    p.stripe(.0,.5,.04,.099,.947,INK)
    p.stripe(.0,.5,.045,.036,.881,FIBRE)
    for i in (-1,1):
        p.rect(.108*i,.5,.0,.03,.963,.058,STEEL,.008)
    return p


def radius_arm():
    """摆过一象限的扇形齿板。内圈轮辐有细长的哥特式尖拱与明暗交替的珐琅。"""
    p=Part("octant")
    # 大弧尺的直边和中心轮刚接，短边沿正 X 指向测量端。
    arc=pi/2
    annulus(p,2.21,2.532,.197,0.,BRONZE,0.,arc,28,.047,BRASS)
    annulus(p,2.293,2.471,.037,.103,ENAMEL,.013,arc-.026,28,.009,GOLD)
    annulus(p,1.638,1.759,.136,0.,BRASS,.0,arc,22,.024,GOLD)
    annulus(p,.586,.842,.21,0.,BRONZE,.0,arc,14,.023,BRASS)
    p.ink(2.266,.023,.105,FIBRE,28,.006,arc-.012)
    p.ink(1.724,.042,.078,IVORY,22,.0,arc)
    for i in range(43):
        with p.at(a=i*arc/42):
            p.stripe(2.382,.0,.132,.186 if i%6==0 else (.112 if i%3==0 else .067),.026,IVORY if i%6==0 else BRASS)
            if i%2==0:
                p.rect(2.559,.0,.0,.17,.085,.155,STEEL,.016,.021,BRASS)
    for i in range(8):
        with p.at(a=i*arc/7):
            p.rect(1.411,.0,-.017,1.85,.069,.134,BRONZE,.012,.026,BRASS)
            p.stripe(1.229,.0,.062,.897,.024,GOLD)
            p.rect(2.194,.0,.0,.246,.103,.289,BRONZE,.016,.043,BRASS)
            p.stripe(2.194,.0,.151,.139,.046,FIBRE)
            if i==7: continue
            with p.at(a=arc/14):
                p.slab([(1.779,.0),(2.009,-.147),(2.242,.0),(2.009,.147)],.0,.103,STEEL,.022,BRASS)
                p.slab([(1.862,.0),(2.011,-.074),(2.176,.0),(2.011,.074)],.056,.034,ENAMEL,.011,BRASS)
                p.stripe(2.042,.0,.081,.178,.028,FIBRE)
                for flank in (-1,1):
                    p.bar(.74,.058*flank,.055,1.686,0.,.055,.024,BRASS,6)
    for i in (0,1):
        with p.at(a=arc*i):
            p.rect(1.403,.0,.0,2.257,.191,.253,BRONZE,.037,.073,BRASS)
            p.stripe(1.506,.0,.134,1.935,.064,FIBRE)
            p.rect(1.612,.0,.134,.091,.251,.071,STEEL,.013,.023,BRASS)
    p.ring(.641,.422,-.034,.285,IRON,.066,32,BRASS)
    p.ring(.496,.107,.101,.072,BRASS,.022,32,GOLD)
    p.ink(.384,.041,.113,FIBRE,32)
    p.bolts(.555,8,.115,.044,STEEL,pi*.125)
    return p


def clasp():
    """分度时夹稳承盘正反面的对开虎口。中间的亮针露在地板与铜框的接触线上。"""
    p=Part("navette")
    p.rect(0.,-.283,-.063,.623,.566,.135,BRONZE,.029,.064,BRASS)
    p.rect(0.,-.121,-.119,.404,.341,.153,IRON,.031,.053,BRASS)
    p.rect(.0,.027,-.219,.491,.119,.421,BRONZE,.026,.065,BRASS)
    p.rect(.0,.086,-.186,.368,.042,.289,STEEL,.013,.037,GOLD)
    for s in (-1,1):
        p.bar(s*.136,-.354,.012,s*.266,-.076,.012,.034,BRASS,8)
        p.bar(s*.194,.079,-.07,s*.194,.079,-.295,.043,BRASS,8,True)
    # 双唇的止滑齿压在釉面上，手爪的长边跨过承盘的金色外缘。
    for k in range(-2,3):
        p.bar(k*.071,.105,-.081,k*.071,.105,-.283,.021,FIBRE if k==0 else BRASS,6)
    return p


# 同一张星图用 48～52 号材料，占格地址由刀口内侧的局部坐标求得。
RIM, LEAF, PEARL, NIELLO, OPAL = range(48,53)


def clip_edge(polygon, axis, side, threshold):
    """按长方形的一条刀口裁开凸面。交点的法线、遮蔽和高度沿实际切边插值。"""
    out=[]
    prev=polygon[-1]
    a=(prev[axis]-threshold)*side
    for point in polygon:
        b=(point[axis]-threshold)*side
        if (a>0.) != (b>0.):
            f=a/(a-b)
            out.append(tuple(x+(y-x)*f for x,y in zip(prev,point)))
        if b<=0.:
            out.append(point)
        prev,a=point,b
    return out


class Intarsia(Part):
    """把整张镶嵌图纸按七乘七个独立铜框切开。切口处不共享任何顶点。"""
    def face(self,points,mat,ao=1.,norms=None):
        if norms is None:
            norms=[normal(*points[:3])]*len(points)
        shades=ao if isinstance(ao,(tuple,list)) else [ao]*len(points)
        rows=[]
        c,s=self.c,self.s
        for (x,y,z),(u,v,w),shade in zip(points,norms,shades):
            rows.append((self.x+x*c-y*s,self.y+x*s+y*c,self.z+z,
                         u*c-v*s,u*s+v*c,w,mat,shade*self.ao))
        x0,x1=min(r[0] for r in rows),max(r[0] for r in rows)
        y0,y1=min(r[1] for r in rows),max(r[1] for r in rows)
        for i in range(round(x0/2.588),round(x1/2.588)+1):
            for j in range(round(y0/1.77),round(y1/1.77)+1):
                if max(abs(i),abs(j))>3: continue
                fragment=rows
                for axis,center,half in ((0,i*2.588,1.124),(1,j*1.77,.737)):
                    for side in (-1,1):
                        if fragment:
                            fragment=clip_edge(fragment,axis,side,center+side*half)
                at=len(self.verts)
                self.verts.extend(fragment)
                for k in range(1,len(fragment)-1):
                    self.ids.extend((at,at+k+1,at+k))


def rete():
    """七瓣盘的镂空游网。每块嵌条直接装进第四次落座时位于此处的承盘。"""
    p=Intarsia("rete")
    # 齿圈半径 3.64，滚轮半径 .52，描针偏心 1.308。定轮内缘恰容七只滚轮。
    # z = (R-r) exp(it) + d exp(-6it)，一条不断线的内旋轮线形成七个交叠的拱。
    curve=[]
    for a in circle(420):
        x=3.12*cos(a)+1.308*cos(6*a)
        y=3.12*sin(a)-1.308*sin(6*a)
        dx=-3.12*sin(a)-7.848*sin(6*a)
        dy=3.12*cos(a)-7.848*cos(6*a)
        n=hypot(dx,dy)
        curve.append((x,y,dy/n,-dx/n))
    # 退火金、黑镶边和中心白银丝共有一个压印截面，避免缩远时露出断口。
    for i,(x,y,nx,ny) in enumerate(curve):
        u,v,ux,uy=curve[i-1]
        shoulder=.092+.018*cos(7*tau*i/len(curve))
        ribbon=[(-shoulder,.063),(-.067,.08),(-.046,.093),(-.016,.098),(.016,.098),(.046,.093),(.067,.08),(shoulder,.063)]
        for k,mat in enumerate((NIELLO,RIM,LEAF,PEARL,LEAF,RIM,NIELLO)):
            width,z=ribbon[k]
            w,h=ribbon[k+1]
            p.face([(x+nx*width,y+ny*width,z),(u+ux*width,v+uy*width,z),
                    (u+ux*w,v+uy*w,h),(x+nx*w,y+ny*w,h)],mat)
    p.ring(5.372,.424,.069,.028,NIELLO,.012,140,RIM,False)
    p.ink(5.346,.035,.085,LEAF,140)
    p.ink(5.283,.018,.085,LEAF,140)
    p.ink(5.019,.026,.085,PEARL,140)
    p.ink(4.816,.041,.071,LEAF,126)
    p.ink(4.738,.014,.073,RIM,126)
    p.ring(1.544,.164,.079,.038,RIM,.016,56,LEAF,False)
    p.ink(1.483,.051,.099,PEARL,56)
    p.ink(1.266,.052,.078,LEAF,56)
    p.ring(.954,.254,.072,.024,NIELLO,.008,56,RIM,False)
    p.ink(.871,.066,.087,OPAL,56)
    p.ink(.755,.021,.087,LEAF,56)
    for i,a in enumerate(circle(168)):
        with p.at(a=a):
            p.stripe(5.161,.0,.087,.24 if i%6==0 else (.137 if i%3==0 else .073),.034 if i%6==0 else .018,PEARL if i%6==0 else LEAF)
            if i%3==0:
                p.stripe(1.107,.0,.071,.293 if i%6==0 else .162,.036,RIM)
    for a in circle(7):
        with p.at(a=a):
            # 景泰蓝嵌片从小孔指向同一个焦点，间隙仍能看到倍率色釉。
            p.slab([(2.384,.0),(3.312,-.34),(4.73,.0),(3.312,.34)],.066,.032,RIM,.014,LEAF,False)
            p.slab([(2.633,.0),(3.351,-.228),(4.416,.0),(3.351,.228)],.083,.022,NIELLO,.009,LEAF,False)
            p.slab([(2.824,.0),(3.386,-.11),(4.144,.0),(3.386,.11)],.095,.019,OPAL,.008,LEAF,False)
            with p.at(x=3.425,z=.105):
                p.ring(.213,.213,0.,.049,LEAF,.021,16,PEARL,False)
                p.ink(.142,.142,.026,OPAL,12)
                p.ink(.066,.066,.029,PEARL,12)
            with p.at(a=pi/7):
                p.slab([(1.609,.0),(2.104,-.122),(4.489,.0),(2.104,.122)],.067,.026,LEAF,.011,RIM,False)
                p.stripe(2.444,.0,.084,1.404,.036,PEARL)
                for side in (-1,1):
                    with p.at(3.969,side*1.202,a=-side*pi*.5):
                        p.ink(1.077,.032,.076,LEAF,20,-.182,1.672)
    # 两侧的轨道尺。月相进位时最外一列的星点会从另一侧的接缝接回来。
    for a in (.0,pi):
        with p.at(a=a):
            p.stripe(6.958,.0,.079,3.078,.047,LEAF)
            for side in (-1,1):
                for radius in (6.443,7.661):
                    p.ink(radius,.033,.077,RIM,36,.0 if side==1 else -.777,.777)
                for i in range(4):
                    with p.at(7.764,1.77*i*side,a=pi*.25 if i%2 else 0.):
                        if i==0 and side<0: continue
                        p.ink(.372,.034,.072,LEAF,22)
                        p.stripe(0.,0.,.075,.921,.05,RIM)
                        p.stripe(0.,0.,.077,.05,.947,LEAF)
                        p.ring(.151,.151,.077,.041,OPAL,.016,10,PEARL,False)
    return p


def quadrant_parts():
    yield limb()
    yield register()
    yield tumbler()
    yield carriage_pin()
    yield ruled_link()
    yield yoke()
    yield strut()
    yield radius_arm()
    yield clasp()
    yield rete()
