"""钟楼的铸铁花窗、传动塔、吊运线和热工层。长度单位米。"""
from gears import *


def arch():
    """沿外墙排列的铸铁窗格。立面 24 × 60，保留前后多层的窗台和拱肋。"""
    p = Part('apse')
    p.rect(0,0,-3.,24.24,60.2,1.2,ASH)
    p.rect(0,0,-2.25,20.,55.,.92,LENS,.13,.91,IRON)
    p.rect(0,-3.,-1.632,17.65,39.,.4,SKY)
    p.ring(8.83,8.83,-1.827,.34,SKY,n=48,full=False)
    for y in [-25.,23.,27.]:
        p.rect(0,y,-.38,24.21,1.56,2.461,IRON,.157,trim=STEEL)
        p.rect(0,y+.768,.518,24.21,.226,1.237,BRASS,.06)
        p.rect(0,y-.465,.96,24.21,.129,.18,AMBER)
    for sign in [-1.,1.]:
        x=sign*10.91
        p.rect(x,0.,-.34,2.61,60.15,3.076,INK,.221,.325,BRONZE)
        for x2 in [x-.716,x+.716]:
            p.bar(x2,-30.,1.27,x2,30.,1.27,.327,STEEL,10)
        p.rect(x,0.,1.153,.89,60.,.68,BRONZE,.129)
        p.stripe(x,0.,1.512,.117,60.,GOLD_LINE)
        for y in [-22.,-17.,4.,10.,17.,24.]:
            p.rect(x,y,1.13,2.87,1.,1.724,BRASS,.137)
    for i in range(-4,5):
        x=i*2.128
        h=sqrt(9**2-x*x)
        top=6.7+h
        p.rect(x,(-23.+top)/2,-.94,.252,23.+top,.832,INK,.05)
        if i%2==0:
            p.rect(x,(-23.+top)/2,-.323,.478,23.+top,.481,BRONZE,.066,trim=BRASS)
    for y in range(-21,8,5):
        p.rect(0.,y,-1.153,18.83,.212,.368,IRON)
        if y in (-16,-1):
            p.rect(0.,y,.01,19.11,.469,.635,IRON,.08,trim=BRONZE)
    for y in [5.,14.]:
        with p.at(y=y):
            p.turn([(9.84,-1.4,INK,.55),(9.84,.25,BRONZE,1.),(9.622,.45,BRASS,1.),
                    (9.077,.45,IRON,.91),(8.764,.215,BRONZE,.8),(8.764,-1.4,IRON,.6)],44,sweep=pi)
            p.ink(9.35,.081,.469,GOLD_LINE,40,sweep=pi)
    # 圆形花窗，外圈的三叶轮廓与远处主轮呼应。
    with p.at(0.,13.45,.39):
        p.ring(8.97,1.02,-.18,.716,INK,.182,56,BRONZE)
        p.ring(6.932,6.932,-.523,.396,LENS,n=48)
        p.ring(6.287,.273,-.03,.375,BRONZE,.045,52,BRASS)
        for a in circle(12):
            with p.at(a=a):
                p.rect(3.474,0,0.,7.,.157,.223,IRON)
                with p.at(5.027):
                    p.ink(1.33,.185,.13,BRASS,14)
        p.ring(2.4,2.4,.04,.475,IRON,.095,36,BRONZE)
        p.ink(1.92,.197,.288,ICE,32)
    return p


def shaft():
    p = Part('column')
    # 贯通楼层的机架 6 × 30；中部是接入主轴的抛光双杆。
    p.rect(0,0,-1.97,6.,30.01,3.29,INK,.24,trim=IRON)
    for sign in [-1,1]:
        x=sign*2.828
        p.rect(x,0.,-.455,.85,30.,4.,IRON,.097,trim=STEEL)
        for offset in [-.88,.88]:
            p.bar(x,-15.,offset,x,15.,offset,.42,BRONZE,10)
        p.bar(1.739*sign,-15.,.84,1.739*sign,15.,.84,.443,STEEL,12)
        p.rect(x,0.,1.584,.207,30.,.29,BRONZE,.046)
        p.rect(x,0.,1.75,.053,30.,.052,AMBER)
    p.bar(0.,-15.,.38,0.,15.,.38,1.239,BRASS,20)
    p.rect(0.,0.,1.63,.243,30.,.18,INK)
    p.stripe(0.,0.,1.729,.108,30.,ICE)
    for y in [-13.,-7.,7.,13.]:
        p.rect(0.,y,-.264,6.591,1.249,4.573,BRONZE,.156,trim=BRASS)
        p.rect(0.,y,2.021,5.841,.475,.288,STEEL,.072)
    p.rect(0.,0.,.346,6.954,10.,3.59,IRON,.298,1.,BRONZE)
    p.ring(3.871,3.871,2.345,1.114,BRONZE,.224,32,BRASS)
    p.ring(3.182,.54,2.866,.543,STEEL,.132,32,GOLD)
    p.bolts(2.944,12,3.15,.104,GOLD)
    p.ring(2.432,2.432,3.897,3.,IRON,.18,24,BRONZE)
    p.ring(2.162,2.162,5.607,.845,BRASS,.092,24)
    return p


def rails():
    """上轨在后，下轨在前。中间留有绞车通道。"""
    p = Part('rail')
    for z in (-.84,.84):
        for y in (-.433,.433):
            p.rect(0,y,z,20.,.21,.296,BRONZE,.046,trim=BRASS)
            p.stripe(0,y-.02,z+.154,20.,.038,GOLD_LINE)
        for k in range(20):
            with p.at(k-9.5,0,z,(-1)**k*.812):
                p.rect(0.,0.,0.,.131,1.262,.155,STEEL)
    for i in range(5):
        x=4.*i-8
        p.rect(x,.438,.0,.373,.418,2.156,IRON,.047)
        p.rect(x,-.542,0.,.26,.268,2.152,INK)
        p.rect(x,-.631,1.087,.176,.138,.093,AMBER)
    return p


def chain():
    p = Part('chain')
    for i in range(4):
        with p.at(0.,i*1.5-2.25,0.):
            if i%2==0:
                for s in [-1,1]:
                    p.rect(.391*s,0.,0.,.21,1.479,.25,STEEL,.035,trim=BRASS)
                    p.turn([(.549,-.12,IRON,.7),(.549,.12,STEEL,.9),(.311,.12,BRASS,1.),(.311,-.12,IRON,.55)],9,sweep=pi*s)
            else:
                for s in [-1,1]:
                    p.bar(0.,-.656,.384*s,0.,.656,.384*s,.133,BRONZE,8)
                    p.bar(0.,.656*s,-.416,0.,.656*s,.416,.169,BRASS,8)
    return p


def crystal(name, mat, size=1.):
    p = Part(name)
    # 非等高斜切晶尖，棱线用窄面引出高光。
    n=6
    angles = circle(n,pi/6)
    base = [(cos(a)*size,-size*(1.01+.18*sin(a*2)),sin(a)*size) for a in angles]
    cap = [(cos(a)*size,size*(1.16+.21*sin(a)),sin(a)*size) for a in angles]
    peak = (.153*size,2.31*size,-.108*size)
    tail = (-.22*size,-2.37*size,.2*size)
    for j in range(n):
        i=j-1
        p.face([cap[j],base[j],base[i],cap[i]],mat,(1.,.59,.53,1.))
        p.face([cap[j],cap[i],peak],mat,(.87,.81,1.285))
        p.face([base[i],base[j],tail],mat,(.76,.7,1.389))
        for a,b in [(base[i],cap[i]),(cap[i],peak),(base[i],tail),(cap[i],cap[j]),(base[i],base[j])]:
            p.bar(*a,*b,.016*size,ICE if mat==GEM else AMBER,4)
    return p


def cage():
    """车轮、钳爪、两道计时卡箍和保护框围出中部原晶。"""
    p = Part('lift')
    p.rect(0.,.06,0.,2.373,.67,2.211,INK,.109,.264,BRASS)
    for s in [-1,1]:
        with p.at(.81*s,.241,1.174):
            p.ring(.437,.437,0,.408,IRON,.07,24,BRASS)
            p.ring(.281,.281,.186,.112,BRASS,.043,16,GOLD)
        p.bar(.715*s,-.179,0.,.715*s,-1.879,0.,.119,BRASS,10)
        p.bar(1.442*s,-2.578,0.,1.442*s,-7.276,0.,.101,BRONZE,8)
        p.bar(1.441*s,-2.577,0.,.697*s,-1.777,0.,.139,BRASS,8)
        p.bar(1.441*s,-7.276,0.,.668*s,-8.038,0.,.142,BRASS,8)
    for y in [-1.82,-7.931]:
        p.rect(0.,y,0.,1.899,.607,1.991,IRON,.136,.186,BRASS)
        p.rect(0.,y,1.,.767,.156,.061,ICE)
    for y in [-2.498,-7.24]:
        for y0,r,m in [(-.19,1.59,BRONZE),(0,1.733,BRASS),(.17,1.56,STEEL)]:
            p.bar(0.,y+y0-.084,0.,0.,y+y0+.084,0.,r,m,12,True)
    return p


def kiln():
    """敞口熔炉。法线朝上的液面在高机位可见。"""
    p = Part('kiln')
    p.turn([(0.,-5.,IRON,.44),(3.42,-5.,BRONZE,.61),(5.712,-3.64,BRASS,.74),
            (7.132,2.,IRON,.8),(7.49,2.1,BRASS,1.),(7.49,3.,BRONZE,.93),
            (6.366,3.,GOLD,1.),(6.013,.92,HOT,1.),(0.,.92,HOT,1.)],48)
    for a in circle(20):
        with p.at(a=a):
            p.slab([(-.411,-6.51),(.411,-6.51),(.611,-6.263),(-.611,-6.263)],-.627,5.454,BRONZE,.066,BRASS)
            p.rect(0.,-6.583,-.889,.254,.18,3.665,HOT)
    p.ring(7.229,.501,-.262,.548,IRON,.083,48,BRASS)
    p.ring(7.405,.462,1.382,.268,AMBER,.045,48,GOLD)
    for s in (-1,1):
        p.bar(5.78*s,0.,-.053,9.518*s,0.,-.053,1.466,STEEL,16,True)
    return p


def duct():
    p=Part('duct')
    p.bar(0,0,-5,0,0,5,1.,BRONZE,16)
    for z in [-4.69,4.69]:
        p.ring(1.24,.52,z,.548,STEEL,.085,16,BRASS)
        p.bolts(1.116,8,z+.274,.074,BRASS)
    p.ring(1.05,.17,3.927,.124,AMBER,n=24)
    return p


def hall_parts():
    yield arch()
    yield shaft()
    yield rails()
    yield chain()
    yield crystal('gem',GEM)
    yield crystal('ingot',ORE)
    yield cage()
    yield kiln()
    yield duct()
    # 线束、热流与刻度均由相同的轴向网格按实际尺寸拉伸。
    for name, mat in [('rod',STEEL),('gold_rod',BRASS),('stream',HOT),('laser',ICE),('spine',INK)]:
        p = Part(name)
        p.bar(0.,-.5,0.,0.,.5,0.,1.,mat,12,True)
        yield p
