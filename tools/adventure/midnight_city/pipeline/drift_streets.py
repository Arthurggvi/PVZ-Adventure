"""离线构筑不日城 Drift 的七段路景。参数为数据盘临时目录，随后用 drift_pack.gd 打包。"""
import math as m
import random
import struct
import sys
from pathlib import Path
from drift_campaigns import artwork
from drift_network import build_network

ROOT = Path(__file__).resolve().parents[4]  # Godot 工程。
OUT = ROOT / "assets/adventure/midnight_city/world3d"  # 正式资源。
R = random.Random(79043)  # 连续街区的固定施工种子。
PINK, ICE, SUN, AZURE = "ff177e", "18ffed", "ff9830", "3274ff"  # 霓虹灯管。
LILAC, RED, HONEY, WHITE = "9b3aff", "ff2815", "ffcf79", "effaff"  # 媒体与交通信号。
INK, STEEL, PLUM = "101328", "242d4a", "41163f"  # 珐琅与金属基色。
BATCH = {}  # 同材质合并四边形，以地段为单位裁剪。
section = ""  # 当前施工段。


def face(points, color, power=.04, kind=0, uv=(0, 0, 1, 1)):
    """四顶点从左上沿顺时针排列。颜色是灯色，第二 UV 保存材质号及线性能量。"""
    x, y, w, h = uv  # 本面 UV 范围，玻璃窗以窗格为单位。
    dest = BATCH.setdefault(section, bytearray())  # 每顶点 32 字节。
    shade = bytes.fromhex(color)+b"\xff"  # 不透明 RGB。
    if section.startswith("Depth"):
        kind+=200+80*int(section[5:])  # 让同一批次内各材质使用对应入口的空间裁切。
    for pt, u, v in zip(points, (x, x+w, x+w, x), (y, y, y+h, y+h)):  # 共享索引顺序。
        dest.extend(struct.pack("<3f4s4f", *pt, shade, u, v, kind, power))


def wall(x, y, z, w, h, color, power=.04, kind=0, uv=(0, 0, 1, 1)):
    """面向道路的立面，以中心和米制宽高定位。"""
    face([(x-w/2,y+h/2,z),(x+w/2,y+h/2,z),(x+w/2,y-h/2,z),(x-w/2,y-h/2,z)],color,power,kind,uv)


def box(x, y, z, w, h, depth, color=STEEL, power=.045, kind=0):
    """有进深的街沿构件，永久背面不出图。"""
    l,r,a,b,n,f = x-w/2,x+w/2,y+h/2,y-h/2,z+depth/2,z-depth/2  # 六个平面。
    wall(x,y,n,w,h,color,power,kind)
    face([(l,a,f),(r,a,f),(r,a,n),(l,a,n)],color,power*1.7,kind)
    face([(l,b,n),(r,b,n),(r,b,f),(l,b,f)],color,power*.45,kind)
    for u in (l,r):  # 两侧面。
        face([(u,a,f),(u,a,n),(u,b,n),(u,b,f)],color,power*.68,kind)


def bar(a,b,r,color,energy=1.8,kind=2):
    """在实际坐标中给招牌、拉索和桁架铺设有宽度的线带。"""
    x,y,z=a  # 起点。
    u,v,w=b  # 终点。
    length=max(.001,m.hypot(u-x,v-y))  # 面向镜头的垂向截面。
    dx,dy=(v-y)*r/length*.5,(x-u)*r/length*.5  # 半宽。
    face([(x-dx,y-dy,z),(u-dx,v-dy,w),(u+dx,v+dy,w),(x+dx,y+dy,z)],color,energy,kind)


def sign(x,y,z,w,h,key,tone,curve=0.,live=False):
    """弧屏按圆弧分片，边缘灯带与画面共用支撑曲面。"""
    count=12 if curve else 1  # 平面无需切分。
    for i in range(count):  # 左右相邻共角。
        a,b=i/count,(i+1)/count  # 归一化横坐标。
        u,v=x+(a-.5)*w,x+(b-.5)*w  # 立面位置。
        p,q=z-curve*(2*a-1)**2,z-curve*(2*b-1)**2  # 弧顶到两端的退让。
        face([(u,y+h/2,p),(v,y+h/2,q),(v,y-h/2,q),(u,y-h/2,p)],WHITE,.92,90+key if live else 20+key,(a,0,b-a,1))
        for t in (y-h/2-.095,y+h/2+.095):  # 上下灯条。
            bar((u,t,p),(v,t,q),.09,tone,2.5)
    for u in (x-w/2-.1,x+w/2+.1):  # 立柱。
        box(u,y,z-curve-.17,.21,h+.5,.3,INK)
        wall(u,y,z-curve,.055,h+.36,tone,2.,2)


def tower(x,z,w,y,top,color,glow):
    """带凹入玻璃立面、框架和顶部冠灯的高层商业体。"""
    box(x,(top+y)*.5,z-5,w,top-y,9.85,INK)
    wall(x,(top+y)*.5,z,w-.52,top-y-.4,color,.38,1,(0,0,max(3,w/1.4),(top-y)/2.7))
    for l in (-.489,.489):  # 折线柱及内侧灯槽。
        box(x+l*w,(top+y)/2,z+.01,.5,top-y,.45,STEEL)
        wall(x+l*w,(top+y)/2,z+.255,.075,top-y,glow,1.4,2)
    wall(x,top,z+.1,w,.16,glow,2.6,2)


# 纵深街谷的边界在公路外缘以外 31 米。与材质里的四个入口共用顺序。
CUTS = [(-156., 92.), (-608., -508.), (-946., -742.), (238., 548.)]  # 低层街谷的开口范围，单位为米。
# 街谷两侧依次对应蓝红、琥珀、蓝紫、青橙两组照明。
BEACONS = [(ICE,"ff225d"),(HONEY,"2e9bff"),("41bcff","fd49d1"),("2ffff4","ff4616")]  # 同组两色分别对应背光和边灯。


def band(cx,z,r,y,h,start,end,color,light=1.,kind=2,uv=(0,0,1,1),steps=32,slope=0.):
    """以弧长连续贴图的圆柱带，按弧角细分。上沿与下沿都遵循同一螺距。"""
    def point(a,t):  # 圆柱轴沿 Y，正面朝向道路。
        return (cx+r*m.sin(a),y+h*t+slope*a,z+r*m.cos(a))
    for j in range(steps):  # 每片共享上一片边缘，避免转角断字。
        u,v=j/steps,(j+1)/steps  # 归一化弧长。
        a,b=start+(end-start)*u,start+(end-start)*v  # 两条母线。
        face([point(a,.5),point(b,.5),point(b,-.5),point(a,-.5)],color,light,kind,
             (uv[0]+uv[2]*u,uv[1],uv[2]/steps,uv[3]))


def beacon(x,front,r,center,key,primary,secondary,hand=1,live=False):
    """媒体塔。文字、两侧的灯轨和幕墙都沿楼面绕行，内收的玻璃筒与屏幕背框分离。"""
    z=front-r  # 筒心。
    base,top=-165.,84.  # 即使从上层出口俯视，也不会看到悬空的楼底。
    band(x,z,r-.62,(base+top)/2,top-base,-2.74,2.74,"5186cb",.64,12,(0,0,r*4,78),44)
    arc=1.08  # 主屏水平圆心角约 124 度。
    h=r*.795  # 占据塔身约四层整高。
    band(x,z,r-.25,center,h+2.2,-1.5,1.5,"131d33",.24,17,(0,0,r*4,4),36)
    band(x,z,r,center,h,-arc,arc,WHITE,.88,90+key if live else 20+key,steps=42)
    for side in (-1,1):  # 弧形腰梁、分段检修环。
        for dy,width,shade,power in [(.12,.13,primary,3.4),(.48,.34,"334463",.36),(.86,.06,WHITE,2.)]:  # 屏沿的偏移、厚度和亮度。
            band(x,z,r+.055,center+side*(h*.5+dy),width,-1.48,1.48,shade,power)
        for row in range(1,8):  # 逐层退进的机电层。
            y=center+side*(h*.5+row*7.1)  # 对齐两层窗带。
            band(x,z,r-.26,y,1.15,-2.1,2.1,"273c64",.22,17,(0,0,76,1))
            band(x,z,r-.19,y+.43,.094,-2.1,2.1,secondary,1.31)
        for a in (1.095,1.18,1.71,2.26):  # 竖向灯柱沿塔侧后退。
            xx=x+side*r*m.sin(a)  # 立柱所在母线。
            zz=z+r*m.cos(a)  # 沿圆筒定位到灯柱正面。
            box(xx,-25,zz,.51,174,.48,"374468",.19)
            wall(xx,-25,zz+.27,.11,174,primary,.94,2)
    # 一对倾斜的环形连廊围合塔身，广告内容始终保持完整。
    for side in (-1,1):  # 顺塔面升降的上下两层。
        y=center+side*(h*.5+5.4)  # 连廊中心高程。
        band(x,z,r+.62,y,1.77,-2.3,2.3,"39537b",.32,17,(0,0,86,3),40,hand*2.89)
        for line in (-.91,.64):  # 上下沿的灯线。
            band(x,z,r+.65,y+line,.125,-2.3,2.3,secondary if side>0 else primary,2.2,2,steps=40,slope=hand*2.89)


def plinth(x,z,rx,rz,y,base,tone,side,seed):
    """独立塔体带弧角玻璃、楼层灯、天台水箱、停机坪及机械层。"""
    color=["548cda","499bba","5376bd","6b69b0","c68d74","4d799c"][seed%6]  # 各栋玻璃镀膜。
    curve=min(rx,rz)*.41  # 建筑转角。
    outline=[]  # 顺时针柱网。
    for j,(u,v) in enumerate([(1,1),(1,-1),(-1,-1),(-1,1)]):  # 四个角。
        for k in range(4):  # 圆角分段。
            a=(j*3+k)*m.pi/6  # 相邻角点的极角。
            outline.append((x+(rx-curve)*u+curve*m.sin(a),z+(rz-curve)*v+curve*m.cos(a)))
    length=0.0  # 连续弧长避免弧角重复同一窗格。
    for j,(a,b) in enumerate(outline):  # 外墙窗格和顶盖共用轮廓。
        c,d=outline[(j+1)%len(outline)]  # 下一段墙角。
        width=m.hypot(c-a,d-b)  # 外墙本段的长度。
        energy=.41+.25*max(-1.,min(1.,(c-a+.67*(d-b))/width))  # 把侧面与迎光面分开。
        face([(a,y,b),(c,y,d),(c,base,d),(a,base,b)],color,energy,12,(length/2.15,seed,width/2.15,(y-base)/3.36))
        face([(a,y,b),(c,y,d),(x,y,z),(x,y,z)],"516688",.21,16,(0,0,width,15))
        for drop,size,power in ([(.35,.36,2.4),(1.35,.14,.96),(5.68,.19,.86)] if z>-441 else [(.5,.38,1.6)]):  # 变换远近两种屋檐层级。
            face([(a,y-drop,b),(c,y-drop,d),(c,y-drop-size,d),(a,y-drop-size,b)],tone,power,2)
        if j in (0,3,4,7,8,11,12,15) and z>-441:
            wall(a,y-(y-base)*.5,b+.12,.31,y-base,tone,1.66 if j%3==0 else .66,2)
        length+=width  # 沿柱网累加里程。
    if y<3 and z>-441:
        box(x,y+1.8,z,rx*1.23,3.55,rz*1.19,"30415b",.23)
        for k in (-1,0,1):  # 屋顶换气设备。
            box(x+k*rx*.35,y+4,z,rx*.29,1.21,rz*.78,"46617c",.34,17)
        box(x-rx*.36,y+6.5,z,.44,8,.44,STEEL)
        wall(x-rx*.36,y+10.5,z+.45,.72,.58,RED,6,2)
    if seed%3==0 and z>-441:  # 塔顶镶嵌的航空标识。
        sign(x,y-10.8,z+rz+.81,rx*1.35,rx*.45,[14,15,12,32,23,35][side%6],tone,.48)


def flyover(path,width,tone,night,below,lanes=2,power=1.0,near=False):
    """沿弯道实际弧长铺装。行车层、迎光边梁、下弦和双向车灯都读取同一条路径。"""
    arc=[0.]  # 连续里程，防止弯道车灯跳格。
    for a,b in zip(path,path[1:]):  # 相邻两断面。
        arc.append(arc[-1]+m.dist(a,b))
    def cross(i,offset,height):
        x,y,z=path[i]  # 中线采样。
        p,q=path[max(0,i-1)],path[min(len(path)-1,i+1)]  # 切线两端。
        dx,dz=q[0]-p[0],q[2]-p[2]  # 水平切向分量。
        k=offset/max(m.hypot(dx,dz),.001)  # 单位化横截面法线。
        return (x-dz*k,y+height,z+dx*k)
    edge=width*.5  # 横向半宽。
    for i in range(len(path)-1):  # 两相邻横截面形成一跨。
        def strip(a,b,c,d,col,pwr,kind=0,ys=1.):
            face([cross(i,a,b),cross(i+1,a,b),cross(i+1,c,d),cross(i,c,d)],col,pwr,kind,(arc[i],0,arc[i+1]-arc[i],ys))
        strip(-edge,0,edge,0,tone,power,13,lanes*2)
        strip(-edge*.66,-2.61,edge*.66,-2.61,"243556",.065)
        for side in (-1,1):  # 左右翼缘和分道线。
            w=side*edge  # 内外侧桥栏。
            strip(w*.66,-2.61,w,-1.66,"415483",.19)
            strip(w,-1.68,w,.8,"243653",.22,17)
            strip(w,.82,w*.94,.82,"9eafcb",.3)
            strip(w*1.006,.72,w*1.006,.93,tone,3.*power,2)
            strip(w*1.005,-1.4,w*1.005,-1.12,night,1.62*power,2)
            strip(w*.095,.05,w*.095,.32,"dbeaf4",.26)
            if not near:
                strip(w*.112,.12,w*.90,.12,WHITE,.50*power,14 if side>0 else 15,lanes)
            if i%3==0:
                p=cross(i,side*edge,.8)  # 照明杆座。
                q=cross(i,side*edge,3.13)  # 迎车照明点。
                bar(p,q,.135,"6b7891",.19,0)
                wall(q[0],q[1],q[2],.56,.28,HONEY,3.25,2)
        if i%11==4:
            x,y,z=path[i]  # 箱梁底的双叉墩，墩柱向下延续到底层。
            free=all(all(m.hypot(x-cx,z-cz)>w*.5+5.0 for cx,cy,cz in curve if cy<y) for curve,w in below if curve is not path)  # 与较低车道之间保持净空。
            if free:
                for side in (-1,1):  # 桥底斜撑。
                    bar((x,y-11,z),cross(i,edge*.67*side,-1.88),1.46,"425574",.23,0)
                box(x,(y-348)*.5,z,2.83,y+328,2.85,"465372",.16)
                wall(x,y-14,z+1.45,.16,6,tone,1.1,2)

# 每个地区两条近路，等弧长采样。作为浮点纹理打进场景，车和路不会因额外维护一套曲线而错位。
GUIDES = bytearray()  # 路线纹理的原始字节。


def motorpool(path,width,kind,rng):
    """烘焙车辆局部坐标和中心线，着色器根据实际弧长放置各辆车。"""
    arc=[0.]  # 从起点量取的里程。
    for a,b in zip(path,path[1:]):  # 全长。
        arc.append(arc[-1]+m.dist(a,b))
    j=0  # 当前采样区间。
    for i in range(512):  # 曲线两端都在隧道或可视域外。
        d=arc[-1]*i/511  # 从路线起点量取的距离。
        while j<len(path)-2 and arc[j+1]<d:
            j+=1  # 推进到包含采样点的路段。
        u=(d-arc[j])/(arc[j+1]-arc[j])  # 上一个截面到下一个截面。
        sample=[a+u*(b-a) for a,b in zip(path[j],path[j+1])]  # 插值得到三维路心。
        GUIDES.extend(struct.pack("<4f",*sample,arc[-1]))
    for lane in (-1.5,-.5,.5,1.5):  # 对向各两车道。
        count=int(arc[-1]/(35 if abs(lane)>1. else 49))  # 快车道车间距更大。
        phase=rng.random()  # 每车道独立初始相位。
        for i in range(count):  # 按初始间距分布车辆。
            offset=arc[-1]*(i+phase+rng.uniform(-.21,.21))/count  # 自然车距。
            uv=(offset,lane*width*.23,0.,0.)  # 里程和横向位置。
            body=rng.choice(["5878a4","d8e7ed","e79f41","305786","cb283b","a3b4bf"])  # 离线选定车漆。
            def skin(points,paint,power):
                face(points,paint,power,kind,uv)
            def lid(a,b,y,r,c,e):
                skin([(a,y,-r),(b,y,-r),(b,y,r),(a,y,r)],c,e)
            lid(-2.45,2.4,.055,1.04,"060821",.12)
            lid(-2.18,2.16,.83,.91,body,.7)
            lid(-1.,.65,1.47,.77,body,.84)
            for side in (-1,1):  # 有倾角的侧窗和前后风挡。
                s=.93*side  # 车身左右外缘。
                skin([(-2.18,.83,s),(2.16,.83,s),(2.16,.21,s),(-2.18,.21,s)],body,.31)
                skin([(-1.,1.47,.76*side),(.65,1.47,.76*side),(1.47,.83,s),(-1.56,.83,s)],"122345",.48)
                a,b=(-1.56,-1.) if side<0 else (1.47,.65)  # 前后风挡的倾斜边界。
                skin([(a,.83,-.91),(b,1.47,-.77),(b,1.47,.77),(a,.83,.91)],"243459",.56)
                tip=side*2.18  # 保险杠位置。
                skin([(tip,.84,-.92),(tip,.84,.92),(tip,.19,.92),(tip,.19,-.92)],body,.35)
                color="b4eeff" if side>0 else "ff210e"  # 车头与尾灯使用不同色温。
                for sign_z in (-1,1):  # 车灯分布于左右两侧。
                    l,r=sign_z*.46,sign_z*.92  # 灯组内外沿。
                    skin([(tip-side*.28,.855,l),(tip+.035*side,.855,l),(tip+.035*side,.855,r),(tip-side*.28,.855,r)],color,4.)
                    skin([(tip+.035*side,.86,l),(tip+.035*side,.86,r),(tip+.035*side,.53,r),(tip+.035*side,.53,l)],color,4.)
                    skin([(tip,.062,l),(tip,.062,r),(tip+side*2.55,.062,r),(tip+side*2.55,.062,l)],color,.25)


def bridge_frame(path,width,tone,site):
    """主线的弧拱与斜索。按桥的原始横截面放样，让每根吊杆都落在边梁上。"""
    first=[57,64,58,61][site]  # 各区拱脚的第一跨。
    spans=[17,12,20,16][site]  # 主桥跨度数。
    def foot(i,side):
        x,y,z=path[first+i]  # 当前索点的桥心。
        x0,_,z0=path[first+i-1]  # 上一截面位置。
        x1,_,z1=path[first+i+1]  # 下一截面位置。
        k=side*width*.485/m.hypot(z1-z0,x1-x0)  # 法向偏移到两侧桥栏。
        return (x-k*(z1-z0),y+.86,z+k*(x1-x0))
    def arch(i,side):
        x,y,z=foot(i,side)  # 拱脚位置。
        t=i/spans  # 弧长占比。
        rise=(19.3 if site==0 else 14.4)*m.sin(t*m.pi)  # 拱圈离桥面的标高。
        return (x,y+rise,z-side*rise*.093)
    if site in (0,2):
        for side in (-1,1):  # 两道平行主拱。
            for i in range(spans):  # 相邻拱节。
                a,b=arch(i,side),arch(i+1,side)  # 弧段端点。
                bar(a,b,.69,"2b426a",.24,0)
                bar((a[0],a[1]+.31,a[2]),(b[0],b[1]+.31,b[2]),.114,tone,2.8,2)
                if i:
                    bar(foot(i,side),a,.077,"9ba9c1",.56,0)
                if 2<=i<=spans-2 and i%4==0:
                    bar(a,arch(i,-side),.19,"6d7f9d",.24,0)
                    wall(a[0],a[1]+.41,a[2],.31,.26,HONEY,3.3,2)
    else:
        i=spans//2  # 主塔所在的桥面断面。
        for side in (-1,1):  # 桥面的两边。
            a=foot(i,side)  # 塔脚。
            tip=(a[0]-4.,a[1]+28.,a[2]-2.*side)  # 后仰的塔尖。
            bar(a,tip,1.57,"526787",.28,0)
            bar((a[0]+.6,a[1],a[2]),(tip[0]+.6,tip[1],tip[2]),.164,tone,2.2,2)
            wall(tip[0],tip[1],tip[2],1.48,.44,RED,4.,2)
            for k in range(2,i+1):  # 从近到远布设斜索。
                d=(i-k)*.056  # 锚点沿主塔向下的比例。
                cable=tuple(b*(1.-d)+c*d for b,c in zip(tip,a))  # 索的上端。
                for j in (-k,k):  # 前后两侧的扇形斜索。
                    bar(cable,foot(i+j,side),.117,"b5c8dc",.58,0)


def abyss():
    """四座不同标高的立交。上层桥、回头弯和下行干线错开标高，塔基避开各层车道。"""
    global section
    for site,(left,right) in enumerate(CUTS):  # 有各自纵深和照明的城市地块。
        section="Depth%d"%site  # 按地块分批。
        rng=random.Random(1613+site)  # 独立的远景分布。
        cold,warm=BEACONS[site]  # 车道的双色照明。
        center=(left+right)*.5  # 纵向中轴。
        width=(right-left)*.5  # 半幅宽。
        handed=[1,-1,1,-1][site]  # 左、右旋匝道。
        lift=[9.,16.,18.,0.][site]  # 不同区域的整体海拔。
        # 向心的快速路与两条绕线错层穿越。所有区间按米采样，向远处延伸到雾中。
        paths=[]  # 按顺序保存路心和路宽。
        for layer in range(3):  # 上层桥和两层远端联络线。
            points=[]  # 当前桥面的路心。
            for j in range(141):  # 最远伸到横向雾幕之后。
                u=-560.+8.*j  # 距区域中心的横距。
                if layer==0:
                    sway=[.0,1.66,3.32,4.98][site]  # 道路转向的起点。
                    pt=(center+u,lift-32-4.55*m.sin(u*.018+sway),-159+36*m.sin(u*.017+sway))  # 主桥切过画面。
                elif layer==1:
                    pt=(center+u,-141.+lift+.032*u,-296+36*m.sin(u*.012+site*.81))  # 中层沿坡接入。
                else:
                    pt=(center+u,-217.+lift+4*m.cos(u*.022),-414.-65.*m.cos(u*.011+site*1.89))  # 谷底横穿远景。
                points.append(pt)
            paths.append((points,[11.,16.,19.][layer]))
        bend=[]  # U 形互通的去程与回程在同一条脊线上，左右区镜像。
        pivot=center+width*.22*handed  # 回头弯的圆心横距。
        for i in range(51):  # 入弯直线。
            bend.append((pivot+handed*(i-50)*8.,lift-62.,-191.))
        for j in range(1,53):  # 分段转向。
            a=m.pi*j/52  # 回转极角。
            bend.append((pivot+handed*61*m.sin(a),lift-70+8*m.cos(a),-252.+61*m.cos(a)))
        for i in range(1,51):  # 离弯直线。
            bend.append((pivot-handed*i*8.,lift-78.,-313.))
        paths.append((bend,14.))
        for k in (-1,1):  # 两条穿过纵向井底的下行干线。
            line=[]  # 下行道路的中心线。
            for i in range(90):  # 纵向采样序号。
                d=i*7.5  # 向远方延伸的水平距离。
                line.append((center+k*(49.+28*m.sin(d*.018+site))+handed*.136*d,lift-52.-d*.27,-86.-d))
            paths.append((line,10. if k<0 else 16.))
        for i,(points,span) in enumerate(paths):  # 每条曲线按独立路幅铺装。
            flyover(points,span,cold if i%2==0 else warm,warm if i%2==0 else cold,paths,2 if span<16 else 3,[.85,.83,.72,.92,.89,.88][i],i in (0,3))
            if i in (0,3):  # 两层近路逐辆绘制真实立体车身。
                motorpool(points,span,68 if i==0 else 69,random.Random(site*7+i+8338))
        bridge_frame(paths[0][0],paths[0][1],cold,site)
        # 井底另有两层纵横交织的光栅，其上的大楼都保留实际屋顶。
        for depth in range(4):  # 后排远景深度层级。
            z=-460.-depth*66.  # 远楼中心纵坐标。
            for k in range(-8,9):  # 相邻楼群。
                x=center+k*71+rng.uniform(-7,7)  # 错动后的远楼中心。
                h=rng.uniform(-229,62) if depth else rng.uniform(-253,-119)  # 前低后高的远景轮廓。
                plinth(x,z,rng.uniform(15,28),rng.uniform(17,28),h,-347.,rng.choice([cold,warm,"ced6ff"]),site,rng.randrange(625))
        for z in (-124.,-211.,-249.,-354.,-397.):  # 近处的塔群退界。
            for k in range(-6,7):  # 中景塔顶高低错落，沿中间开口留出清晰的纵向视廊。
                x=center+k*54+rng.uniform(-11,11)  # 塔基中心横距。
                rx,rz=rng.uniform(9,18),rng.uniform(9,17)  # 塔基半宽与半深。
                top=rng.uniform(9,55) if abs(x-center)>70 and rng.random()<.57 else rng.uniform(-132,-38)  # 初始屋顶高度。
                if z>-145 and abs(x-center)<.67*width:
                    continue
                for path,w in paths:  # 塔顶避开横贯的道路。
                    for cx,cy,cz in path:  # 近塔路段的米制坐标。
                        if abs(x-cx)<rx+w/2+3 and abs(z-cz)<rz+w/2+3:
                            top=min(top,cy-16)  # 给街边设备和车辆留出净空。
                if top>-250:
                    plinth(x,z,rx,rz,top,-345.,rng.choice([cold,warm]),site,rng.randrange(943))
        # 远处的高空天际线和谷底，按真实纵深着色。
        wall(center,-65,-887,2280,712,"407abb",.6,18,(0,0,650,235))
        face([(center-1160,-338,-890),(center+1160,-338,-890),(center+1160,-338,-87),(center-1160,-338,-87)],cold,1.,19,(0,0,72,29))


def portals():
    """入口的幕墙筒楼收住深街两端，退让到两侧的广告绝不跨越新闻主屏。"""
    global section
    for i,(lo,hi) in enumerate(CUTS):  # 四对入口。
        section="Gateway%d"%i  # 入口两栋屏塔独立于下层远景裁剪。
        cold,warm=BEACONS[i]  # 屏边灯和建筑轮廓色。
        for j,x in enumerate((lo,hi)):  # 左右塔的中心。
            y=[[2.6,3.1],[5.4,1.8],[.1,3.8],[1.0,.4]][i][j]  # 主广告的安装标高。
            key=[[44,45],[47,40],[43,46],[32,41]][i][j]  # 对应广告图集的帧号。
            beacon(x,-91.8,13.8+(i+j)%3*1.07,y,key,cold if j else warm,warm if j else cold,1 if j else -1)


def palm(x,y,z,h,lean,light):
    """分节弯曲棕榈树干、立体羽叶和叶尖散开的裂片。"""
    def stem(t):
        return (x+lean*t**1.7,y+h*t,z+.4*m.sin(t*2.9))
    for i in range(12):  # 树干渐收并有侧面轮廓光。
        a,b=stem(i/12),stem((i+1)/12)  # 关节。
        bar(a,b,.44-.015*i,"361c38",.25,0)
        bar((a[0]-.15,a[1],a[2]+.02),(b[0]-.15,b[1],b[2]+.02),.057,light,.54,0)
        if i<6:
            wall(b[0],b[1],b[2]+.06,.4,.075,HONEY,1.5,2)
    ox,oy,oz=stem(1)  # 冠心。
    for k in range(13):  # 叶轴螺旋分布，因朝向不同产生视差。
        angle=k*2.4+x  # 方位角。
        a,b=m.cos(angle),m.sin(angle)  # 叶轴平面方向。
        span=R.uniform(2.9,5.3)  # 长叶。
        lift=R.uniform(1.1,4.2)  # 抬起角度。
        sag=R.uniform(1.7,3.9)  # 叶尖下垂。
        def leaf(t,s=0):
            return (ox+a*t*span-b*s,oy+t*lift-t*t*sag-abs(s)*.62,oz+b*t*span+a*s)
        for j in range(7):  # 裂片基部相交、末端分开。
            u,v=j/7,(j+1)/7  # 轴上两点。
            q=.70*m.sin((u+.06)*m.pi)**.52  # 冠幅。
            bar(leaf(u),leaf(v),.072,light,.22,0)
            for side in (1,-1):  # 成对叶片。
                face([leaf(u),leaf(v),leaf(v+.09,q*side*.81),leaf(u+.16,q*side)],"087571" if side==1 else "170e33",.20 if j<4 else .12,6)


def hotel(x,z,key,accent):
    """流线形圆角阳台、玻璃幕墙和立面腰线。"""
    tower(x,z-3.9,33,-16,29,"6ae1ef",accent)
    for floor in range(10):  # 退台式檐口。
        y=-12+floor*3.72  # 楼层。
        for j in range(10):  # 曲面沿深度退让。
            a,b=(j-5)*.2,(j-4)*.2  # 左右边缘。
            u,v=x+16*a,x+16*b  # 端点。
            f,g=z-3.5*a**6,z-3.5*b**6  # 圆角。
            face([(u,y+.38,f),(v,y+.38,g),(v,y-.05,g),(u,y-.05,f)],"ffc2bc",.35,0)
            bar((u,y,f+.07),(v,y,g+.07),.12,accent,3.6)
            bar((u,y-.36,f),(v,y-.36,g),.064,ICE,1.8)
    sign(x,1.2,z+1.6,22,6.5,key,accent,1.1)
    for off in (-13,13):  # 竖向折返灯箱。
        box(x+off,3,z,1.4,29,.85,PLUM)
        for strip in [-.42,0,.42]:  # 每组三条纵向灯。
            wall(x+off+strip,3,z+.45,.074,29,accent,1.8,2)


def yacht(x,y,z,sailing,side,shade):
    """按船身纵剖变化的龙骨、内倾玻璃舱、甲板栏杆和迎风曲帆。"""
    # 纵向站位、半宽、舷高和吃水线收缩量。首尾都有封板，海面嵌入船体。
    ribs=[(-4.8,.9,.81,.86),(-3.9,1.22,1.12,.93),(-.2,1.30,1.23,.98),(2.6,1.12,1.37,.82),(4.76,.52,1.66,.46),(5.31,.06,1.74,.06)]  # 船身纵向剖面。
    def pt(u,h,d):
        return (x+u*side,y+h,z+d)
    for (u,r,a,k),(v,s,b,l) in zip(ribs,ribs[1:]):  # 纵向分板。
        def shell(t):
            f=max(0.,t)  # 吃水线以上的截面比例。
            return (pt(u,t*a,r*(k+(1-k)*f)),pt(v,t*b,s*(l+(1-l)*f)))
        for bot,top,paint,power in [(-.25,.17,"172442",.21),(.17,.27,shade,2.5),(.27,.83,"9dbcd7",.56),(.83,1.,"eaffff",.92)]:  # 按底漆、水线和舷缘分带。
            p,q=shell(bot)  # 当前纵板底端。
            h,j=shell(top)  # 当前纵板顶端。
            face([p,q,j,h],paint,power)
        face([pt(u,a,r),pt(v,b,s),pt(v,b,-s),pt(u,a,-r)],"c5e0e9",.65)
        if u>0.:
            bar(pt(u,a+.39,r),pt(v,b+.39,s),.047,"e9f8ff",1.)
            bar(pt(u,a,r),pt(u,a+.39,r),.04,WHITE,.9)
    for i in range(6):  # 舷窗。
        bar(pt(i*.95-3,.69+i*.046,1.32),pt(i*.95-2.45,.72+i*.046,1.32),.22,INK,.06,0)
    for deck in range(1 if sailing else 2):  # 游艇上层为飞桥驾驶台。
        a,b=-3.46+deck*.47,2.5-1.5*deck  # 驾驶舱的收缩量。
        h=1.18+deck*.89  # 甲板底面。
        face([pt(a,h,.99),pt(b,h,.99),pt(b-1.,h+.86,.8),pt(a+.15,h+.86,.8)],"1f4a72",.49)
        for j in range(1,5):  # 挡风窗立柱。
            bar(pt(a+(b-a)*j/5,h,.995),pt(a+(b-a-1)*j/5,h+.88,.81),.062,WHITE,.7)
        box(x+side*((a+b)*.5-.42),y+h+.9,z,b-a-.17,.13,1.94,"d3e2ee",.89)
        bar(pt(a,h+.96,1.),pt(b-.9,h+.96,1.),.068,HONEY,.92)
    mast=10.6 if sailing else 4.75  # 桅杆高度。
    bar(pt(-.82,2.,0),pt(-.82,mast,0),.066,WHITE,.82)
    wall(x-side*.82,y+mast,z,.16,.16,RED,4.,2)
    if sailing:
        for port in (-1,1):  # 两片帆的前缘与后缘分别绕桅杆收尖。
            def sail(t,f):
                breadth=(1-t)*(2.68 if port<0 else 4.8)  # 两片帆的弦长。
                return pt(-.82+port*(.14+f*breadth),2.57+(.6*f+7.8*t)*(1. if port<0 else .86),.44+1.13*m.sin(f*m.pi)*(1.-t))
            for i in range(10):  # 从横桁向桅顶分层。
                for j in range(6):  # 帆面沿风向细分。
                    a,b=i*.1,j/6  # 当前帆片的位置。
                    face([sail(a,b),sail(a+.1,b),sail(a+.1,b+1/6),sail(a,b+1/6)],shade if i==2 and port<0 else ("f0cfef" if port<0 else "fff5db"),.49+.36*m.sin(.6*j))
    else:
        box(x-side*.79,y+4.03,z,.96,.28,.37,"bcd5ec",.62)
        bar(pt(-2.36,2.98,.76),pt(-1.17,3.96,.51),.125,"ecffff",.61,0)


def marina():
    """海面与下层桥廊。灯影由水面着色器按桥墩的世界位置采样。"""
    global section
    section="Bay"  # 海湾楼群、码头和棕榈。
    for i in range(28):  # 过渡镜头下沿水深细分。
        z=-74-i*3.5  # 航道纵深。
        face([(-448,-6.6,z-3.5),(-312,-6.6,z-3.5),(-312,-6.6,z),(-448,-6.6,z)],ICE,1,4)
    # 酒店围合海湾，中央给悬索桥、海面和远处落日留出视野。
    for x,z,k,c in [(-292,-99,36,PINK),(-328,-101,10,ICE),(-437,-101,9,PINK),(-479,-99,42,ICE)]:  # 四座滨水酒店的坐标、灯箱与檐灯。
        hotel(x,z,k,c)
    for i in range(15):  # 滨海棕榈，不在开敞水面上等间距排成墙。
        x=-284-i*15+R.uniform(-3,3)  # 种植中心。
        if abs(x+380)<21: continue
        palm(x,-9,-81-R.random()*5,R.uniform(9.5,13.3),R.uniform(-2.,2.),PINK if i%2 else ICE)
    for dx,h,z in [(-21.,10.4,-82),(-16.,8.6,-83),(18.,10.2,-82),(23.,12.9,-84)]:  # 窗缘棕榈。
        palm(-380.+dx,-9.,z,h,1.32 if dx<0 else -1.52,PINK if dx<0 else ICE)
    for i in range(6):  # 低层码头。
        x=-350-i*12+R.uniform(-2.,2.)  # 游艇中心。
        z=-102.-(i%3)*13.-R.random()*5.  # 停泊纵深。
        y=-6.55  # 吃水线。
        yacht(x,y,z,i in (1,4),1 if i%2 else -1,ICE if i%2 else PINK)
    box(-380,-2.9,-151,157,1.3,3,INK)
    wall(-380,-2.25,-149,157,.18,PINK,3.2,2)
    for x in (-413,-347):  # 双塔悬索灯桥。
        box(x,2.1,-150,1.38,18,2,STEEL)
        wall(x,2,-148.9,.27,18,ICE,3.,2)
        for j in range(-6,7):  # 斜拉索。
            bar((x,10-abs(j)*.38,-149),(x+j*5.,-2.26,-149),.089,"ffb9bc",1.35)
            wall(x+j*5,-1.77,-148,.23,.23,HONEY,4.,2)
    wall(-380,4.2,-166,31,31,SUN,1.,5)
    for i in range(27):  # 远岸错落的公寓群。
        x=-458+6*i  # 远岸地块。
        height=R.uniform(5,17) if abs(x+380)>19 else R.uniform(1.4,4)  # 中央缺口。
        wall(x,height/2-6.6,-159,5.7,height,PINK if i%2 else AZURE,.27,1,(0,0,6,height))


def railcar():
    """五节通勤列车，车窗、门柱、座椅、乘客和轮对随同一刚体移动。"""
    global section
    section="Express"  # 一列车的完整几何，运行时复用。
    for i in range(5):  # 车体中心。
        x=(i-2)*13.8  # 车厢间的橡胶风挡留缝。
        box(x,2.,0,13.55,3.35,2.52,"8096b5",.29)
        box(x,2.,0,13.81,2.91,1.95,INK)
        wall(x,2.11,1.29,13.47,1.92,INK,.08)
        wall(x,.87,1.29,13.47,.29,RED,1.3,2)
        wall(x,.6,1.3,13.47,.085,HONEY,2.1,2)
        for t in (-4.3,4.3):  # 顶置空调和转向架。
            box(x+t,3.81,0,2.8,.36,1.75,STEEL)
            box(x+t,.32,0,2.8,.62,2.,INK)
        for j in range(10):  # 门和窗。
            u=x-5.8+j*1.285  # 窗轴线。
            door=j in [2,3,7,8]  # 双门。
            if door:
                wall(u,1.86,1.33,1.215,2.97,"425573",.64)
            wall(u,2.25,1.34,.79 if door else 1.14,1.31,"ffc995" if i%3 else "c2eeff",.82,7)
            if R.random()>.29:
                wall(u+R.uniform(-.16,.16),2.04,1.38,.81,.92,INK,.065,8)
            wall(u,3.09,1.34,1.24,.071,WHITE,3.,2)
    # 车头剖面逐步内收，驾驶室风挡顺着鼻锥下切。
    for side in (-1,1):  # 双端驾驶室。
        rings=[(34.3,1.255,3.66),(35.42,1.23,3.5),(36.37,1.12,3.07),(37.62,1.03,2.12),(38.05,.81,1.51)]  # 车头截面的宽高变化。
        for i,((u,r,a),(v,s,b)) in enumerate(zip(rings,rings[1:])):  # 相邻两截面。
            def point(k,t,z):
                return (side*k,t,z)
            face([point(u,a,-r),point(v,b,-s),point(v,b,s),point(u,a,r)],"142342" if i==2 else "adcaea",.45)
            face([point(u,a,r),point(v,b,s),point(v,.46,s),point(u,.46,r)],"89a8c7",.5)
            face([point(u,a-.07,r+.04),point(v,b-.07,s+.04),point(v,1.68,s+.04),point(u,1.68,r+.04)],"141f31",.21)
            bar(point(u,.87,r+.055),point(v,.87,s+.055),.27,RED,1.56)
            bar(point(u,.59,r+.05),point(v,.59,s+.05),.079,HONEY,1.22)
        box(38.04*side,.98,0,.09,1.04,1.63,"263c59",.65)
        bar((side*36.93,1.44,1.14),(side*37.96,1.4,.96),.19,WHITE if side>0 else RED,5.8)
        box(34.2*side,.36,0,1.7,.44,2.12,INK)



def junction():
    """连通两岸站台的高架与双层环线，窄面桁架留出俯视窗口。"""
    global section
    section="Junction"  # 高架站房和线路设施。
    for z,h in [(-89.6,-8.4),(-139,-13.8)]:  # 不同标高的轨道。
        box(492,h-.53,z,266,.94,3.65,STEEL)
        for offset in (-.84,.84):  # 钢轨与压板。
            box(492,h-.018,z+offset,266,.13,.16,"89a2ba",.55)
        wall(492,h-.89,z+1.8,266,.24,"4e5b77",.53,17,(0,0,217,1))
        wall(492,h-.3,z+1.85,266,.08,ICE,1.3,2)
        for i in range(20):  # 门架和连续护栏。
            x=359+13.4*i  # 桥墩。
            box(x,h-78.,z,.81,154.,2.,STEEL)
            wall(x,h-1,z+2,.25,.35,SUN,4.,2)
            box(x,h+2.45,z-1.65,.14,5.1,.14,INK)
            box(x,h+5.,z,.081,.13,4,INK)
            bar((x,h+5,z),(x+13.4,h+5,z),.045,INK,.03,0)
            if i%2==0: wall(x,h+4.8,z,.21,.08,RED,3.,2)
    for i,x in enumerate([415,461,501]):  # 路牌各自有实体支撑。
        y=-.1 if x>560 else -2.7  # 指示牌标高。
        z=-85  # 行车方向外侧的指示门架。
        box(x,y-6,z, .23,12,.3,STEEL)
        box(x,y,z-.26,9,3.24,.35,INK)
        sign(x,y,z,8.8,2.98,[24,25,26][i],ICE if i%2 else HONEY)
    for i,x in enumerate([637]):  # 站房与雨棚。
        tower(x,-105,16,-16,22,"71cfea",AZURE)
        sign(x,2.2,-104,15.7,6.14,28,ICE,.62)
        box(x,-1.2,-97,19,.56,12,STEEL)
        wall(x,-1.2,-90.91,19,.12,ICE,3.,2)
        crowd(x,-7,-93,16,12)


def crowd(x,y,z,w,count):
    """人群在背光的露台或玻璃廊内，个体高度与间距不等。"""
    for i in range(count):  # 临街旅客。
        a=x+R.uniform(-w*.49,w*.49)  # 行人横向位置。
        h=R.uniform(1.43,1.98)  # 身高。
        wall(a,y+h/2,z+R.random()*.24,h*.52,h,INK,.09,8)


def furnace():
    """双层钢架、锅炉、弯头管网、检修通道、烟囱航标。"""
    global section
    section="Refinery"  # 工业区连排热交换塔。
    for j, x in enumerate([270, 373]):  # 机组。
        z=-101 if j%2 else -94  # 交错布置。
        y=-.52 if j==0 else -6.87  # 俯瞰镜头下，锅炉机房顺着山脊降低。
        for t in range(24):  # 圆柱体分片围护。
            a,b=m.pi*t/24,m.pi*(t+1)/24  # 扇区。
            u,v=x+m.cos(a)*6,x+m.cos(b)*6  # 边界。
            f,g=z+m.sin(a)*6,z+m.sin(b)*6  # 柱面深度。
            face([(u,y,f),(v,y,g),(v,-155,g),(u,-155,f)],"813936",.08+.41*m.sin(a)**4,9)
            for level in (y-.5,y-4,y-9):  # 环箍。
                bar((u,level,f+.02),(v,level,g+.02),.16,SUN,1.82)
        for side in [-1,1]:  # 热管与主塔。
            a=x+side*7  # 站架位置。
            box(a,y-4,z,1.18,29,1.6,"412323",.17)
            for k in range(7):  # 塔侧高度警示灯。
                wall(a,y+9-k*2.5,z+1,1.23,.27,RED,1.75,2)
            box(a,y+10.5,z,.58,.34,.58,RED,5,2)
        wall(x,y-4.94,z+6.61,8.5,8.5,SUN,1.,11)
        for k in range(4):  # 分层蒸汽管。
            u=x+9.8+k*.53  # 立管中心。
            h=y-5-k*.52  # 横管标高。
            bar((u,-16,z+7),(u,h,z+7),.48,"b6785c",.19)
            bar((u,h,z+7),(u+8,h,z+7),.48,"b6785c",.3)
        if j==0:
            sign(x,y-10.7,z+6.8,7,2.4,30,SUN)
    for x in [270.,373.]:  # 两座检修桁架。
        box(x,-4.8,-84,31,.4,3,INK)
        for side in (-1,1):  # 桁架两端以斜拉撑锚入塔身与立柱。
            box(x+13.7*side,-45,-84,1.1,80.,1.8,STEEL)
            bar((x+13.7*side,-12,-84),(x+4.7*side,-5,-84),.42,STEEL,.41,0)
            bar((x+13.7*side,-4.45,-84),(x+5.4*side,-.2 if x<300 else -7.,-90),.2,HONEY,.53)
        for i in range(11):  # 分段构成连续三角桁架。
            a=x-15+i*2.75  # 三角钢架支点。
            bar((a,-4.7+3*(i%2),-82),(a+2.75,-4.7+3*(1-i%2),-82),.22,STEEL,.22,0)
            wall(a,-4.36,-81.9,.48,.13,SUN,3,2)
        wall(x,-1.6,-82,31,.19,INK)


def district():
    """按车行里程布置街角纵深，保留原生新闻曲屏、金塔轴线与两幅全息像。"""
    global section
    section="Broadway"  # 起点媒体街区。
    # 雨窗影院横跨下沉高架。立柱避开匝道，画面左边缘与原有桥柱留出视差。
    x,y,z = -70.,-15.8,-108.  # 悬挂式曲屏中心，单位米。
    sign(x,y,z,34.8,13.4,32,"ff4379",3.8)
    for side in (-1,1):  # 两侧的背架、抱箍与检修梯。
        u=x+side*15.8  # 承重立柱中轴。
        box(u,-89,z-5.2,.92,199,1.21,"3c5279",.19)
        wall(u,-83,z-4.57,.09,173,ICE,1.62,2)
        for j in range(8):  # 贯穿悬架的合金抱箍。
            box(u,7-j*6.4,z-5.1,1.31,.35,1.6,STEEL,.42)
        bar((u,10,z-5.2),(x+side*5.6,y+6.7,z-.51),.19,"9296ac",.49,0)
        bar((u,10,z-5.2),(x+side*5.6,y+6.7,z-.24),.054,ICE,1.65,2)
        wall(u,10,z-4.45,.45,.42,RED,5.,2)
    # 大屏外露的左右断面。金属封边遮住箱体内部，背部梁与两条吊缆连成整体。
    for side in (-1,1):  # 两条侧翼，屏边与立柱之间各一条短系杆。
        u=x+side*17.68  # 曲屏端点。
        box(u,y,z-4.38,.44,14.26,1.06,"493e52",.43,17)
        for offset in (-6.1,-5.6,5.6,6.1):  # 上下两组位置灯。
            wall(u,y+offset,z-3.82,.33,.22,HONEY,2.,2)
        for offset in (-6.76,6.76):  # 立柱的伸臂，外侧接入边框。
            bar((u,y+offset,z-4.66),(x+side*15.8,y+offset,z-5.16),.45,STEEL,.25,0)
    for dy in (-7.3,7.3):  # 紧贴曲面的箱梁。
        for j in range(-12,12):  # 按屏幕曲率弯折的面段。
            a,b=j/12,(j+1)/12  # 前后两个端点。
            p,q=z-3.8*a*a,z-3.8*b*b  # 紧贴圆弧的两端深度。
            bar((x+a*17.6,y+dy,p-.33),(x+b*17.6,y+dy,q-.33),.44,STEEL,.21,0)
            face([(x+a*17.6,y+dy,p),(x+b*17.6,y+dy,q),(x+b*17.6,y+dy,q-1.24),(x+a*17.6,y+dy,p-1.24)],"4c526b",.32)
            if dy<0:  # 向下的玫瑰色底光与一组暖白钨丝灯。
                bar((x+a*17.6,y+dy-.05,p),(x+b*17.6,y+dy-.05,q),.082,"fd165e",2.4)
                wall(x+(a+b)*8.8,y+dy+.18,(p+q)*.5+.052,.29,.134,HONEY,2.2,2)
    # 两幢立于主屏侧翼的扭转媒体塔。中间留出足够的净空。
    beacon(-264,-98.4,10.4,3.2,35,ICE,PINK,-1)
    beacon(-181,-96.,8.2,5.15,2,HONEY,ICE)
    section="Crown"  # 向金融塔收束，不遮挡前面的环路。
    for j,x in enumerate([-713,-636]):  # 两侧金融集团。
        tower(x,-142,16,-73,68,"ebb687",HONEY)
        sign(x,10.45,-138,15,5.4,[13,12][j],HONEY,1.5)
        for side in (-1,1):  # 弧顶下的收边。
            for k in range(3):  # 侧墙翼片层级。
                a=x+side*(8.4+k*1.26)  # 翼片横坐标。
                box(a,8,-142,1.21,104,4,"6e4533",.24)
                wall(a,8,-139.97,.15,104,HONEY,2.1,2)
    section="AfterHours"  # 夜场、露台和霓虹招牌。
    for i,x in enumerate([821,781,729]):  # 竖式霓虹招牌，留出虚拟偶像留白。
        z=-91-i%3*4  # 街巷进退。
        tint=[PINK,ICE,RED,LILAC][i%4]  # 独立店铺颜色。
        box(x,4,z-1,5.8,34,1.8,INK)
        for k in range(3):  # 只保留三层竖向片区标识。
            sign(x,11.2-k*6.1,z+.92,5.58,4.18,[16,23,19,21,17,22][(i*3+k)%6],tint,.53)
        for offset in (-3.35,3.35):  # 竖灯。
            wall(x+offset,4,z,.15,32,tint,3.7,2)
    for i,x in enumerate([805,687]):  # 沿街观景露台。
        box(x,-3.38,-90,23,.49,4,PLUM)
        wall(x,-3.27,-87.90,23,.16,PINK if i%2 else ICE,4.3,2)
        wall(x,-1.46,-92,20,3.6,LILAC,.89,1,(0,0,10,1))
        crowd(x,-3.12,-89,20,18)
        sign(x,-5.5,-88,19,3.5,19+i,PINK,.46)
    for x,y,z,w,h,key,tone in [(752.,2.14,-86,17.6,7.65,20,ICE),(668.,2.25,-90,16.8,7.45,38,PINK)]:  # 夜场的新闻与联名广告两块大牌。
        sign(x,y,z,w,h,key,tone,1.4,key==20)
        for side in (-1,1):  # 新闻曲屏的支座和箱背灯。
            box(x+side*6.2,-7,z-1.66,.58,13.,.82,STEEL)
            wall(x+side*6.2,-7,z-1.19,.114,11.8,tone,1.47,2)
        box(x,y,z-2.28,w+.4,h+.57,1.32,INK)
    section="Encore"  # 返程电影院前街。
    for i,x in enumerate([203]):  # 影院前的连续三组楼宇。
        beacon(x,-96.8,9.,6.8,37,ICE,PINK,1,True)
    for i,x in enumerate([147]):  # 返程由广告切入新闻，主屏前留空。
        sign(x,3.85,-93,17.4,7.6,39,RED,1.5,True)
        box(x,-6,-95,1.3,14,2,STEEL)
        box(x,3.85,-95.4,17.95,8.25,1.55,INK)


def meridian():
    """黄铜金融塔的同心日晷，表盘留空，以远塔作为中轴。"""
    global section
    section="Meridian"  # 金融街的远处表盘。
    x,y,z=-675.,19.4,-174. # 巨钟固定在塔前远景，和近处高架形成速度差。
    for k in range(96):  # 双层环形骨架与刻度。
        a,b=k*m.pi/48,(k+1)*m.pi/48  # 单节表圈圆弧的起止角。
        def point(t,r,offset=0.):
            return x+r*m.cos(t),y+r*m.sin(t),z+offset
        for r in [27.,31.5]:  # 两道不同半径的同心圆。
            bar(point(a,r),point(b,r),1.14,"995635",.19,0)
            bar(point(a,r,.64),point(b,r,.64),.19,HONEY,2.6)
        bar(point(a,27.7),point(a,31.),.16 if k%4 else .52,HONEY,1.23)
        if k%8==0:
            bar(point(a,22.),point(a,26.4),.6,HONEY,3.1)
        if k%3==0:
            bar(point(a,33.2),point(b,33.2),.52,HONEY,1.5,3)
    # 辉煌的表针停在四点四十分，细长秒针一次次弹回同一秒。
    for angle,length,weight in ((-.87,15.6,2.7),(-2.62,22.8,1.7)):  # 时针、分针的极角、针长、底托宽度。
        tip=(x+length*m.cos(angle),y+length*m.sin(angle),z+1.91)  # 指针尖端。
        bar((x,y,z+1.91),tip,weight,"542b16",.37,0)
        bar((x,y,z+2.05),(tip[0],tip[1],z+2.05),weight*.54,HONEY,1.31)
    for r,ink,light in ((3.2,"382136",.2),(2.68,HONEY,2.1),(2.32,"58262b",.49),(.82,WHITE,1.34)):  # 轴承的嵌套饰面。
        for j in range(24):  # 同一圆心的扇形分片。
            a,b=j*m.pi/12.,(j+1)*m.pi/12.  # 小扇形的左右边界。
            depth=3.4-r*.1  # 内圈突出。
            face([point(0.,0.,depth),point(a,r,depth),point((a+b)*.5,r,depth),point(b,r,depth)],ink,light,2)
    bar((x,y+5.5,z+2.77),(x,y-25.4,z+2.77),.33,"ff4033",3.22,71)
    bar((x,y-22.6,z+2.85),(x,y-25.8,z+2.85),.79,HONEY,3.54,71)
    for side in [-1,1]:  # 两座立柱支承外环。
        for i in range(4):  # 沿翼柱由内向外递进。
            a=x+side*(31.+i*2.4)  # 由内向外升高。
            box(a,9,z,2.,52.+i*13.,4,"463228",.095)
            wall(a,12,z+2.1,.19,55.+i*10.,HONEY,1.86,2)
        bar((x+side*31,-4,z),(x+side*15,-8,z),2.4,"784426",.21,0)
        bar((x+side*31,-3,z+1),(x+side*15,-7,z+1),.23,HONEY,1.54)


def zeppelin():
    """飞艇有独立蒙皮、尾翼、半包式弧屏与悬挂式动力短舱。"""
    global section
    section="Cruiser"  # 艇体局部坐标。
    def hull(a,b,scale=1.):
        return (17.*m.cos(a),5.86*m.sin(a)*m.cos(b)*scale,5.72*m.sin(a)*m.sin(b)*scale)
    for i in range(40):  # 艇身切片。
        a,b=i*m.pi/40,(i+1)*m.pi/40  # 头尾方向的角度区间。
        for j in range(17):  # 迎光金属蒙皮，背光处收进暗部。
            u,v=j*m.pi/16,(j+1)*m.pi/16  # 环向角度区间。
            light=.15+.46*max(m.cos(u-.18),0.)**2+.044*(i%2)  # 边缘蒙皮的反射率。
            face([hull(a,u),hull(a,v),hull(b,v),hull(b,u)],"7c94bd" if j%5 else "405372",light)
            if i in [7,9,30,32,35]:
                bar(hull(a,u,1.008),hull(a,v,1.008),.061,HONEY if i==32 else ICE,1.67)
        for j in (3,12):  # 舷侧骨架带灯。
            bar(hull(a,m.pi*j/16,1.018),hull(b,m.pi*j/16,1.018),.125,ICE,2.73)
    for side in (-1,1):  # 掠翼、尾标与加强筋。
        face([(10.,0.,1.),(15.,0.,1.),(19.,side*6.1,1.),(15.,side*6.1,1.)],"395487",.45)
        bar((14.7,side*6.,1.1),(19.1,side*6.,1.1),.18,RED,3.76)
        bar((14.,side*4.9,1.1),(18.14,side*4.9,1.1),.19,"d4e8ff",.91)
    for y in (-2.6,2.6):  # 艇侧广告支托高程。
        for x in (-8.,0.,8.):  # 两端和中部各一处。
            box(x,y,4.84,.34,.3,3.5,"38445a",.33)
    for i in range(14):  # 与囊体贴合的包绕式灯箱。
        u,v=(i-7)/7,(i-6)/7  # 屏面归一化位置。
        f,g=6.52-1.13*u*u,6.52-1.13*v*v  # 端部的包覆深度。
        a,b=10.16*u,10.16*v  # 相邻板边位置。
        face([(a,2.49,f),(b,2.49,g),(b,-2.49,g),(a,-2.49,f)],WHITE,.93,24,(i/14,0,1/14,1))
        for h in (-2.57,2.57):  # 上下屏沿。
            bar((a,h,f),(b,h,g),.11,ICE,2.53)
    box(-1,-5.58,.24,9.28,1.46,3.77,"345b73",.38)
    wall(-1,-5.68,2.17,8.38,.82,HONEY,.94,1,(0,0,14,1))
    for x in [-8.6,6.8]:  # 两个推进短舱。
        box(x,-4.81,1.64,3.22,1.11,2.01,"385872",.63,17)
        wall(x,-5.25,2.69,2.79,.12,ICE,3.,2)
        wall(x-1.,-4.78,2.76,1.63,1.63,ICE,1.,11)
        wall(x+1.61,-4.84,2.61,.18,.48,RED,4.,2)
    for x in (-15.64,-15.,-14.36):  # 艏部位置灯。
        wall(x,.02,3.37,.21,.48,HONEY,2.53,2)



def fixtures():
    """近路沿的低矮引导灯和护栏，不覆盖城市消失点。"""
    global section
    section="Curb"  # 随护栏循环的低位灯带。
    for j in range(32):  # 邻线桥栏横梁、道钉、导向灯和伸缩缝。
        u=-31.+j*2.  # 邻线栏板中心。
        wall(u,-4.54,-75.34,1.95,.37,"445575",.225,17,(0,0,4,1))
        wall(u,-4.31,-75.32,1.88,.068,ICE,1.7,10)
        wall(u,-4.78,-75.32,1.84,.046,SUN,1.55,2)
        if j%2==0:
            wall(u,-4.52,-75.30,.126,.56,"8794a8",.33)
            wall(u,-4.51,-75.28,.205,.19,HONEY,1.27,2)
        for z in (-75.1,-68.97):  # 相邻车道的边缘标识。
            face([(u-1.,-4.91,z),(u+1.,-4.91,z),(u+1.,-4.91,z+.09),(u-1.,-4.91,z+.09)],"b8b7cb",.36)
    for i in range(16):  # 每隔四米一个灯箱，模块拼成 64 米周期。
        x=-30+i*4.  # 模块中心横坐标。
        box(x,.89,-63.06,3.86,.38,.125,"303045",.18)
        wall(x,.89,-62.98,3.72,.075,ICE,1.,10)
        wall(x,.39,-62.97,3.96,.031,ICE,.32,10)
        if i%4==0:
            for j in range(3):  # 交替向行车方向折返的导向标。
                u=x+.24*j-.31  # 导向箭头的折点。
                for side in (-1,1):  # 上、下笔画关于中线对称。
                    bar((u,.87,-62.93),(u+.17,.87+side*.166,-62.93),.072,"ffdca7",2.12,2)
        else:
            wall(x-1.82,.89,-62.93,.1,.21,HONEY,1.42,2)


def service_frames():
    """用开放桁架替换三种近景设备井，塔高、用地和竖屏支承点沿用原模型的局部坐标。"""
    global section
    # 区别玻璃冷凝塔、黄铜换乘井和轻型站架。保留原挂点和检修层，掏开中段的装饰板。
    for name,w,d,h,tone,paint in [("FrameGlass",4.92,3.52,46.2,"53ddff","617c9b"),
                                   ("FrameBrass",3.82,3.52,41.2,"ff963d","af7645"),
                                   ("FrameTransit",4.34,2.22,38.34,"fb247c","557191")]:
        section=name  # 把对应模型并入独立批次。
        bottom=-18.15  # 原塔座高程。
        top=bottom+h  # 原塔顶部。
        span=w*.39  # 左右主龙骨轴线。
        front=d*.5  # 原生广告托臂在该平面内 15 厘米。
        def post(x,z,y0,y1,rx,rz,color,brightness=1.):
            # 倒角切面朝向不同，掠过时连续带出沿街灯的反射。
            outline=[(-1,.68),(-.67,1),(.67,1),(1,.68),(1,-.68),(.67,-1),(-.67,-1),(-1,-.68)]  # 倒角矩形的归一化截面。
            for j,(u,v) in enumerate(outline):  # 沿截面依次放样。
                a,b=outline[(j+1)%8]  # 当前立面终点。
                face([(x+u*rx,y1,z+v*rz),(x+a*rx,y1,z+b*rz),(x+a*rx,y0,z+b*rz),(x+u*rx,y0,z+v*rz)],color,brightness,70,(0,0,1,y1-y0))
            box(x,y1-.055,z,rx*1.79,.12,rz*1.75,color,.42)
        box(0,bottom+1.33,0,w,2.66,d,"37435c",.3)
        box(0,top-.3,0,w,.59,d,paint,.28,17)
        # 中心缆槽连续穿过安装夹，原来的设备广告和近景广告光仍使用原节点。
        post(0,front-.26,bottom+2,top-.29,.215,.185,"4a5776",.85)
        for side in (-1,1):  # 左右两组梁柱。
            x=side*span  # 主柱横坐标。
            post(x,front-.39,bottom+2.,top,.153,.24,paint)
            post(x,-front+.43,bottom+2.,top-.36,.117,.16,"384360",.85)
            post(x+side*.225,front-.38,bottom+2.3,top-.49,.044,.095,"162c44",.95)
            post(side*.134,front-.06,bottom+2.5,top-.51,.024,.037,paint)
            wall(x,top-h*.5,front-.146,.061,h-1.,tone,.76,2)
            wall(x-side*.121,top-h*.5,front-.167,.029,h-1.15,WHITE,.21,2)
            wall(side*.24,top-h*.5,front-.13,.029,h-1.,tone,.61,2)
        levels=round((h-3.)/5.12)  # 各井在相同外廓下独立布置结构层。
        for i in range(levels):  # 结构层序号。
            y=bottom+2.55+i*(h-3.)/levels  # 检修横梁。
            end=bottom+2.55+(i+1)*(h-3.)/levels  # 本层梁顶。
            box(0,y,front-.37,2*span+.17,.161,.19,"3a455c",.31)
            wall(0,y+.056,front-.269,2*span,.022,"b8cedd",.72)
            for side in (-1,1):  # 两侧的横撑端部。
                x=side*span  # 端部连接件。
                bar((x,y,-front+.4),(0,end,front-.31),.085 if name=="FrameTransit" else .068,paint,.51,0)
                bar((x,y,front-.37),(x,end,-front+.36),.067,"60799b",.26,0)
                box(x,y,0,.19,.15,d-.48,"3e5065",.24)
                box(x,y,front-.35,.397,.65,.618,"23324a",.33)
                for k in (-1,1):  # 连接板的上下两组铆钉。
                    wall(x,y+k*.239,front-.033,.34,.037,paint,.61)
                    wall(x+.11*k,y+.164,front-.026,.039,.039,WHITE,.78)
                wall(x,y-.06,front-.029,.176,.074,tone,.97,2)
                if i%2==0:
                    box(x-side*.17,y+.63,front-.44,.125,.79,.31,"435578",.25,17)
                    for k in range(4):  # 成排检修指示灯。
                        wall(x-side*.18,y+.44+k*.11,front-.27,.113,.052,tone,.69,2)
            if name=="FrameBrass":
                bar((0,y,front-.34),(span*(1 if i%2 else -1),end,-front+.45),.114,paint,.58,0)
        for y in [9.85,12.4,15.05,16.8]:  # 消除从侧面看见的屏背空隙。
            box(0,y,front-.12,.51,.157,.235,"243451",.46)
            wall(0,y,front+.002,.43,.048,tone,.83,2)


def build():
    """紧凑中间流只保存在 DRIFT_WORK，Godot 导入后即可删除。"""
    build_network(artwork(OUT), OUT/"drift_network.webp")
    district()
    abyss()
    portals()
    marina()
    junction()
    furnace()
    railcar()
    meridian()
    zeppelin()
    fixtures()
    service_frames()
    (Path(sys.argv[1])/"guides.bin").write_bytes(GUIDES)
    with (Path(sys.argv[1])/"streets.bin").open("wb") as stream:  # 每个施工段按表头与原始交错顶点存储。
        for name,data in BATCH.items():  # 输出顺序也是运行时节点名称。
            print(name,len(data)//128)
            stream.write(struct.pack("<16sI",name.encode(),len(data)))
            stream.write(data)


if __name__ == "__main__":
    build()
