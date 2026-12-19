"""六翼的原型。羽片、颈圈、眼睑和分度环均为真实曲面，羽轴与眼睑的局部坐标随网格一起交付。"""
from math import cos, sin, tau, pi, sqrt, atan2
from random import Random
from jewels import (Part, circle, unit, jewel, GOLD, LIGHT, COPPER, INK, WINE, FIRE, BLUE,
                    STAR, ENAMEL, HEAVEN, pipe, BONE)


def quad(p, rows, i, j):
    """按规律的纹理坐标焊接，避免从每个片元反求羽毛的长轴。"""
    corners = [rows[i][j], rows[i+1][j], rows[i+1][j+1], rows[i][j+1]]
    offset = len(p.verts)
    for pos, norm, uv in corners:
        p.verts.append((*pos, *norm, *uv))
    p.ids.extend((offset, offset+2, offset+1, offset, offset+3, offset+2))


def unit_between(a,b):
    return unit(*(y-x for x,y in zip(a,b)))


def cross(a,b):
    return unit(a[1]*b[2]-a[2]*b[1], a[2]*b[0]-a[0]*b[2], a[0]*b[1]-a[1]*b[0])


def surface(p, rows):
    """相邻截面之间的连续切平面，羽面细微凹凸不在共边上产生硬折线。"""
    for i, row in enumerate(rows):
        for j, (pos, _, uv) in enumerate(row):
            tangent = unit_between(rows[max(0,i-1)][j][0], rows[min(len(rows)-1,i+1)][j][0])
            side = unit_between(row[max(0,j-1)][0], row[min(len(row)-1,j+1)][0])
            row[j] = (pos,cross(tangent,side),uv)
    for i in range(len(rows)-1):
        for j in range(len(rows[i])-1):
            quad(p,rows,i,j)


def vane(p, start, tip, curve, width, depth, roll, key, steps=12, soft=False):
    """一支有中空羽轴和弧形羽瓣的羽毛。根部厚、左右两瓣错开，窄侧承风。"""
    x0,y0,z0 = start
    dx,dy,dz = (e-s for s,e in zip(start,tip))
    length = max(.001,sqrt(dx*dx+dy*dy))
    tx,ty = dx/length,dy/length
    nx,ny = -ty,tx
    # 羽轴两边的倒圆剖面。末端的细裂口令两侧羽支在轮廓上可区分。
    cross_section = (-1.,-.82,-.43,-.05,.0,.048,.48,.862,1.) if steps>=11 else (-1.,-.48,.0,.46,1.)
    rows = []
    for i in range(steps+1):
        t = i/steps
        s = t*(1.-t)*4.
        w = width*(.007+max(.0,sin(pi*(.069+t*.931)))**(.543 if soft else .647))*(.773+.409*t)
        spine = curve*s+width*.068*sin(key+3.*pi*t)*t*t
        theta = roll*(t-.17)
        slope = (curve*4.*(1.-2.*t))/length
        fx,fy = unit(tx+nx*slope,ty+ny*slope,.0)[:2]
        line=[]
        for j,u in enumerate(cross_section):
            side = u*(.91+.084*cos(key*.91)) if u<0 else u
            chip = .0
            if abs(u)>.99 and steps>=11 and i in (steps-2,steps-5,steps-9,steps-14):
                chip = width*.392*max(.0,sin(key*16.437+i*15.469+j*6.3))
                side *= 1.-.377*max(.0,cos(3.*key+i*18.93+j*4.3))
            d = side*w*cos(theta)
            notch = (.21*u*u+.027*abs(u))*width*(1.-t)+chip
            px = x0+dx*t+nx*spine-fy*d-fx*notch
            py = y0+dy*t+ny*spine+fx*d-fy*notch
            pz = z0+dz*t+depth*s+side*w*sin(theta)
            pz += w*(.242*(1.-u*u)+.172*(1.-abs(u))+.052*max(.0,1.-abs(u)*21.))
            # UV.x 表示到羽轴的有符号距离；UV.y 包含独立羽序和纵向位置。
            line.append(((px,py,pz),None,(u,key*2.+t)))
        rows.append(line)
    surface(p,rows)


def shoulder(k,x):
    """三根折形翼骨。眼窝在肩胛外缘，折线后的长羽自然垂落。"""
    t = x/4.85
    y = .112+(.782,1.026,.569)[k]*sin(t*pi*.873)-(.226,.473,.372)[k]*t*t
    z = .187-.37*t*t+.088*sin(4.5*t)
    return x,y,z


def orbit(k, x):
    """随肩骨收窄的双层眶上嵴。远端的落羽有真实的凸起和前缘厚度。"""
    t = x/(3.63,5.34,2.86)[k]
    r = (.369,.564,.38)[k]*max(.084,1.-t*.791)*(.982+.028*sin(x*23.4))
    p,q,z=shoulder(k,x)
    return p,q+.076,z+.343,r*.964


def ridge(p,k,rng):
    """翼的前缘由胸甲内向外生长。根部为带褶的封闭套筒，顺着眼窝收至翼尖。"""
    length=(3.63,5.34,2.86)[k]
    def cross_section(x,a):
        u=max(0.,min(1.,(x+.947)/1.308))
        u=u*u*(3.-2.*u)
        span=min(1.,max(.0,(x+.947)/.467))
        xx,y,z,r=orbit(k,max(x,.0))
        y=y-(1.-u)*.113
        z=z+.086-.078*(1.-u)
        radius=(r*1.309+(.083,.073,.036)[k]*(1.-max(.0,x/length))) * u
        radius+= (.742,.785,.697)[k]*(1.-u)
        radius*=sqrt(max(.001,span*(2.-span)))
        radius*=min(1.,max(.006,(length-x)/.24))**.48
        rib=.069*sin(8.*a-.527*x)+.036*sin(13.*a+x*2.97)
        bulge=.073*cos(6.52*x+.425*cos(3.*a))+.027*sin(5.*a+x*5.422)
        radius*=1.+rib+bulge
        return x,y+radius*cos(a),z+radius*.857*sin(a)
    steps=141
    slices=56
    rows=[]
    for i in range(steps+1):
        x=-.947+(length+.947)*i/steps
        row=[]
        for j in range(slices+1):
            a=tau*j/slices
            row.append((cross_section(x,a),None,(2.,j/slices)))
        rows.append(row)
    surface(p,rows)
    # 相邻金丝贴着肋骨穿行，进入眼窝的区间会随软骨向后凹陷。
    for n in range(5):
        # 用骨面的两条切向建立截面标架。嵌线两侧沉入骨面，反射沿脊连续移动。
        nodes=[]
        faces=[]
        for i in range(steps+1):
            x=-.536+(length+.349)*i/steps
            a=.121+n*.725+.217*sin(x*3.437+n)+.077*cos(x*11.+n)
            nodes.append(cross_section(x,a))
            dl=unit_between(cross_section(x-.001,a),cross_section(x+.001,a))
            da=unit_between(cross_section(x,a-.001),cross_section(x,a+.001))
            faces.append(cross(da,dl))
        rows=[]
        for i,(pt,face) in enumerate(zip(nodes,faces)):
            axis=unit_between(nodes[max(i-1,0)],nodes[min(steps,i+1)])
            across=cross(axis,face)
            rise=cross(across,axis)
            t=i/steps
            width=(.012 if n%3 else .019)*(.931+.097*sin(21.31*t+n))
            width*=min(1.,.031+11.14*t,.021+19.306*(1.-t))**.61
            row=[]
            for b in range(9):
                theta=pi*b/8.
                h=width*(.917*sin(theta)-.287)
                w=width*1.147*cos(theta)
                q=tuple(o+s*w+r*h for o,s,r in zip(pt,across,rise))
                row.append((q,None,(3. if n%2 else 4.,t)))
            rows.append(row)
        surface(p,rows)
    # 两侧的短羽从翼骨里长出来，前一列的尖压住后一列的根，翼骨不裸露。
    for band in range(4):
        sign=1 if band%2 else -1
        count=(19,21,23,27)[band]
        for h in range(count):
            t=(h+rng.uniform(.0,.364))/count
            x=-.542+(length+.026)*t
            angle=(.238 if band<2 else .788)+rng.uniform(-.127,.146)
            a=angle if sign==1 else pi-angle
            bx,by,bz=cross_section(x,a)
            s=1.-t*.557
            base=(bx-.217,by-.151*sign,bz-.139)
            drift=rng.uniform(.206,.48) if band<2 else rng.uniform(.035,.264)
            end=(bx+rng.uniform(.445,.85)*s,by+drift*sign*s,bz+rng.uniform(.113,.316)*s)
            vane(p,base,end,-.058*sign,rng.uniform(.119,.19)*s,.088,
                 rng.uniform(-.413,.581),164+(h+band*7)%64,8,True)


def folio(p, start, end, width, bow, arc, twist, seq, rng):
    """折回来的金页。中间提起，出梢沿羽的方向撕裂，背面露出纸筋。"""
    dx,dy,dz = (a-b for a,b in zip(end,start))
    ux,uy,_=unit(dx,dy,.0)
    roll = rng.uniform(-.697,.381)
    fall = rng.uniform(-.1,.27)
    split = [rng.uniform(.003,.149) for _ in range(11)]
    rows=[]
    for i in range(19):
        line=[]
        for j in range(11):
            u = j/5.-1.
            q = i/18.
            t = q-q**8*(.034*abs(u)+split[j])
            s = 4.*t*(1.-t)
            a = twist*t+roll
            breadth = width*(.814+.171*sin(t*4.113))*u
            fold = breadth*cos(a)+s*bow+.064*t*sin(t*11.13+seq*.417)
            x = start[0]+dx*t-uy*fold
            y = start[1]+dy*t+ux*fold
            z = start[2]+dz*t+arc*s+breadth*sin(a)+fall*t*t
            z += .05*sin(14.*t+.567*seq)+.069*sin(8.*t+u+seq)*s
            z += width*(.197*abs(u)+.167*u*u*s+.124*sin(u*3.+.619*seq))
            line.append(((x,y,z),None,(u,2.*seq+t)))
        rows.append(line)
    surface(p,rows)


def psalter(p,k,ends):
    """约五分之一的飞羽与金属经页穿插。根部向外卷，大部分断口只在转身时显出。"""
    rng = Random(3027+k)
    starts = (1,4,6,8,10,12,13)
    for j,i in enumerate(starts):
        r=i/(len(ends)-1)
        x,y,z=shoulder(k,4.1*(1.-r)+.086)
        ax,ay=ends[i]
        for h in range(2):
            t=(.821 if h else .626)+rng.uniform(-.021,.175)
            sx,sy=x-.153,y-.316
            side = (1 if h else -1)*rng.uniform(.03,.34)
            ex,ey=x+(ax-x)*t+side,y+(ay-y)*t+rng.uniform(-.453,.053)
            # 翼下的弧压回肩骨，留下带状缝隙；外侧的残页牵在倒数第二根初级羽上。
            leaf = (.201 if not h else .105)+rng.uniform(-.056,.036)
            local_z=z+rng.uniform(.157,.371)
            if h:
                local_z-=.291
            length=rng.uniform(-.238,.232)
            folio(p,(sx,sy,z+.114),(ex,ey,local_z),leaf,
                  rng.uniform(-.197,.187),length,rng.uniform(-1.181,1.345),240+j*2+h,rng)


def crook(p):
    """腕骨后沿一段变曲率圆弧转向。羽轴与两侧羽支共同弯曲，悬垂的末端仍沿原来的切线生长。"""
    bent=[]
    for x,y,z,u,v,w,a,b in p.verts:
        h=max(0.,x-2.87)
        bend=.209*h
        radius=1./.209-y
        # 弧长方向上远离曲率中心的部分稍有拉伸，法线使用逆转置。
        spine=u/(1.-y*.209) if h>0 else u
        axis=unit(spine*cos(bend)-v*sin(bend),v*cos(bend)+spine*sin(bend),w)
        bent.append((x-h+radius*sin(bend),y+radius*(1.-cos(bend)),z,*axis,a,b))
    p.verts=bent


def arch(p,k):
    """把最初的平面羽带绕翼骨向身后卷曲；顺着横截面扭转，法线使用相同微分。"""
    def volume(x,y):
        drop=y-shoulder(k,x)[1]
        return -.05*drop*drop+.112*drop*sin(x*1.318)+.116*x*sin(.684*x-1.285)
    corrected=[]
    for x,y,z,u,v,w,a,b in p.verts:
        slope=(volume(x+.003,y)-volume(x-.003,y))/.006
        tangent=(volume(x,y+.003)-volume(x,y-.003))/.006
        axis=unit(u-slope*w,v-tangent*w,w)
        corrected.append((x,y,z+volume(x,y),*axis,a,b))
    p.verts=corrected


def wing(k):
    p = Part(('canticle','mantle','mourning')[k])
    rng = Random(218833+k)
    # 主羽从外向内叠压，三对翼分别向上张开、盖住躯干和拖向塔底。
    ends = (
        [(8.15,1.661),(7.893,1.256),(8.28,.477),(7.64,-.192),(7.514,-.898),
         (7.068,-1.72),(6.143,-2.174),(5.793,-2.766),(4.974,-2.716),(4.823,-3.197),
         (3.767,-2.889),(3.146,-2.528),(2.156,-2.298),(1.704,-1.836),(.903,-1.528)],
        [(8.476,-2.47),(8.177,-3.276),(8.461,-4.198),(7.792,-3.934),(7.673,-4.93),
         (6.985,-4.764),(6.197,-5.224),(5.724,-4.461),(4.916,-4.664),(4.364,-4.217),
         (3.948,-4.345),(3.382,-3.432),(2.663,-3.091),(2.223,-2.597),(1.484,-2.719),
         (.893,-2.394),(.382,-2.237)],
        [(7.325,1.23),(7.076,.65),(7.352,.136),(6.55,-.497),(6.714,-1.046),
         (6.21,-1.589),(5.591,-1.894),(5.19,-2.086),(4.56,-2.317),(3.895,-2.287),
         (3.112,-2.1),(2.417,-1.746),(1.756,-1.541),(1.239,-1.416),(.647,-1.184)]
    )[k]
    count = len(ends)
    from plumage import barb, relic_feathers
    fibres=Random(24153+171*k)
    for i,(x,y) in enumerate(ends):
        t = i/(count-1)
        sx,sy,sz = shoulder(k,4.127*(1.-t)+.136)
        lift = (.259,.769,.21)[k]*(1.-t)**2
        arc = (.081,.241,.053)[k]+lift-.284*t+rng.uniform(-.062,.079)
        tip = (x+rng.uniform(-.176,.134),y+rng.uniform(-.179,.165),
               -.925+.526*sin(t*4.51)+.296*sin(i*1.263)+rng.uniform(-.138,.109))
        depth=-.06+rng.random()*.188
        width=(.351+.127*sin(t*pi))*(1.-.379*t)
        vane(p,(sx,sy-.163,sz-.387+.016*i),tip,arc,width,depth,
             rng.uniform(-.647,.38),i+1,27)
        if i<10:
            barb(p,surface,tip,(sx,sy-.163,sz-.387+.016*i),i+1,arc,depth,width,fibres)
    # 大覆羽和中覆羽。中心高，两边垂落，几圈根部彼此遮住。
    for layer in range(3):
        qty = (18,21,24)[layer]
        for i in range(qty):
            t = min(1.,max(.0,(i+rng.uniform(-.24,.24))/(qty-1)))
            x,y,z = shoulder(k,(.178+4.336*(1.-t))*(1.-.073*layer))
            j = min(count-2,int(t*(count-1)))
            f = t*(count-1)-j
            dx,dy = (a*(1.-f)+b*f for a,b in zip(ends[j],ends[j+1]))
            radius = (.752,.531,.347)[layer]+rng.uniform(-.047,.045)
            angle = .251+.301*(1.-t)
            u = x+(dx-x)*radius+rng.uniform(-.061,.061)
            v = y+(dy-y)*radius+(.034,.101,.101)[layer]+rng.uniform(-.064,.064)
            # 外侧先越过掌骨再向下，排除平直的羽毛切面。
            v += (1.-t)**2*(.26,.555,.119)[k]
            q = z-.318+.29*layer+.2*t
            vane(p,(x-angle,y-.137,q),(u,v,q-.23+rng.uniform(-.073,.193)),
                 (.116,.198,.09)[k]*(1.-t)-.134*t,
                 (.319,.261,.211)[layer]*(1.16-.399*t),.071+rng.uniform(.0,.052),
                 rng.uniform(-.356,.433),20+layer*26+i,13 if layer==0 else 10,True)
    # 短肩羽顺着腕骨向外铺开，填满小眼后方；轮廓不沿机械圆弧走。
    for layer in range(2):
        for i in range(23):
            t = (i+rng.random()*.247)/22.
            x,y,z = shoulder(k,.124+4.267*(1.-t))
            s = 1.13-t*.362
            up = layer==1
            lift = rng.uniform(.032,.287) if up else rng.uniform(-.553,-.289)
            vane(p,(x-.248,y-.082,z+.228+.166*layer+t*.113),
                 (x+s*rng.uniform(.429,.788),y+lift+.066*sin(t*36.),z+.38+.13*layer),
                 rng.uniform(-.068,.084),(.15+.026*rng.random())*s,.061,
                 rng.uniform(-.486,.472),102+layer*23+i,7,True)
    # 远端稀疏、羽根较紧密的游离长羽，局部卷起露出羽背。
    for i in range(9):
        x,y=ends[i]
        bx,by,bz=shoulder(k,3.91-.211*i)
        tip=(x+rng.uniform(-.106,.417),y+rng.uniform(-.393,.214),rng.uniform(-.932,.062))
        vane(p,(bx,by-.372,bz-.161),tip,(.164,.483,-.041)[k]+rng.uniform(-.119,.216),
             rng.uniform(.05,.107),.174,rng.uniform(-.763,.665),155+i,18)
    relic_feathers(p,k,surface)
    ridge(p,k,rng)
    psalter(p,k,ends)
    if k==2:
        crook(p)
    arch(p,k)
    return p


def throat():
    """胸腔的覆羽与下垂颈圈。眼球后的背板只在侧旋时显出。"""
    p = Part('ruff')
    from plumage import relic_feathers
    relic_feathers(p,3,surface)
    rng = Random(16383)
    for row in range(4):
        count = (67,58,47,43)[row]
        for i in range(count):
            a = (i+rng.uniform(-.31,.31))*tau/count
            x,y = cos(a),sin(a)
            r = (1.46,.996,.846,.642)[row]
            z = (-.782,-.341,.103,.498)[row]
            # 上缘的羽冠向两侧分，中间的下垂羽更像拖到胸口的头巾。
            droop = max(.0,-y)
            extent = r+(.707,.858,.819,.895)[row]+rng.uniform(-.12,.146)
            reach = (.617+.853*droop**4)*(1.-row*.127)
            end = (x*extent*1.104,y*extent*.887-reach*droop+.126*abs(x),
                   z+.376+.205*y+rng.uniform(-.091,.117))
            vane(p,(x*r,y*r*.752,z),end,rng.uniform(-.093,.171)*x,
                 rng.uniform(.139,.223),.027,rng.uniform(-.472,.436),
                 2+i+row*71,9,True)
    return p


def covert(p):
    """贴着眶缘向泪角生长的短绒。每片羽根埋入外眦，末端顺着筋膜向后扫，角膜和运动眼睑完全留空。"""
    rng=Random(123712)
    for layer,(count,steps) in enumerate(((65,8),(93,8),(127,7))):
        radius=(1.047,.977,.898)[layer]
        height=(.403,.493,.566)[layer]
        for j in range(count):
            a=(j+rng.uniform(-.291,.29))*tau/count
            cs,sn=cos(a),sin(a)
            l=rng.uniform(.73,1.361)*(1.-.341*abs(cs)**3)
            # 眼睑的外覆盖羽向两端生长，越靠近两眦越细长，内圈的外缘接住下一层。
            width=(.119,.082,.057)[layer]*rng.uniform(.761,1.197)
            reach=(.424,.314,.243)[layer]*l
            glide=-.463*sin(2.*a)+.071*sin(5.*a)+rng.uniform(-.053,.048)
            arch=rng.uniform(.079,.197)*(.914+.138*layer)
            curl=rng.uniform(-.044,.028)
            # 泪角两边的覆羽沿睑缘分成两簇，绕过开口再交叠。斜角观察时也看不到羽根的断面。
            corner=abs(cs)**8
            hem=(1. if sn>0. else -1.)*cs*corner
            z0=height-.151*abs(cs)**7-.044*sn-.074*corner
            arch*=1.-.154*corner
            width*=1.-.16*corner
            rows=[]
            for k in range(steps+1):
                t=k/steps
                angle=a+glide*t+hem*(.121+.064*layer)*(1.-t*t)
                span=radius+reach*t+curl*t*t+.031*sin(6.*a+1.2*layer)*t+.03*rng.random()*t**3
                line=[]
                for side in (-1.,-.437,.0,.479,1.):
                    u=side*width*max(.0001,sin(t*pi))**.602
                    q=angle+u/span
                    x,y=cos(q),sin(q)
                    d=span-.13*abs(u)
                    dx=x*d*(1.+.127*abs(x)**3)
                    dy=y*d*(.979-.167*abs(x)**3)+.033*x
                    dz=z0+4.*t*(1.-t)*arch-(.361,.254,.171)[layer]*t*t
                    dz+=width*(.267*(1.-side*side)+.19*(1.-abs(side)))+.117*u*sin(6.*a)
                    # 最外层的羽梢在外眦后卷，给横翼第一枚眼杯留空。沿羽轴弯折后再求法线。
                    border=max(0.,abs(dx)-1.119)
                    arc=min(1.,abs(dy)/.792)
                    recess=border*(1.-arc*arc*(3.-2.*arc))
                    dx-=x*recess*(.438+.256*t)
                    dx+=x*corner*(.072+.034*t)
                    dz+=.079*corner*t-recess*.298*t
                    # 羽梢掠过泪角之后折入侧翼床，留出眼球的完整球面。
                    canthus=max(.0,1.-abs(dy-.016*x)/.148)
                    dx+=x*max(0.,1.222-abs(dx))*canthus*corner
                    line.append(((dx,dy,dz),None,(5.5+side*.443,t)))
                rows.append(line)
            surface(p,rows)


def socket(p,master):
    """闭合眼窝。前唇、泪沟、向翼骨收紧的骨柱连续绕眼一周，侧移时显出真实厚度。"""
    # 轮廓和上下眼睑沿同一球面，最内圈藏在睑后，外层依次压住睑边、金线和短绒。
    stations=[(.866,.391),(.921,.431),(.958,.46),(.982,.472),
              (1.003,.463),(1.032,.444),(1.059,.425),(1.077,.391),(1.085,.354),
              (1.086,.311),(1.097,.277),(1.123,.208),(1.133,.184),(1.136,.146),
              (1.129,.133),(1.14,.074),(1.135,-.032),(1.091,-.341),(.923,-.687),
              (.673,-.862),(.413,-.943),(.14,-.985),(.001,-.993)]
    n=144 if master else 28
    indices=range(len(stations)) if master else (0,2,4,6,8,9,12,14,16,17,19,22)
    rows=[]
    for j in indices:
        row=[]
        r,z=stations[j]
        u=j/(len(stations)-1)
        for i in range(n+1):
            a=i*tau/n
            x,y=cos(a),sin(a)
            # 外眼角刻出容纳泪腺的低窝。三个方向的筋向每侧上、中、下翼根汇合。
            apse=abs(x)**3
            pleats=sin(19.*a+.53*sin(6.*a))**4
            broad=cos(6.*a+.6*sin(2.*a))
            tie=sin(pi*min(1.,max(.0,(u-.286)*1.493)))**2
            radius=r+tie*(.067*broad+.031*pleats)
            qx=x*radius*(1.+.147*apse+.017*abs(x)**18*(1.-u))
            qy=y*radius*(.987-.127*apse)+(.031*x-.011*x*x)*(1.-u)
            qz=z+.095*apse-.184*abs(x)**12
            if master:
                qz-=.144*abs(x)**16*max(.0,1.-u*1.42)
            qz+=.023*pleats*tie+.041*broad*tie
            row.append(((qx,qy,qz),None,(3.+u,i/n)))
        rows.append(row)
    surface(p,rows)


def pectoral():
    """胸腹与六翼起点组成同一片闭合的肋壳，眼窝后颈嵌入中央凹面。"""
    p=Part('pectoral')
    rings=[(.001,.28),(.31,.526),(.493,.619),(.629,.647),(.792,.587),
           (.875,.43),(.953,.307),(1.01,.218),(1.062,-.178),(1.019,-.364),
           (.941,-.482),(.839,-.619),(.647,-.728),(.445,-.823),(.113,-.853),(.001,-.861)]
    rows=[]
    for j,(r,z) in enumerate(rings):
        row=[]
        for i in range(145):
            a=tau*i/144.
            x,y=cos(a),sin(a)
            surge=cos(6.*a+.317*sin(2.*a))
            fan=.066*max(.0,surge)**3+.037*surge
            flute=cos(30.*a+.687*sin(a*6.)+1.8*r)
            w=r*(1.+r**3*(fan-.043)+.018*flute)
            px=x*w*2.242
            py=y*w*(2.134-.217*y)
            pz=z*1.785+.034*flute*r+.119*r*surge-.394*y*r
            row.append(((px,py,pz),None,(4.+j/16.,i/144.)))
        rows.append(row)
    surface(p,rows)
    return p


def eye_shell(name,n,m,strips):
    """在单位球上造眼睑，眼裂两端的张角小于中央。眼睑形变沿球面的经线移动。"""
    p=Part(name)
    equator=[]
    for i in range(n+1):
        a = i*pi/n
        row=[]
        for j in range(m+1):
            b = -pi+tau*j/m
            x,y,z = -cos(a),sin(a)*sin(b),sin(a)*cos(b)
            bulge = .077*max(.0,1.-(x*x+y*y)/.286)**2 if z>.0 else 0.
            row.append(((x,y,z+bulge),(x,y,z),(.0,.0)))
        equator.append(row)
    for i in range(n):
        for j in range(m):
            quad(p,equator,i,j)
    # 内唇、结膜、卷边和眉骨。顶点着色器按相同球半径算睁闭时的弧长，避免穿眼。
    for side in (1.,-1.):
        rows = []
        for i in range(n+1):
            a = i*pi/n
            x = -cos(a)
            row=[]
            for u in strips:
                angle = .554+1.52*u
                s = 1.05+.148*sin(pi*u)
                row.append(((x*s,sin(a)*sin(angle)*s*side,sin(a)*cos(angle)*s),
                            (x,sin(a)*sin(angle)*side,sin(a)*cos(angle)),(side*(1.+u),x)))
            rows.append(row)
        for i in range(n):
            for j in range(len(strips)-1):
                quad(p,rows,i,j)
    from plumage import brows
    main=name=='living_eye'
    socket(p,main)
    brows(p,quad,main)
    if main:
        covert(p)
    return p


def cowl():
    """眼窝外的一圈披羽。根部插在骨圈后方，顺两侧长向肩胛，不穿过眼睑。"""
    p = Part('cowl')
    rng=Random(4734)
    for layer in range(3):
        n=(46,63,59)[layer]
        for i in range(n):
            a=tau*(i+rng.uniform(-.22,.25))/n
            x,y=cos(a),sin(a)
            side=abs(x)
            radius=(1.776,1.858,1.943)[layer]
            root=(x*radius*(1.+.114*side**3),y*radius*.796,-.716+.213*layer)
            # 冠羽分向两旁。泪角下的短羽沿胸腔垂落，留出通向侧翼的槽口。
            axis=a-.671*x*y+.103*sin(11.*a)+rng.uniform(-.043,.041)
            trail=(.948,.659,.468)[layer]*rng.uniform(.746,1.171)*(1.-.373*side**5)
            z=-.563+.219*layer-.233*side**2+rng.uniform(-.131,.067)
            end=(root[0]+cos(axis)*trail,root[1]+sin(axis)*trail*(.731-.123*y)-.18*max(.0,-y),z)
            vane(p,root,end,rng.uniform(-.037,.03)-.058*side*y,
                 rng.uniform(.162,.213)*(1.-layer*.119),.126,
                 rng.uniform(-.64,.56),i+1+72*layer,9,True)
    return p


def circlet():
    """围绕神座的空心大圆。十三座眼杯占据向光一弧；每六刻之间留一枚反向游标。"""
    p=Part('witness_belt')
    radius=14.148
    for r,w,z,d,m,c in [(radius,.161,0.,.221,INK,GOLD),(radius+.067,.084,0.,.159,COPPER,LIGHT),
                         (radius+.112,.025,.0,.034,GOLD,LIGHT)]:
        p.ring(r,w,z,d,m,.009,312,c)
    for side in (-1,1):
        p.ring(radius,.068,side*.114,.038,GOLD,.011,312,LIGHT)
        p.ring(radius-.154,.064,side*.131,.035,INK,.007,312,LIGHT)
        p.ring(radius-.204,.026,side*.132,.053,LIGHT,.007,312,GOLD)
    for i,a in enumerate(circle(156,-pi*.5)):
        with p.at(a=a):
            x=radius+.086
            rise=.216 if i%12==0 else .068
            for v in (-1,1):
                p.bar(x-.324,.0,v*.104,x+0.009,.0,v*.104,.02,COPPER,4)
                p.bar(x-.047,.0,v*.115,x-.047,.0,v*(.12+rise),.017,GOLD,4)
            # 背光一侧闭合的铸金眼睑。中间一弧保留真正的深眼窝。
            if i%2==1:
                p.bar(x,.0,-.097,x,.0,.097,.023,LIGHT,5)
                continue
            if 12<i<144:
                p.bar(x,-.219,.0,x+.058,.0,.079,.021,LIGHT,4)
                p.bar(x,.219,.0,x+.058,.0,.079,.021,LIGHT,4)
                p.bar(x,-.219,.0,x+.058,.0,-.079,.024,GOLD,4)
                p.bar(x,.219,.0,x+.058,.0,-.079,.024,GOLD,4)
                continue
            size=.143+.033*cos(i*tau/12)
            # 前缘向眼角渐尖，朝外倾的三层睑缘在受光处各露一条极细的高光。
            for level,mat in enumerate((COPPER,BONE,GOLD)):
                chord=1.691+.221*level
                for signum in (-1.,1.):
                    pts=[]
                    for j in range(15):
                        t=j/14.
                        k=sin(pi*t)
                        v=(2.*t-1.)*size*chord
                        h=signum*size*(.875+.146*level)*k**.793
                        pts.append((x+.034+.033*k-.042*level,v,h))
                    pipe(p,pts,.035-.007*level,mat,6)
            p.bar(x,-.527,.0,x+.014,-2.01*size,.0,.025,LIGHT,5)
            p.bar(x,.527,.0,x+.014,2.01*size,.0,.025,LIGHT,5)
            for side in (-1.,1.):
                p.bar(x,-.509,.0,x-.043,.0,1.163*size*side,.031,GOLD,5)
                p.bar(x,.509,.0,x-.043,.0,1.163*size*side,.036,GOLD,5)
    return p


def organs():
    # 从泪阜到外眼角给主眼留出足够曲率；小眼使用同一曲线的稀采样。
    yield eye_shell('living_eye',188,128,(.0,.003,.006,.009,.012,.016,.019,.023,.028,.033,.04,.049,
                                       .061,.072,.084,.096,.106,.119,.133,.147,.162,.179,.193,.209,
                                       .226,.246,.273,.303,.348,.399,.447,.503,.596,.711,.865,1.))
    yield eye_shell('witness',25,22,(.0,.012,.032,.059,.096,.172,.229,.342,.684,1.))
    for k in range(3):
        yield wing(k)
    yield throat()
    yield cowl()
    yield pectoral()
    yield circlet()


def meridians():
    p=Part('thirteen')
    # 真正的十三等分分度盘。每份内侧依次镂出五个小齿距，和外侧十二小时刻构成错拍。
    p.ring(2.266,.092,-.003,.072,GOLD,.022,104,LIGHT)
    p.ring(2.085,.034,-.02,.054,HEAVEN,.006,104,LIGHT)
    p.ring(1.831,.053,.0,.053,ENAMEL,.009,104,GOLD)
    p.ring(1.714,.031,.041,.044,LIGHT,.012,104)
    for i,a in enumerate(circle(65,pi*.5)):
        with p.at(a=a):
            if i%5:
                p.stripe(2.162,.0,.049,.113 if i%5==2 else .082,.021,STAR)
                p.bar(1.829,.0,.0,2.097,.0,.0,.013,COPPER,4)
            else:
                p.slab([(1.738,0.),(2.024,-.081),(2.461,.0),(2.024,.081)],.041,.068,GOLD,.018,LIGHT)
                p.slab([(2.216,0.),(2.399,-.097),(2.554,.0),(2.399,.097)],.0,.076,ENAMEL,.031,LIGHT)
                jewel(p,2.338,.0,.071,.061,BLUE if i else FIRE,n=8)
    yield p
    p=Part('nimbus')
    for r,h,m in [(3.027,.037,HEAVEN),(2.932,.029,LIGHT),(2.717,.022,GOLD)]:
        p.ring(r,h,.0,.055,m,.008,120)
    for i,a in enumerate(circle(60)):
        with p.at(a=a):
            p.stripe(2.873,.0,.032,.177 if not i%5 else .067,.019,GOLD if i%5 else STAR)
            if not i%5:
                jewel(p,2.996,.0,.0,.057,STAR,n=8)
    yield p
    p=Part('gnomon')
    # 一根长晷针对应一枚报时器。分度时成环，脱离后按各自轨迹跌落。
    p.slab([(-.278,.0),(.0,-.106),(.362,.0),(.0,.106)],.0,.077,GOLD,.028,LIGHT)
    p.slab([(.156,.0),(.369,-.073),(1.294,.0),(.369,.073)],.0,.057,HEAVEN,.021,LIGHT)
    for i in [-1,1]:
        p.bar(-.169,i*.029,.0,.0,i*.181,.0,.013,GOLD,5)
        p.bar(.0,i*.181,.0,.351,.0,.0,.012,LIGHT,5)
    jewel(p,.0,.0,.061,.066,STAR,n=8)
    yield p
    p=Part('hourhand')
    p.slab([(-.996,.0),(-.664,-.084),(1.84,-.043),(2.473,.0),(1.84,.043),(-.664,.084)],.0,.094,GOLD,.032,LIGHT)
    p.slab([(1.408,.0),(1.793,-.136),(2.507,.0),(1.793,.136)],.043,.057,ENAMEL,.02,HEAVEN)
    jewel(p,1.874,.0,.079,.064,STAR)
    yield p


def molt():
    """一支脱离肩骨的主羽，正反面都有曲率。局部原点靠近质心，便于空中翻转。"""
    p=Part('remex')
    vane(p,(-.516,-.014,.0),(.704,.011,.055),.093,.121,.031,.39,43,21)
    nodes=[(-.647+1.183*t,.375*t*(1.-t)-.008,.036+.055*t+.097*t*(1.-t))
           for t in [i/16 for i in range(17)]]
    pipe(p,nodes,.009,3.,5)
    return p


def seraph_parts():
    from seals import seals
    yield from seals()
    yield molt()
    yield from organs()
    yield from meridians()
