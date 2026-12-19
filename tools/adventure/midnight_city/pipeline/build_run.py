"""不日城雨夜的展馆隧道和全息座头鲸，沿用城市米制 GLB 编译器。"""
import math as m
import numpy as np
from build_convoy_vehicles import Mesh, box, face, beam, STEEL, INK, PLASMA, WARM, CORAL, CERAMIC


def gallery():
    """导出单一合并网格，电缆、透景窗、导向灯和两侧桥洞均在实际道路上方。"""
    mesh=Mesh()  # 隧道的局部 X 从 0 到 128 米。
    violet=((.38,.18,1.),.19,.04)  # 紫外线故障指示灯。
    for k in range(16):  # 两端开敞，中间封闭，偶尔可见远处列车。
        x=k*8.+4.  # 单跨中心。
        box(mesh,(x,-1.1,-64.7),(8.,3.7,.97),INK)
        # 顶棚透景窗与前檐走线槽，斜俯视时能读出洞口和肋间的落差。
        box(mesh,(x,8.96,-57.1),(8.,1.,2.),STEEL)
        box(mesh,(x,8.95,-64.62),(8.,1.,2.56),INK)
        if k in (1,5,6,7,8,14):
            for side in (-1,1):  # 两侧的天窗翻边。
                box(mesh,(x+side*3.48,8.96,-60.72),(1.05,1.,5.27),STEEL)
                box(mesh,(x+side*2.95,9.42,-60.72),(.067,.12,5.28),PLASMA,1.28)
            for pane in range(3):  # 分隔骨架。
                box(mesh,(x,9.32,-59.1-pane*1.53),(6.,.11,.13),INK)
        else:
            box(mesh,(x,8.96,-60.72),(8.,1.,5.27),INK)
            for j in range(7):  # 半埋散热片与车流通风道。
                box(mesh,(x,9.49,-58.48-j*.67),(7.19,.18,.42),STEEL)
        for z,w in [(-56.17,.1),(-56.71,.25),(-57.6,.14),(-63.51,.18),(-63.81,.11)]:
            box(mesh,(x,9.59,z),(7.88,w,w),STEEL)
        box(mesh,(x,9.50,-57.169),(7.63,.055,.104),WARM if k%4==1 else PLASMA,1.59)
        box(mesh,(x,8.78,-56.073),(7.815,.061,.067),violet,1.48)
        box(mesh,(x-3.94,9.57,-60.74),(.35,.417,9.64),INK)
        box(mesh,(x-3.85,9.80,-57.28),(.15,.075,1.61),CERAMIC,.78)
        box(mesh,(x,6.87,-64.),(8.,3.,1.1),INK)
        if 2<=k<=13 and k not in (6,7,8):
            box(mesh,(x,3.1,-65.5),(8.,6.,.28),INK)
            for j in range(5):  # 掠过车窗的分层反光鳍片。
                box(mesh,(x,1.13+j*.83,-65.25),(7.86,.22,.27),STEEL)
                if j in (1,3):
                    box(mesh,(x,1.22+j*.83,-65.1),(7.61,.048,.056),violet,1.94)
        for y,z,col,r in [(.83,-64.1,PLASMA,.054),(1.1,-64.1,PLASMA,.033),(5.49,-63.38,violet,.105),
                          (5.8,-63.375,CORAL,.029),(8.37,-58.7,CERAMIC,.19),(8.35,-57.8,PLASMA,.07)]:
            # 六排顶灯在洞口提前结束，避免灯管悬空。
            box(mesh,(x,y,z),(7.86,r,r),col,1.43)
        for i in range(4):  # 顶板深槽。
            box(mesh,(x,8.37,-60.2-i*.68),(8.,.20,.23),INK)
        if k not in (2,4,10,12):
            continue
        box(mesh,(x,2.83,-64.056),(6.4,2.88,.18),INK)
        for j in range(3):  # 面向车头的流光箭头。
            u=x-1.+j*1.43  # 每组三个。
            for s in (-1,1):  # 箭头上半、下半。
                face(mesh,[(u-.62,2.83,-63.92),(u-.16,2.83,-63.92),(u+.77,2.83+s*1.36,-63.92),
                           (u+.31,2.83+s*1.36,-63.92)],(0,0,1),PLASMA if k<11 else WARM,1.03)
    for k in range(17):  # 预应力弧顶钢架。
        x=k*8.  # 桥肋轴线。
        box(mesh,(x,2.36,-63.21),(1.02,6.48,.93),STEEL)
        box(mesh,(x,.61,-62.97),(1.38,2.22,1.28),INK)
        box(mesh,(x,3.85,-62.711),(.124,4.,.058),PLASMA if k%4 else WARM,2.31)
        beam(mesh,(x,5.31,-63.17),(x,8.17,-59.86),.86,STEEL)
        beam(mesh,(x,8.14,-60.12),(x,8.14,-55.93),.77,INK)
        if k in (0,16):
            # 洞口在远侧墩柱上悬挑，近侧留出摄影视廊。最外缘与顶板、主肋对齐。
            box(mesh,(x,8.76,-60.21),(1.44,1.14,9.52),INK)
            box(mesh,(x,9.43,-60.21),(1.52,.2,9.52),STEEL)
            box(mesh,(x,8.63,-55.53),(1.45,1.42,.32),STEEL)
            box(mesh,(x,7.91,-55.48),(1.13,.08,.19),WARM,.74)
            box(mesh,(x,6.73,-63.6),(1.28,5.37,1.09),INK)
            # 双片斜撑和上弦拉杆落在柱顶，不和原有中肋共面。
            for side in (-1,1):  # 两片承力翼板。
                px=x+side*.54  # 支座两侧的肋轴。
                beam(mesh,(px,4.75,-63.18),(px,8.28,-59.23),.29,STEEL)
                beam(mesh,(px,9.39,-63.65),(px,11.48,-62.96),.34,INK)
                beam(mesh,(px,11.41,-62.97),(px,9.49,-55.79),.14,STEEL)
            box(mesh,(x,11.46,-62.98),(1.47,.27,.36),STEEL)
    mesh.write("drift_viaduct")


def leviathan():
    """按胸腔、尾柄和鲸须区域放样，尾鳍与胸鳍有独立的弯曲权重。"""
    mesh=Mesh()  # 一份透明模型，顶点 UV 与色码标记鳍、喉褶、星尘。
    keys=np.array([ # 沿 X、背线、腹线、侧向半宽。
        (-8.,.31,.23,.054),(-7.84,.58,-.18,.43),(-7.51,.73,-.54,.8),(-6.53,.96,-1.03,1.29),
        (-5.25,1.24,-1.43,1.56),(-4.,1.59,-1.65,1.63),(-2.7,1.74,-1.69,1.58),(-1.21,1.69,-1.50,1.446),
        (.65,1.392,-1.11,1.18),(2.21,.988,-.806,.85),(3.72,.663,-.48,.559),
        (5.3,.39,-.324,.32),(6.81,.25,-.205,.23),(7.27,.12,-.11,.12),(7.76,.03,.018,.02)])
    xs=keys[:,0]  # 横截面位置。
    def point(pos,a):
        """取 [param pos] 米处极角 [param a] 的蒙皮点和法向。"""
        up,dn,w=[np.interp(pos,xs,c) for c in keys[:,1:].T]  # 背线、腹线、侧向宽。
        normal=np.array([-.26*max(0,-pos-5)+.19*max(0,min(pos,2)),m.sin(a),m.cos(a)])  # 肚腹向下。
        return (pos,(up+dn+(up-dn)*m.sin(a))*.5,w*m.cos(a)),normal/np.linalg.norm(normal)
    def put(p,n,uv,part=0):
        """将 [param p]、[param n]、[param uv] 与部件编码 [param part] 一同写入模型。"""
        return mesh.vertex(p,n,uv,(part,0.),(1.,1.,1.,1.))
    def stitch(a,b,c,d):
        """[param a] [param b] [param c] [param d] 两两组成连续三角片。"""
        mesh.indices.extend([a,b,c,a,c,d])
    for i,x in enumerate(np.linspace(-8.,7.76,89)):  # 身体纵断面。
        for j in range(41):  # 从头顶绕过侧面到喉部。
            a=(j/40-.25)*m.tau  # 喉褶的连续展开角。
            p,n=point(x,a)  # 椭圆截面。
            idx=put(p,n,(i/88,j/40))  # 相邻顶点起点。
            if i*j:
                stitch(idx-42,idx-41,idx,idx-1)
    for s in (-1,1):  # 胸鳍从下颚后方延伸，尾鳍中间留 V 缺口。
        for fin in (1,2):  # 胸鳍与尾鳍。
            for i in range(26):  # 从鳍根到鳍尖。
                q=i/25  # 展开比例。
                for j in range(9):  # 弦线的拱起。
                    v=j/8  # 前缘至后缘。
                    if fin==1:
                        p=(-4.49+q*4.15+v*(1.31+1.5*q)*(1-q)**.62,-.31-q*1.52+.35*m.sin(q*5)+.22*m.sin(v*m.pi),s*(1.05+q*3.76))
                    else:
                        p=(6.32+q*1.58+v*(1.04+2.14*q)*(1-q)**.47,.035+.86*q*q-.21*m.sin(3*q)+.238*m.sin(v*m.pi),s*q*3.22)
                    idx=put(p,(0.,.84,s*.56),(q,v),fin)
                    if i*j:
                        stitch(idx-10,idx-9,idx,idx-1)
    for i in range(13):  # 向后弯曲的小型背鳍。
        t=i/12  # 收尖比例。
        for j in range(2):  # 前缘和后缘。
            idx=put((1.57+t*1.3+j*(1.-t)*1.71,1.13+.75*t-j*.37*(1.-t),0.),(0,0,1),(t,j),3)
            if i*j:
                stitch(idx-3,idx-2,idx,idx-1)
    rng=np.random.default_rng(3790)  # 固定粒子，游动由顶点着色器驱动。
    for i in range(620):  # 尾迹的星尘。
        x,y,z=rng.uniform(-7.,14.),rng.normal(.0,1.64),rng.normal(.0,1.64)  # 光点位置。
        r=rng.uniform(.008,.043)  # 粒径。
        for j,(u,v) in enumerate([(-1,-1),(-1,1),(1,1),(1,-1)]):  # 四角。
            idx=put((x+u*r,y+v*r,z),(0,0,1),(u,v),4)
        stitch(idx-3,idx-2,idx-1,idx)
    mesh.write("drift_leviathan")


def lost_signal():
    """只在离线制版时使用系统行楷，运行时用同一张透明片做两次错色曝光。"""
    from PIL import Image, ImageDraw, ImageFont
    from build_world3d_geometry import OUT
    plate=Image.new("RGBA",(1792,640))  # 双倍字面保留笔锋。
    d=ImageDraw.Draw(plate)  # 一枚被中断的站印。
    kai=ImageFont.truetype("STXINGKA.TTF",432)  # 中文行楷。
    en=ImageFont.truetype("GOTHICB.TTF",36)  # 末行英文信号。
    d.text((655,294),"失",font=kai,fill="#fff3de",anchor="mm",stroke_width=4)
    d.text((1112,238),"联",font=kai,fill="#fff3de",anchor="mm",stroke_width=4)
    d.rounded_rectangle((1360,289,1427,437),radius=5,fill="#ff2d49")
    stamp=ImageFont.truetype("STZHONGS.TTF",49)  # 城市名竖排红印。
    for i,ch in enumerate("不日城"):  # 单字落款。
        d.text((1394,316+i*45),ch,anchor="mm",font=stamp,fill="#fff6d4")
    d.text((896,569),"S  I  G  N  A  L       L  O  S  T",font=en,anchor="mm",fill="#baf8ff")
    for s in (-1,1):  # 信号两边的断线。
        d.line([(896+s*308,569),(896+s*713,569)],fill="#92c9de",width=3)
    plate.resize((896,320),Image.Resampling.LANCZOS).save(OUT/"drift_signal.webp",lossless=True)

if __name__=="__main__":
    gallery()
    leviathan()
    lost_signal()
