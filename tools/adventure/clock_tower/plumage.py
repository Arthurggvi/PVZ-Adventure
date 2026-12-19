"""眼周的覆羽附着在会闭合的眼睑上，和翼骨在同一个三维深度缓冲里。"""
from math import cos, sin, pi, sqrt
from random import Random


def brows(p, quad, central):
    """给每根短羽保存睑板上的经度、向后的弧长和沿法线的高度，闭眼时随皮肤一起卷起。"""
    rng=Random(3739329 if central else 264)
    for sign in (1.,-1.):
        # 睑缘有一层细密的绒羽。向外逐级放长，不能从眼睑上直接长出一圈同宽的板条。
        layers=[(153,.067,.124,.0057),(81,.114,.175,.022),(58,.156,.218,.037),(40,.187,.258,.056)]
        if not central:
            layers=[(16,.136,.243,.103)]
        for layer,(n,start,length,half) in enumerate(layers):
            for i in range(n):
                x=-.965+(1.93*(i+.5+rng.uniform(-.24,.24)))/n
                inset=1.-x*x
                side=1. if x>0 else -1.
                corner=abs(x)
                u0=start+rng.uniform(-.023,.024)+.027*corner**4
                u0+=.014*sin(8.6*x+sign)+.024*max(.0,sign)
                drift=(1.38+.064*layer)*side*(.319+.063*sin(x*5.3))*sqrt(corner)*inset
                drift+=rng.uniform(-.048,.051)*inset
                reach=length*rng.uniform(.716,1.317)*(1.-corner**3*.32)
                fine=central and layer==0
                height=rng.uniform(.001,.008) if fine else rng.uniform(.016,.031)+max(0,2-layer)*.006
                width=half*rng.uniform(.596,1.241)*(.724+.284*inset)
                tilt=rng.uniform(-.38,.43)
                twist=rng.uniform(-.017,.011)
                steps=(7 if fine else 10) if central else 4
                rows=[]
                # 绒羽向外分出长短不一的末梢，曲面上的羽轴保持连贯，打破下眶连续的扇边。
                cuts=Random(49137+941*layer+i+int(sign)*2713)
                spread=.057 if fine else .126
                rachis=cuts.uniform(.0,.034)
                for j in range(steps+1):
                    t=j/steps
                    arch=4.*t*(1.-t)
                    stem=x+drift*t+twist*arch+.038*inset*t*t*sin(11.*x+.7*sign)
                    root=u0+reach*t
                    vane=max(.001,sin(pi*t))
                    wedge=vane**(.846 if fine else .644)*(.093+.907*min(1.,t*t*3.471))
                    line=[]
                    for b,v in enumerate(((-1.,-.43,.0,.47,1.) if fine else ((-1.,-.58,-.107,.0,.256,.694,1.) if central else (-1.,.0,1.)))):
                        # 弯曲羽瓣围着低矮的羽轴起伏。羽根和真正皮肤连在一起。
                        z=-.0093*(1.-t)**3+(.021 if fine else .042)*t*t+height*arch
                        z-=.0073*abs(v)*arch*(1.-t)
                        z+=width*wedge*(.215*(1.-abs(v))+.221*(1.-v*v))*min(1.,t*2.4)
                        z+=v*width*wedge*(tilt+.131*arch)*(.18+.82*t)
                        d=v*width*wedge
                        sx=stem+d*.914
                        u=root-d*drift*.773+(.0023 if fine else .0097)*abs(v)*wedge
                        if central:
                            bend=sin(11.161*i+2.607*b+4.771*sign)
                            notch=spread*(.42+.58*abs(v))*abs(bend)**3
                            u-=reach*t**3*(rachis+notch)
                            z+=.008*t**4*bend*(.31 if fine else 1.)
                            sx+=.031*wedge*width*sin(12.752*t+4.12*v)
                        # 在球面两极压缩切向尺度，避免根部堆在一条截断线上。
                        if abs(sx)>.884:
                            sx=(1. if sx>0 else -1.)*(.884+.116*(1.-.116/(abs(sx)-.768)))
                        line.append(((sx,u,z),(.0,.0,sign),(sign*(7.86+.553*v),t)))
                    rows.append(line)
                for a in range(steps):
                    for b in range(len(rows[0])-1):
                        quad(p,rows,a,b)


def relic_feathers(p, k, surface):
    """冠羽之间少数中空的铸羽。根部沿着翼骨转折，末端露出独立断口和卷曲的金片。"""
    rng=Random(427182+k*894)
    count=(14,22,15,19)[k]
    for i in range(count):
        u=(i+.5)/count
        if k==3:
            # 胸骨下的两层窄覆羽形成一块有体积的倒尖护喉。最末一层露出暖色羽轴。
            x=(2.*u-1.)*1.374
            y=-1.418+.355*x*x
            z=.716+.216*sin(i*1.168)
            length=(2.078-.73*abs(x))*(.928+.218*sin(7.627*i))
            direction=-1.57-.357*x
            deviation=-.21*x
            lift=.36-.267*abs(x)
        else:
            x=.074+u*(3.439,5.024,2.749)[k]
            t=x/4.85
            y=.053+(.782,1.026,.569)[k]*sin(t*pi*.873)-(.226,.473,.372)[k]*t*t
            z=(.15 if k!=2 else .076)+rng.uniform(-.071,.118)
            length=(.319+.81*sin((.217+u*.722)*pi))*(2.11,2.91,2.12)[k]
            length*=rng.uniform(.779,1.18)
            direction=(-.885,-1.419,-1.572)[k]+(.413,.294,.551)[k]*u
            deviation=rng.uniform(-.137,.243)
            lift=.156+rng.uniform(-.132,.213)
        width=rng.uniform(.061,.161)
        if i%4==1:
            width*=1.234
        # 铸羽的一侧被剥掉，剥落长度和沿纵轴的卷曲各自取样。
        split=[rng.random()**1.89*.231 for _ in range(9)]
        tilt=rng.uniform(-.752,.683)
        twist=rng.uniform(-1.347,1.661)
        amplitude=rng.uniform(.023,.153)
        phase=rng.random()*6.28
        spin=cos(direction)
        drop=sin(direction)
        rows=[]
        for step in range(17):
            q=step/16
            row=[]
            for v in range(9):
                cross=v*.25-1.
                t=q-q**6*(split[v]+.048*abs(cross))
                b=4.*t*(1.-t)
                roll=tilt+twist*t
                ripple=sin(phase+9.712*t)
                half=width*(.529+.591*sin(t*2.79)+.213*ripple)
                side=cross*half*cos(roll)+b*deviation
                side+=amplitude*t*(.822*ripple+sin(18.*t+phase)*.29)
                du=t*length
                zz=z+lift*t+.091*b+.081*sin(8.148*t+phase)*b
                zz+=half*(cross*sin(roll)+.24*(1.-cross*cross)+.156*(1.-abs(cross)))
                row.append(((x+du*spin-side*drop,y+du*drop+side*spin,zz),None,(cross,2.*(301+i)+t)))
            rows.append(row)
        surface(p,rows)


def barb(p, surface, tip, start, seq, arc, depth, span, rng):
    """从破开的羽轴上保留数束细丝；轮廓开缝，透过缝隙能看见后方钟塔。"""
    dx,dy,dz=(a-b for a,b in zip(tip,start))
    rr=sqrt(dx*dx+dy*dy)
    nx,ny=-dy/rr,dx/rr
    for j in range(3):
        side=-1. if j%2 else 1.
        root=rng.randint(11,16)/27.
        wave=rng.uniform(-.084,.141)
        width=rng.uniform(.011,.054)
        drift=rng.uniform(.161,.401)
        extent=rng.uniform(.941,1.11)
        rows=[]
        for i in range(11):
            t=i/10.
            q=root+t*(extent-root)
            root_width=span*(.007+sin(pi*(.069+root*.931))**.647)*(.773+.409*root)
            bow=4.*arc*q*(1.-q)+span*.068*sin(seq+3.*pi*q)*q*q
            bow+=side*t*(drift+.073*sin(seq+t*7.31))
            lift=q*dz+4.*depth*q*(1.-q)+wave*t+.088*t*sin(5.337*t+seq)
            lift+=root_width*.466*(1.-t)
            line=[]
            for u in (-1.,1.):
                v=bow+u*width*(1.-.784*t)
                line.append(((start[0]+dx*q+v*nx,start[1]+dy*q+v*ny,start[2]+lift),None,(u,2.*(350+seq)+q)))
            rows.append(line)
        surface(p,rows)
