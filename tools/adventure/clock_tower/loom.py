"""织布机。束腰寇蛛。用正交弧线在连贯釉面上嵌入十三颗红宝石与沙漏金边。"""
from math import cos, sin, pi, tau
from jewels import (Part, circle, polar, shell, pipe, prism, crown, unit, SHALE, STEEL, GOLD, LIGHT,
                    INK, RED, WINE, FIRE, BLUE, SILK, IRIS, BONE, ENAMEL)


def hook(p, points, widths, bright=BONE, dull=STEEL, edge=GOLD):
    """沿口器或腕节的弯曲中线连续铣出刀刃和两条退刀面。"""
    prev=None
    for i,c in enumerate(points):
        v,w=points[max(0,i-1)],points[min(i+1,len(points)-1)]
        dx,dy,dz=unit(*(b-a for a,b in zip(v,w)))
        ax=unit(-dy,dx,0.) if abs(dz)<.97 else unit(0.,-dz,dy)
        ay=(dy*ax[2]-dz*ax[1],dz*ax[0]-dx*ax[2],dx*ax[1]-dy*ax[0])
        r=widths[i]
        section=[(1.,0.),(.713,.44),(.44,.64),(-.44,.54),(-.97,.116),(-1.,0.),
                 (-.782,-.33),(-.41,-.531),(.406,-.489),(.788,-.253)]
        rail=[tuple(x+r*(h*a+k*b) for x,a,b in zip(c,ax,ay)) for h,k in section]
        if prev:
            for j,tint in enumerate((edge,dull,bright,bright,bright,edge,dull,dull,ENAMEL,dull)):
                p.face([prev[j-1],prev[j],rail[j],rail[j-1]],tint,
                       (.62 if i==1 else .94,.76 if i==1 else .96,.96,1.))
        else: p.face(rail,ENAMEL)
        prev=rail
    p.face(rail[::-1],edge)


def lancet_optics():
    # 双曲玻璃仪，最内层有受瞳孔光圈遮蔽的灯丝。
    p=Part("ocellus")
    p.turn([(.52,-.393,INK,.44),(1.031,-.339,ENAMEL,.84),(1.118,-.076,GOLD,.88),
            (1.11,.029,STEEL,.91),(1.041,.081,GOLD,1.),(.96,.127,INK,.67),
            (.82,.136,IRIS,.64),(.832,.211,FIRE,.94),(.786,.234,INK,.84),
            (.766,.242,24,1.),(.71,.332,24,1.),(.576,.442,24,1.),
            (.43,.516,24,1.),(.25,.557,24,1.),(.0,.574,24,1.)],36)
    for i,a in enumerate(circle(14,pi/14)):
        with p.at(a=a):
            p.rect(.97,.0,.134,.102,.037,.054,LIGHT if i%2 else IRIS,.006)
    yield p
    p=Part('occluder')
    # 上眼片和下眼片由同一根连杆驱动，束光之前先收拢。
    for j in range(12):
        a,b=pi*j/12.,pi*(j+1)/12.
        p.face([(.931*cos(a),.947*sin(a),.373),(.931*cos(b),.947*sin(b),.373),
                (.812*cos(b),.639*sin(b),.527),(.812*cos(a),.639*sin(a),.527)],ENAMEL)
        p.bar(.963*cos(a),.683*sin(a),.52,.963*cos(b),.683*sin(b),.52,.044,GOLD,5)
    yield p


def egg_point(a,b,offset=.0):
    """长轴为 X，偏心纬线使靠近腹柄一侧收尖，尾侧丰圆。"""
    u=sin(a)
    v=cos(a)
    r=v*(1.+.159*u)
    dr=-u*(1.+.159*u)+.159*v*v
    n=unit(-dr/1.215,v*cos(b)/1.064,v*sin(b)/1.09)
    return ((1.215*u+offset*n[0],r*1.064*cos(b)+offset*n[1],
             r*1.09*sin(b)+offset*n[2]),n)


def mosaic(p,trace,material,ao=1.):
    """相邻两条曲线上贴合的嵌条，解析法线连续地绕过背腹。"""
    for r1,r2 in zip(trace,trace[1:]):
        quad=[r1[0],r2[0],r2[1],r1[1]]
        p.face([q[0] for q in quad],material,ao,[q[1] for q in quad])


def ruby(p,x,y,scale):
    """点状珐琅从镜面轻微凸起，金箔绕边，外缘压入卵壳。"""
    band=[]
    for rad,hue,h in [(1.2,ENAMEL,.005),(1.03,GOLD,.023),(.921,LIGHT,.032),
                      (.85,INK,.024),(.729,IRIS,.041),(.517,25,.053),(.12,25,.061),(.0,RED,.06)]:
        row=[egg_point(x+scale*rad*cos(a),y+scale*rad*sin(a)/max(.51,cos(x)),h) for a in circle(18)]
        if band:
            seam=list(zip(band,row))
            mosaic(p,seam+[seam[0]],hue)
        band=row


def abdomen(p):
    """白金梭腹。首尾藏入金属槽，中间的釉面保持整块可读。"""
    for j in range(36):
        a=-pi/2+j*pi/36.
        b=a+pi/36.
        material=ENAMEL if j<8 or j>=32 else BONE
        ring=[(egg_point(a,t),egg_point(b,t)) for t in circle(56)]
        mosaic(p,ring+[ring[0]],material,.75+.25*min(1.,j/11.))
    for a,w,hue in [(-1.055,.064,STEEL),(-.939,.032,GOLD),(-.828,.089,GOLD),(-.791,.012,LIGHT),
                    (-.738,.011,ENAMEL),(1.016,.023,GOLD),(1.105,.034,INK),(1.19,.076,GOLD)]:
        ring=[(egg_point(a-w*.5,t,.012),egg_point(a+w*.5,t,.012)) for t in circle(52)]
        mosaic(p,ring+[ring[0]],hue)
    # 釉壳上方沿脊线抬起窄金边，尾部的重叠甲叶向前插进槽中。
    for i in range(10):
        b=pi/2+(i+.5)*tau/10
        seam=[]
        for j in range(30):
            t=j/29.
            a=-1.169+2.498*t
            center=b-.092*sin(a*3.62+.49)
            w=.008+.082*abs(sin(a))**5
            seam.append((egg_point(a,center-w,.01),egg_point(a,center+w,.01)))
        mosaic(p,seam,ENAMEL)
        pipe(p,[u[0][0] for u in seam],.014,GOLD,6)
        for top in [False,True]:
            leaf=[]
            for j in range(17):
                t=j/16.
                a=(1.342-1.022*t) if top else (-1.237+.837*t)
                center=b+.178-.18*sin(t*2.46)
                w=.012+.229*(max(.0,sin(pi*(t*.782+.219)))**.652)
                relief=.017+.082*(1.-t)
                leaf.append((egg_point(a,center-w,relief),egg_point(a,center+w,relief)))
            mosaic(p,leaf,GOLD if top else ENAMEL)
            pipe(p,[u[1][0] for u in leaf],.02,LIGHT,6)
            pipe(p,[u[0][0] for u in leaf],.015,GOLD,6)
            if top:
                pipe(p,[egg_point(1.214-.799*t/12.,b+.124-.214*sin(t*.181),.094-.004*t)[0]
                        for t in range(13)],.037,ENAMEL,6)
    for side in [-1,1]:
        for i in range(3):
            a=-.402+.441*i
            ruby(p,a,pi/2+side*(.589+.074*cos(3.6*a)),[.069,.097,.071][i])
            ruby(p,a-.054,pi/2+side*1.914,[.059,.092,.064][i])
    ruby(p,-.617,pi/2,.064)
    # 护框从壳内铣出，框心的红玻璃依照沙漏两端向中腰连续收细。
    for ring,mat,relief in [(.465,INK,.015),(.411,LIGHT,.031),(.371,GOLD,.041),(.285,ENAMEL,.053)]:
        tape=[]
        for j in range(45):
            u=(j-22)/22.
            a=.088+(.55+.425*ring)*u
            w=ring*(max(.0,1.-u*u)**.52)*(.549+.699*abs(u))
            tape.append((egg_point(a,pi/2-w,relief),egg_point(a,pi/2+w,relief)))
        mosaic(p,tape,mat)
    for side in (-1,1):
        path=[]
        for j in range(23):
            u=j/22.
            a=.077+side*u*.537
            w=.022+.244*u**1.82
            path.append((egg_point(a,pi/2-w,.061),egg_point(a,pi/2+w,.061)))
        mosaic(p,path,25)
        for k in (0,1):
            pipe(p,[row[k][0] for row in path],.023,LIGHT,7)
        pipe(p,[egg_point(.077+side*.537,pi/2+.351*(t-7)/7.,.063)[0] for t in range(15)],.038,GOLD,7)
    for s in (-1,1):
        for k in range(3):
            pipe(p,[(1.082,s*.061,.0),(1.204,s*.158,.113*(k-1)),(1.376,s*.133,.112*(k-1)),
                    (1.421,s*.078,.098*(k-1))],.055 if k==1 else .034,ENAMEL if k==1 else GOLD,8)


def cuirass(p):
    """腿基集中在扁平头胸甲腹面，背面顺势开四条嵌金槽。"""
    shell(p,-.009,.0,-.061,.792,.644,.479,ENAMEL,32,17,.787)
    shell(p,-.047,.0,.085,.746,.608,.439,SHALE,36,16)
    shell(p,.689,.0,-.05,.471,.276,.242,INK,22,11)
    for j in range(5):
        shell(p,.656+j*.078,.0,-.04,.072,.27-.027*sin(j*.7),.219,
              GOLD if j%2==0 else STEEL,16,9)
    for s in (-1,1):
        for j,(x,y) in enumerate([(-.462,.41),(-.177,.536),(.137,.532),(.42,.414)]):
            shell(p,x,y*s,-.089,.177,.202,.177,INK,14,9)
            shell(p,x,y*s,-.057,.153,.198,.159,GOLD,16,9)
            span=[.041,.107,.092,.078][j]
            shape=[]
            for i in range(14):
                t=i/13.
                v=.074+t*(y-.024)
                b=x*(.51+.49*t)-.184*(1.-t)
                w=.027+span*max(0.,sin(pi*t))**.783+.028*t
                z=.093+.442*max(.01,1.-((b+.047)/.75)**2-(v/.64)**2)**.5
                n=unit(.0,s*t*.48,.81)
                shape.append((((b-w,s*v,z+.05*t),n),((b+w,s*v,z+.05*t-.014),n)))
            # 外层瓷铠保持面向母曲面的高光，窄金条只沿分模线。
            mosaic(p,shape,BONE if j!=2 else STEEL)
            pipe(p,[u[0][0] for u in shape],.019,GOLD,6)
        pipe(p,[(-.706,s*.196,.223),(-.531,s*.379,.336),(-.328,s*.489,.297),
                (.0,s*.591,.23),(.392,s*.492,.156),(.636,s*.277,.129)],.028,GOLD,7)


def faceplate(p):
    """红色透镜位于低矮的黑瓷额前，螯肢位于其下，触肢短于步足。"""
    shell(p,.0,.015,.0,.679,.428,.473,INK,38,20)
    shell(p,.0,.093,-.04,.653,.385,.424,ENAMEL,34,17)
    for s in (-1,1):
        pipe(p,[(.0,.264,.386),(.193*s,.293,.366),(.37*s,.246,.325),
                (.531*s,.209,.231),(.626*s,.116,.103),(.642*s,.0,-.021)],.026,GOLD,7)
        pipe(p,[(.0,.352,.237),(.163*s,.381,.214),(.331*s,.351,.164),
                (.513*s,.279,.085),(.604*s,.211,-.066)],.052,BONE,9)
        shell(p,.463*s,-.148,.183,.169,.179,.164,STEEL,16,10)
        pipe(p,[(.438*s,-.189,.22),(.599*s,-.118,.473),(.698*s,-.161,.648),
                (.687*s,-.342,.747),(.548*s,-.399,.816)],.048,ENAMEL,8)
        shell(p,.696*s,-.162,.643,.061,.067,.078,GOLD,12,7)
        hook(p,[(.691*s,-.339,.744),(.596*s,-.41,.832),(.442*s,-.396,.91)],
             [.063,.052,.002],GOLD,ENAMEL,LIGHT)
        shell(p,s*.322,.182,.385,.053,.048,.052,IRIS,12,8)
    pipe(p,[(.0,.43,-.129),(.0,.467,.059),(.0,.383,.289),(.0,.263,.406)],.025,LIGHT,7)


def spindle(p,sections,bow,arc,skin):
    """按弧线插值足节半径。外侧是黄铜和白瓷，内侧露出深色的连续腱鞘。"""
    previous=[]
    n=18
    for z,r,hue in sections:
        row=[]
        y=bow*sin(pi*z)
        x=arc*sin(2.*pi*z)
        for a in circle(n):
            c,s=cos(a),sin(a)
            row.append(((x+r*c,y+r*s*.94,z),unit(c,s,.0)))
        if previous:
            for i in range(n):
                front=sin(tau*(i-.5)/n)
                q=[previous[i-1],previous[i],row[i],row[i-1]]
                mat=hue
                if hue==26:
                    mat=ENAMEL if front<-.26 else GOLD if front<.17 else skin
                    if i==5 and z<.71:
                        mat=LIGHT if skin==GOLD else STEEL
                p.face([t[0] for t in q],mat,.684+.293*min(1.,z*8.),[t[1] for t in q])
        previous=row


def train(p,r,n,depth):
    """开窗轮片，齿顶和齿槽分别高于、低于节圆半个模数。"""
    m=r/n
    p.ring(r-1.48*m,r*.167,-.5*depth,depth,GOLD,.039*r,n*2,LIGHT)
    crown(p,r-1.7*m,-.38*depth,n,3.23*m,.76*depth,GOLD,LIGHT)
    p.ring(r*.394,r*.209,-depth*.6,depth*1.2,ENAMEL,.028*r,n,GOLD)
    for a in circle(6):
        with p.at(a=a):
            p.bar(.241*r,.0,.0,.803*r,.149*r,.0,r*.059,GOLD,7)
    for s in (-1,1):
        p.bar(.0,.0,.0,.0,.0,s*depth*.841,r*.27,GOLD,12,True)
        p.bar(.0,.0,s*.841*depth,.0,.0,s*.979*depth,r*.134,INK,9,True)


def chronometer(p):
    """腹甲下侧是真正开窗的船钟。凸缘提供细接触影；表盘仅在贴镜时完全露出。"""
    p.turn([(.0,-.183,INK,.46),(.83,-.201,ENAMEL,.47),(.894,-.108,GOLD,.95),
            (.889,-.043,LIGHT,.97),(.859,-.014,INK,.66),(.846,.061,GOLD,.88),
            (.808,.079,LIGHT,1.),(.769,.064,ENAMEL,.93),(.736,.052,INK,.91),
            (.651,.061,STEEL,.69),(.626,.092,GOLD,.96),(.611,.071,LIGHT,.97),
            (.589,.037,ENAMEL,.82),(.558,.016,WINE,.64),(.374,.019,INK,.74),
            (.128,.033,ENAMEL,.68),(.0,.045,GOLD,.93)],64)
    p.ring(.591,.019,.044,.028,GOLD,.007,52,LIGHT)
    p.ring(.762,.084,.065,.031,BONE,.006,56)
    for j,a in enumerate(circle(60)):
        with p.at(a=a):
            p.rect(.729 if j%5 else .706,.0,.093,.047 if j%5 else .108,
                   .009 if j%5 else .018,.014,ENAMEL,.002)
            if j%5==0:
                p.bar(.779,.0,.053,.779,.0,.087,.018,INK,9,True)
                p.bar(.779,.0,.085,.779,.0,.095,.008,LIGHT,8,True)
    # 护桥从刻度内圈伸向中芯，两边分别露出快慢轮。
    for a in circle(3,pi/6):
        with p.at(a=a):
            p.slab([(.072,-.05),(.28,-.044),(.49,-.091),(.589,-.162),
                    (.618,-.018),(.547,.031),(.39,.034),(.182,.017),(.06,.063)],.168,.057,STEEL,.012,GOLD)
            p.bar(.207,-.01,.203,.501,-.046,.203,.009,LIGHT,6)
            shell(p,.548,-.068,.201,.031,.031,.016,GOLD,12,7)
    p.ring(.133,.078,.212,.062,GOLD,.013,23,LIGHT)
    shell(p,.0,.0,.272,.063,.063,.032,IRIS,15,8)
    for a in circle(8,pi/8):
        with p.at(a=a):
            p.slab([(.86,-.031),(.913,-.105),(.958,-.05),(.986,.0),
                    (.933,.074),(.862,.077)],-.104,.108,ENAMEL,.014,GOLD)
            p.bar(.89,.0,.0,.928,.0,.026,.021,LIGHT,8)


def escapements():
    p=Part('kneel')
    train(p,.172,18,.054)
    yield p
    p=Part('pin')
    train(p,.172*2/3,12,.047)
    yield p
    p=Part('sternum')
    # 观察窗下透出的黑钢胸壳，四对足窝都接回同一根动力轴。
    p.turn([(.0,-.261,INK,.57),(.506,-.155,ENAMEL,.63),(.504,-.048,GOLD,.93),
            (.466,.031,STEEL,.84),(.406,.046,INK,.76),(.342,.052,LIGHT,.83),
            (.328,.073,ENAMEL,.76),(.278,.053,GOLD,.89),(.166,.055,INK,.72),(.0,.072,INK,.74)],37)
    for s in (-1,1):
        for j,(x,y) in enumerate([(-.462,.41),(-.177,.536),(.137,.532),(.42,.414)]):
            with p.at(x,y*s,-.217):
                shell(p,.0,.0,.0,.161,.164,.126,ENAMEL,14,9)
                p.ring(.109,.041,.091,.063,GOLD,.011,14,LIGHT)
                shell(p,.0,.0,.147,.046,.046,.014,STEEL,11,6)
            pipe(p,[(x,s*y,-.13),(x*.83,s*y*.831,-.014),(x*.67,s*y*.583,.046)],.033,GOLD,6)
            pipe(p,[(x-.064,s*y,-.13),(x*.83-.031,s*y*.831,-.014),(x*.67-.041,s*y*.583,.036)],.015,STEEL,6)
        for j in range(4):
            x=.12*j-.19
            p.bar(x,-.364*s,.002,x,-.479*s,-.19,.017,ENAMEL,7)
    yield p
    p=Part('chronometer')
    chronometer(p)
    yield p
    p=Part('lancet')
    p.slab([(-.156,-.023),(.327,-.023),(.389,-.074),(.623,.0),
            (.389,.074),(.327,.023),(-.156,.023)],.0,.032,IRIS,.008,LIGHT)
    p.bar(-.16,.0,.018,.446,.0,.018,.011,GOLD,6)
    yield p


def loom_parts():
    p=Part("dragline")
    p.bar(.0,.0,.0,.0,.0,1.,.017,27,6)
    yield p
    yield from lancet_optics()
    yield from escapements()
    p=Part('arachne')
    cuirass(p)
    yield p
    p=Part('egg')
    abdomen(p)
    yield p
    p=Part('fascia')
    faceplate(p)
    yield p
    p=Part('rose_case')
    # 腹部两侧的游丝窗共用局部切线系。固定桥板压在金表圈上，齿盘藏在桥板下方。
    p.turn([(.0,-.114,INK,.57),(.498,-.121,ENAMEL,.49),(.462,-.014,GOLD,.81),
            (.451,.038,ENAMEL,.73),(.419,.067,LIGHT,.93),(.394,.076,GOLD,.98),
            (.38,.064,ENAMEL,.72),(.374,.003,STEEL,.57),(.311,.007,INK,.63),
            (.231,.013,WINE,.76),(.0,.006,ENAMEL,.67)],44)
    for i,a in enumerate(circle(36)):
        with p.at(a=a):
            p.bar(.391,.0,.068,.421,.0,.079,.012 if i%3==0 else .006,INK,6)
    for a in circle(3,-.319):
        with p.at(a=a):
            p.slab([(.021,-.026),(.252,-.044),(.375,-.104),(.411,-.047),(.416,.056),
                    (.292,.026),(.028,.024)],.093,.028,ENAMEL,.008,LIGHT)
            p.bar(.119,.0,.106,.397,-.043,.106,.009,GOLD,6)
            shell(p,.361,.0,.126,.022,.024,.017,LIGHT,9,6)
    p.ring(.112,.067,.102,.067,GOLD,.008,22,LIGHT)
    shell(p,.0,.0,.159,.047,.047,.027,IRIS,12,8)
    yield p
    p=Part('rose_train')
    p.ring(.289,.062,.034,.066,GOLD,.008,34,LIGHT)
    p.ring(.231,.012,.049,.042,ENAMEL,.004,27)
    crown(p,.281,.041,29,.051,.052,GOLD,LIGHT)
    for a in circle(7):
        with p.at(a=a):
            p.bar(.036,.0,.069,.212,.077,.069,.019,GOLD,6)
    path=[((.044+.131*j/79.)*cos(.272*j),(.044+.131*j/79.)*sin(.272*j),.049) for j in range(80)]
    pipe(p,path,.008,LIGHT,5)
    yield p
    p=Part('escapement')
    # 钟芯藏在甲壳中心，螺丝和外圈固定，镂空扇叶在腹中收丝时依次开合。
    p.ring(.182,.071,.0,.052,ENAMEL,.011,28,GOLD)
    p.ring(.15,.019,.021,.041,LIGHT,.007,28)
    for a in circle(8):
        with p.at(a=a):
            p.bar(.036,.0,.061,.118,.052,.053,.012,GOLD,6)
            p.bar(.16,.0,.032,.16,.0,.053,.008,LIGHT,6,True)
    shell(p,.0,.0,.071,.047,.047,.025,IRIS,14,7)
    yield p
    p=Part('coxa')
    p.turn([(.128,-.121,INK,.47),(.201,.162,ENAMEL,.72),(.19,.279,GOLD,.87),
            (.166,.367,STEEL,.96),(.144,.696,BONE,.93),(.143,.733,LIGHT,.96),
            (.138,.798,GOLD,.92),(.108,.833,INK,.69),(.106,.952,ENAMEL,.83),
            (.04,1.023,INK,.54)],16)
    yield p
    p=Part('femur')
    spindle(p,[(-.027,.063,INK),(.018,.123,ENAMEL),(.059,.126,GOLD),(.071,.131,LIGHT),
               (.111,.138,ENAMEL),(.158,.144,26),(.201,.139,26),(.308,.127,26),
               (.43,.113,26),(.567,.103,26),(.712,.094,26),(.829,.096,26),(.872,.092,GOLD),
               (.907,.101,STEEL),(.959,.107,ENAMEL),(1.013,.081,INK)],.048,-.009,BONE)
    # 对膝关节供力的两条铜丝卧在沟槽内，远景合并为一条稳定的细金线。
    for s in (-1,1):
        pipe(p,[(s*r,.031*sin(z*pi),z) for z,r in [(.132,.144),(.276,.14),(.48,.127),
                  (.672,.114),(.797,.096),(.916,.107)]],.013,27,6)
    yield p
    p=Part('patella')
    spindle(p,[(-.09,.083,INK),(.026,.123,ENAMEL),(.196,.133,GOLD),
               (.32,.134,LIGHT),(.661,.117,GOLD),(.798,.108,ENAMEL),(.901,.089,STEEL),
               (1.057,.087,ENAMEL)],.017,.0,GOLD)
    yield p
    p=Part('tibia')
    spindle(p,[(-.031,.047,INK),(.052,.098,ENAMEL),(.082,.094,GOLD),
               (.116,.096,LIGHT),(.179,.099,26),(.276,.093,26),(.437,.084,26),(.592,.074,26),
               (.741,.069,26),(.834,.071,ENAMEL),(.891,.079,GOLD),(.914,.078,INK),
               (.961,.089,STEEL),(1.032,.067,ENAMEL)],.043,.014,BONE)
    for s in (-1,1):
        pipe(p,[(s*.092,.012,.182),(s*.091,.057,.418),
                (s*.076,.054,.674),(s*.069,.027,.837)],.009,27,5)
    yield p
    p=Part('metatarsus')
    spindle(p,[(-.021,.042,INK),(.018,.093,ENAMEL),(.037,.092,GOLD),
               (.072,.091,LIGHT),(.119,.079,ENAMEL),(.256,.073,26),(.398,.062,26),
               (.535,.054,26),(.646,.051,26),(.776,.045,26),(.901,.041,ENAMEL),
               (.932,.053,GOLD),(1.021,.039,INK)],.063,.0,ENAMEL)
    for j in range(4):
        z=.183+j*.102
        # 贴伏的细梳毛只在轮廓处露出尖端。
        prism(p,(.036,-.021,z),(.104-j*.008,-.084,z+.082),.008,ENAMEL,GOLD)
    yield p
    p=Part('harpoon')
    spindle(p,[(-.06,.018,INK),(.012,.053,ENAMEL),(.109,.049,GOLD),
               (.251,.046,ENAMEL),(.526,.039,INK),(.762,.034,STEEL),
               (.892,.03,GOLD),(1.,.001,ENAMEL)],.042,.0,ENAMEL)
    hook(p,[(.0,.02,.689),(.0,-.004,.834),(.0,-.081,.898),(.0,-.106,.886)],
         [.032,.024,.019,.002],GOLD,ENAMEL,LIGHT)
    yield p
    p=Part('ratchet')
    # 膝盖只有一枚横穿足节的低矮轴承；关节的外轮廓由腿的弯度决定。
    shell(p,.0,.0,.0,.132,.119,.112,INK,16,10)
    for s in (-1,1):
        p.bar(.0,.0,s*.073,.0,.0,s*.112,.104,GOLD,16,True)
        p.bar(.0,.0,s*.112,.0,.0,s*.134,.076,ENAMEL,14,True)
        p.bar(.0,.0,s*.131,.0,.0,s*.139,.049,LIGHT,12,True)
        p.bar(.0,.0,s*.139,.0,.0,s*.15,.024,INK,10,True)
    yield p
    p=Part('chelicera')
    shell(p,.0,.0,.113,.137,.16,.211,ENAMEL,16,11)
    shell(p,.032,.017,.177,.129,.158,.201,STEEL,16,9)
    hook(p,[(.032,.031,.294),(.076,.0,.416),(.052,-.041,.55),(-.034,-.072,.675),(-.172,-.121,.749)],
         [.131,.109,.077,.047,.002],BONE,ENAMEL,GOLD)
    pipe(p,[(.0,.116,.117),(.053,.139,.213),(.076,.078,.391),
            (.053,.051,.47),(.021,-.001,.556)],.022,GOLD,6)
    yield p
