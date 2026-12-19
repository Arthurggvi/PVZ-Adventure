"""不日城四路十列重型车队：真实几何、原生车辆材质和轮轴元数据。

坐标与种植面尺寸直接读取运行时权威契约；所有 GLB 使用米制 Y 向上，
车头朝 -X。底盘、驾驶室、控制端和承重结构连续，移动桥单独导出，
运行时只移动/伸缩桥和追击车，不改变棋盘或角色的物理坐标。
"""
from pathlib import Path
import math
import re
import sys
import json
import numpy as np

# 复用既有 GLB 编译器，不再引入网格文件格式或运行时建模管线。
HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
from build_world3d_geometry import Mesh

# 所有色值都交由现有 world3d_vehicle 着色器接受城市照明。
STEEL = ((.235, .275, .297), .43, .77)
PAINT = ((.185, .230, .255), .39, .57)
EDGE = ((.435, .485, .500), .29, .83)
DARK = ((.075, .095, .109), .68, .32)
RUBBER = ((.047, .053, .058), .94, .0)
GLASS = ((.052, .073, .091), .13, .05)
OCHRE = ((.48, .342, .123), .55, .27)
WARM = ((.95, .70, .34), .23, .0)
RED = ((.95, .105, .045), .22, .0)


def geometry_contract():
    """读取运行时几何；缺失/错版直接中止构建，避免默默导出旧棋盘。"""
    # 根目录与 GDScript 是唯一尺寸来源。
    root = HERE.parents[3]
    source = (root / "scripts/adventure/midnight_city/city_deck_geometry.gd").read_text(encoding="utf-8-sig")
    def scalar(name):
        # 只接受常量数值，拒绝猜测运行时表达式。
        match = re.search(r"const\s+" + name + r"\s*(?::\s*\w+\s*)?(?::=|=)\s*([\d.]+)", source)
        if match is None:
            raise ValueError("Missing scalar geometry contract: " + name)
        return float(match.group(1))
    def pair(name):
        # 向量两轴用于土壤边界；不通过旧模型的非均匀缩放凑比例。
        match = re.search(r"const\s+" + name + r"\s*(?::\s*\w+\s*)?(?::=|=)\s*Vector2\(\s*([\d.]+)\s*,\s*([\d.]+)\s*\)", source)
        if match is None:
            raise ValueError("Missing vector geometry contract: " + name)
        return tuple(map(float, match.groups()))
    # 版本边界：本文件专门构建用户批准的 4×10 平台。
    result = {"height": scalar("HEIGHT"), "grid": pair("GRID_HALF"), "soil": pair("MODEL_SOIL_HALF"),
              "rows": int(scalar("ROWS")), "columns": int(scalar("COLUMNS"))}
    if (result["rows"], result["columns"]) != (4, 10):
        raise ValueError("Runtime contract must be 4 rows x 10 columns")
    return result


def face(mesh, points, normal, material=STEEL, emission=0., soil=0., wheel=None):
    """带显式绕序的多边形；UV/UV2 沿用既有车辆着色器协议。"""
    # 法线与顶点绕序共同保证反射视图和主视图都不会丢面。
    vertices = [np.asarray(point, dtype=float) for point in points]
    direction = np.asarray(normal, dtype=float)
    direction /= max(np.linalg.norm(direction), 1e-8)
    if np.dot(np.cross(vertices[1]-vertices[0], vertices[2]-vertices[0]), direction) < 0:
        vertices.reverse()
    # UV 中轮心用负数域编码，不与发光/土壤语义相冲突。
    rgb, roughness, metal = material
    metadata = (emission, soil) if wheel is None else (-1000.+wheel[0], wheel[1])
    alpha = 1. if wheel is None else wheel[2]
    indices = [mesh.vertex(point, direction, metadata, (roughness, metal), (*rgb, alpha)) for point in vertices]
    for corner in range(1, len(indices)-1):
        mesh.indices.extend((indices[0], indices[corner], indices[corner+1]))


def box(mesh, center, size, material=STEEL, emission=0., wheel=None):
    """小型结构件使用现有方盒拓扑，保留正确材质与轮轴语义。"""
    # 临时几何仅用于离线构建，运行时仍为一张合并网格。
    temporary = Mesh()
    temporary.box(*center, *size)
    rgb, roughness, metal = material
    metadata = (emission, 0.) if wheel is None else (-1000.+wheel[0], wheel[1])
    alpha = 1. if wheel is None else wheel[2]
    indices = [mesh.vertex(vertex[:3], vertex[3:6], metadata, (roughness, metal), (*rgb, alpha)) for vertex in temporary.vertices]
    mesh.indices.extend(indices[index] for index in temporary.indices)


def beam(mesh, begin, end, width, material=STEEL, depth=None):
    """真实倾斜梁，用于承力斜撑/管路；不是绘制在车侧的装饰线。"""
    temporary = Mesh()  # 离线辅助梁网格。
    temporary.beam(begin, end, width, depth=depth)
    rgb, roughness, metal = material  # 原生车辆物理材质参数。
    indices = [mesh.vertex(vertex[:3], vertex[3:6], (0, 0), (roughness, metal), (*rgb, 1)) for vertex in temporary.vertices]
    mesh.indices.extend(indices[index] for index in temporary.indices)


def ring(x, y, z, width, depth, corner):
    """水平八边形轮廓；宽倒角让车壳在城市光下产生连续形体。"""
    return [(x-width/2+corner,y,z+depth/2), (x+width/2-corner,y,z+depth/2),
            (x+width/2,y,z+depth/2-corner), (x+width/2,y,z-depth/2+corner),
            (x+width/2-corner,y,z-depth/2), (x-width/2+corner,y,z-depth/2),
            (x-width/2,y,z-depth/2+corner), (x-width/2,y,z+depth/2-corner)]


def bevel(mesh, center, size, material=PAINT, radius=.07, corner=.12):
    """四层轮廓组成真正倒角的封闭壳体，避免体块拼积木轮廓。"""
    x,y,z = center  # 壳体中心。
    width,height,depth = size  # 真实尺寸。
    radius = min(radius, height*.3, width*.15, depth*.15)
    corner = min(corner, width*.25, depth*.25)
    rings = [ring(x,y-height/2,z,width-2*radius,depth-2*radius,corner*.7),
             ring(x,y-height/2+radius,z,width,depth,corner),
             ring(x,y+height/2-radius,z,width,depth,corner),
             ring(x,y+height/2,z,width-2*radius,depth-2*radius,corner*.7)]
    for lower,upper in zip(rings,rings[1:]):  # 各层外侧连接。
        for index in range(8):  # 八个实体侧面。
            next_index = (index+1)%8
            points = [lower[index], lower[next_index], upper[next_index], upper[index]]
            normal = np.cross(np.subtract(points[1],points[0]),np.subtract(points[2],points[0]))
            face(mesh,points,normal,material)
    face(mesh,rings[0],(0,-1,0),material)
    face(mesh,rings[-1],(0,1,0),material)


def profile_shell(mesh, profile, z0, z1, material=PAINT):
    """挤出倾斜驾驶舱剖面，保留风挡、前缘与屋顶的连续曲折。"""
    # 顺时针/逆时针由 face 统一纠正，侧面法线指向包围体外。
    center = np.asarray(profile,dtype=float).mean(axis=0)
    face(mesh,[(x,y,z0) for x,y in profile],(0,0,-1),material)
    face(mesh,[(x,y,z1) for x,y in profile],(0,0,1),material)
    for index,point in enumerate(profile):
        following = profile[(index+1)%len(profile)]
        outward = np.array([(point[0]+following[0])*.5-center[0],(point[1]+following[1])*.5-center[1],0.])
        edge = np.array([following[0]-point[0],following[1]-point[1],0.])
        normal = np.array([edge[1],-edge[0],0.])
        if np.dot(normal,outward)<0: normal=-normal
        face(mesh,[(point[0],point[1],z0),(following[0],following[1],z0),
                   (following[0],following[1],z1),(point[0],point[1],z1)],normal,material)


def wheel_band(mesh, center, bands, material, radius, segments=28):
    """围绕 Z 轴的带肩轮胎/轮圈；法线连续，整个轮组一起旋转。"""
    cx,cy,cz = center  # 轮心，Y 与外半径相同以贴地。
    rgb,roughness,metal = material  # 原生着色参数。
    metadata = (-1000.+cx,cy)  # 现有车辆着色器轮轴编码。
    for (za,ra),(zb,rb) in zip(bands,bands[1:]):
        dr,dz = rb-ra,zb-za  # 轮胎剖面的坡度。
        length = math.hypot(dr,dz)
        for index in range(segments):
            a,b = math.tau*index/segments, math.tau*(index+1)/segments  # 圆周端点。
            points = [(cx+ra*math.cos(a),cy+ra*math.sin(a),cz+za),
                      (cx+ra*math.cos(b),cy+ra*math.sin(b),cz+za),
                      (cx+rb*math.cos(b),cy+rb*math.sin(b),cz+zb),
                      (cx+rb*math.cos(a),cy+rb*math.sin(a),cz+zb)]
            normals = [(math.cos(t)*dz/length,math.sin(t)*dz/length,-dr/length) for t in (a,b,b,a)]
            # 从负 Z 到正 Z 的剖面使径向外法线一致。
            indices = [mesh.vertex(point,normal,metadata,(roughness,metal),(*rgb,radius)) for point,normal in zip(points,normals)]
            mesh.indices.extend((indices[0],indices[1],indices[2],indices[0],indices[2],indices[3]))


def wheel(mesh, x, z, radius=.78):
    """具有胎肩、轮圈凹槽、轮毂、八颗螺栓和可见旋转轮辐的车轮。"""
    center = (x,radius,z)  # 轮轴中心。
    meta = (x,radius,radius)  # 轮上所有零件共享同一轮轴。
    wheel_band(mesh,center,[(-.34,.57),(-.30,.70),(-.22,radius),(.22,radius),(.30,.70),(.34,.57)],RUBBER,radius)
    for side in (-1,1):  # 两面均封闭，真实反射相机可看见背面。
        zz = z+side*.345  # 外侧轮圈平面。
        for inner,outer,depth,mat in [(.44,.57,0.,RUBBER),(.35,.44,.012,EDGE),(.13,.35,-.035,DARK),(.0,.13,.025,STEEL)]:
            for index in range(28):
                a,b=math.tau*index/28,math.tau*(index+1)/28  # 环面圆周。
                points=[(x+inner*math.cos(a),radius+inner*math.sin(a),zz+side*depth),
                        (x+outer*math.cos(a),radius+outer*math.sin(a),zz+side*depth),
                        (x+outer*math.cos(b),radius+outer*math.sin(b),zz+side*depth)]  # 环面扇形。
                if inner>0:
                    points.append((x+inner*math.cos(b),radius+inner*math.sin(b),zz+side*depth))
                face(mesh,points,(0,0,side),mat,wheel=meta)
        for spoke in range(6):  # 倾斜轮辐让旋转在低帧率下仍可辨识。
            angle = spoke*math.tau/6
            points = [(x+r*math.cos(a),radius+r*math.sin(a),zz+side*.018) for r,a in
                      [(.13,angle-.19),(.38,angle-.10),(.38,angle+.14),(.13,angle+.26)]]
            face(mesh,points,(0,0,side),STEEL,wheel=meta)
        for bolt in range(8):
            angle = bolt*math.tau/8  # 螺栓绕轮毂均布。
            box(mesh,(x+.18*math.cos(angle),radius+.18*math.sin(angle),zz+side*.04),(.038,.038,.04),EDGE,wheel=meta)
    for tread in range(28):  # 轮胎局部凸纹，仅用于中近景轮廓；不画高频白条。
        angle = tread*math.tau/28
        points = [(x+r*math.cos(a),radius+r*math.sin(a),z+zz) for a,zz,r in
                  [(angle-.023,-.19,radius+.006),(angle+.023,-.19,radius+.006),
                   (angle+.045,.19,radius+.006),(angle-.001,.19,radius+.006)]]
        face(mesh,points,(math.cos(angle),math.sin(angle),0),RUBBER,wheel=meta)


def fender(mesh, x, z, side, radius=.78):
    """覆盖上半轮的弧形金属挡泥板；留出轮胎空气间隙。"""
    for index in range(12):  # 细分只用于弧线轮廓。
        a,b=math.radians(8+index*164/12),math.radians(8+(index+1)*164/12)
        inner,outer=radius+.105,radius+.175
        for zz,normal_side in ((z-side*.33,-side),(z+side*.39,side)):
            face(mesh,[(x+inner*math.cos(a),radius+inner*math.sin(a),zz),
                       (x+outer*math.cos(a),radius+outer*math.sin(a),zz),
                       (x+outer*math.cos(b),radius+outer*math.sin(b),zz),
                       (x+inner*math.cos(b),radius+inner*math.sin(b),zz)],(0,0,normal_side),PAINT)
        face(mesh,[(x+outer*math.cos(a),radius+outer*math.sin(a),z-side*.33),
                   (x+outer*math.cos(b),radius+outer*math.sin(b),z-side*.33),
                   (x+outer*math.cos(b),radius+outer*math.sin(b),z+side*.39),
                   (x+outer*math.cos(a),radius+outer*math.sin(a),z+side*.39)],(math.cos((a+b)*.5),math.sin((a+b)*.5),0),STEEL)


def chassis(mesh, x0, x1, width, axles, paint=PAINT):
    """整体纵梁、横梁、悬架和轮组构成共同承载的车体。"""
    middle,length=(x0+x1)*.5,x1-x0  # 连续车架中心与长度。
    bevel(mesh,(middle,1.50,0),(length,.42,width),paint,.065,.20)
    for side in (-1,1):
        z=side*(width*.5-.35)  # 轮轴内侧主纵梁。
        box(mesh,(middle,1.12,z),(length-.65,.40,.25),DARK)
        box(mesh,(middle,1.34,z),(length-.5,.08,.43),STEEL)
        box(mesh,(middle,1.62,side*(width*.5+.018)),(length-.30,.085,.065),EDGE)
    for x in axles:  # 每组轮轴有跨车宽的承力横梁与可见悬架。
        box(mesh,(x,.85,0),(.24,.24,width-.9),DARK)
        box(mesh,(x,1.13,0),(.30,.22,width-.55),STEEL)
        for side in (-1,1):
            z=side*(width*.5-.40)  # 轮胎中心缩入外轮廓。
            wheel(mesh,x,z)
            fender(mesh,x,z,side)
            beam(mesh,(x-.60,1.23,z-side*.37),(x+.30,.79,z-side*.37),.13,EDGE,.17)
            beam(mesh,(x+.60,1.23,z-side*.40),(x-.30,.82,z-side*.40),.16,STEEL,.20)
    for side in (-1,1):  # 分段电池/动力舱低于甲板，不遮挡植物。
        z=side*(width*.5+.025)
        for start,end in zip(axles,axles[1:]):
            if end-start<2.2: continue
            x=(start+end)*.5  # 轮间设备舱中心。
            bevel(mesh,(x,.91,z),(end-start-1.86,.43,.25),DARK,.045,.08)
            box(mesh,(x,1.14,z+side*.02),(end-start-1.74,.045,.22),EDGE)
            for vent in (-.20,0,.20):
                box(mesh,(x+vent,.90,z+side*.135),(.045,.23,.025),STEEL)


# 陶瓷整流罩、夹层玻璃、电致发光油墨和接驳车的漆色。
CERAMIC = ((.84,.863,.82),.25,.49)
INK = ((.062,.099,.153),.30,.61)
CANOPY = ((.027,.105,.167),.09,.08)
COPPER = ((.92,.465,.13),.29,.69)
PLASMA = ((.09,.91,1.),.15,.17)
CORAL = ((1.,.048,.16),.18,.06)
CRIMSON = ((.62,.059,.104),.29,.47)


def saddle(mesh, x, y, z, width, length, mat, power=0., cut=.08, tag=0):
    """在 [param mesh] 的 [param x]、[param y]、[param z] 铺带倒角的铭板。
    [param width] [param length] 为尺寸，[param mat] 为涂层，[param power] 为灯光，
    [param cut] 控制削角，[param tag] 用负值标记动态表面。
    """
    face(mesh,ring(x,y,z,width,length,min(cut,width*.43,length*.43)),(0,1,0),mat,power,-tag)


def cockpit(mesh):
    """为 [param mesh] 构造楔形低车头、分段风挡、中脊、侧进风口和前导灯。"""
    # 不同宽度的横截面组成后掠座舱，两侧外伸的蓄电整流罩与驾驶席共用曲率。
    frames=[(-13.73,1.49,1.79,4.28),(-13.36,1.58,2.11,4.86),(-12.94,1.73,2.29,5.0),
            (-11.72,1.73,3.59,4.68),(-11.35,1.73,3.68,4.47),(-10.66,1.73,3.51,4.30),(-10.45,1.73,2.57,4.25)]
    for s in (-1,1):  # 左右翼。
        for i,(f,g) in enumerate(zip(frames,frames[1:])):  # 相邻站位。
            def skin(a,b,lift,mat,energy=0.,code=0):
                """用 [param a] 至 [param b] 的半宽比例在壳上抬高 [param lift] 米。
                [param mat]、[param energy] 和 [param code] 分别指定材质、发光与动态类型。
                """
                def node(t,k):
                    """返回 [param t] 横截面上 [param k] 比例处的车顶位置。"""
                    x,lo,hi,w=t  # 该处车底、车顶和侧缘。
                    return x,hi+lift-(hi-lo)*(.08*k*k+max(0.,k-.84)*1.73),s*w*k
                p=[node(f,a),node(f,b),node(g,b),node(g,a)]  # 有实际坡度的曲面片。
                n=np.cross(np.subtract(p[1],p[0]),np.subtract(p[3],p[0]))  # 法线随轮廓变化。
                face(mesh,p,n*np.sign(n[1]),mat,energy,-code)
            shell=CANOPY if i in (2,3) else INK if i in (1,5) else CERAMIC  # 风挡前后各有保护罩。
            for a,b in ((0.,.13),(.13,.52),(.52,.82),(.82,1.)):  # 中脊到侧缘。
                skin(a,b,0.,shell if a<.82 else INK,code=2 if shell==CANOPY and a<.82 else 0)
            skin(0.,.047,.03,CERAMIC)
            skin(.051,.066,.032,COPPER)
            skin(.788,.828,.029,CERAMIC)
            skin(.855,.893,.038,PLASMA,1.24)
            if i==2:
                skin(.455,.47,.029,INK)
            if i==1:
                skin(.11,.68,.043,PLASMA,1.96)
                skin(.69,.75,.042,WARM,1.32)
            side=[(x,lo,s*w) for x,lo,hi,w in (f,g)]+[(x,hi-(hi-lo)*.357,s*w) for x,lo,hi,w in (g,f)]  # 实体侧封。
            face(mesh,side,(0,0,s),INK if i<2 else CERAMIC)
        bevel(mesh,(-11.72,1.85,s*4.93),(2.67,.48,.78),CERAMIC,.08,.205)
        for j in range(6):  # 倾斜进气叶片。
            x=-12.3+j*.275  # 叶片中心。
            beam(mesh,(x,2.119,s*4.78),(x+.156,2.119,s*5.13),.101,INK,.058)
        bevel(mesh,(-11.29,2.35,s*4.86),(1.2,.54,.38),INK,.06,.14)
        box(mesh,(-11.29,2.45,s*5.059),(.96,.058,.028),PLASMA,1.6)
        beam(mesh,(-12.44,2.06,s*4.78),(-12.77,2.79,s*5.21),.077,STEEL)
        bevel(mesh,(-12.75,2.77,s*5.21),(.43,.179,.27),INK,.044,.078)
        box(mesh,(-12.77,2.76,s*5.35),(.29,.065,.035),WARM,2.)
        for j in range(4):  # 车顶接收器。
            saddle(mesh,-11.04,3.654,s*(.58+.73*j),.19,.49,INK)
            saddle(mesh,-11.07,3.668,s*(.58+.73*j),.07,.42,PLASMA,1.34)
    bevel(mesh,(-13.26,1.22,0),(.72,.59,9.63),INK,.107,.24)
    bevel(mesh,(-13.54,.87,0),(.57,.158,9.48),STEEL,.045,.22)
    for s in (-1,1):  # 近远大灯与遮光罩。
        box(mesh,(-13.633,1.281,s*3.81),(.08,.153,1.08),PLASMA,2.78)
        box(mesh,(-13.52,.982,s*4.52),(.42,.097,.17),WARM,1.4)
    for j in range(19):  # 中部鳃状百叶。
        box(mesh,(-13.63,1.19,-2.7+.3*j),(.09,.39,.058),STEEL)
    bevel(mesh,(-10.55,2.19,0),(.26,.81,9.46),INK,.042,.093)


def skirts(mesh,axles):
    """沿 [param axles] 的轮距把分体外壳、检修门和示廓灯合入 [param mesh]。"""
    for s in (-1,1):  # 道路两侧都保留真实的灯与倒影。
        z=5.44*s  # 轮外侧。
        for axle in axles:  # 每个轮拱用同一圆心。
            for j in range(14):  # 陶瓷眉板与琥珀色末端。
                a,b=[math.radians(6+12*k) for k in (j,j+1)]  # 扇形两端弧度。
                for inner,outer,mat,power in ((.831,.893,PLASMA if 1<=j<=12 else WARM,.88),(.92,1.037,CERAMIC,0.)):  # 同心弧灯与壳。
                    face(mesh,[(axle+r*math.cos(t),.78+r*math.sin(t),z) for r,t in ((inner,a),(outer,a),(outer,b),(inner,b))],(0,0,s),mat,power)
        for j,(l,r) in enumerate(zip(axles,axles[1:])):  # 轮间检修盖板。
            x,w=(l+r)/2,r-l-2.03  # 两侧让开轮眉。
            bevel(mesh,(x,1.05,z),(w,.97,.32),INK,.065,.14)
            bevel(mesh,(x,1.329,z+s*.16),(w*.91,.25,.14),CERAMIC,.04,.047)
            box(mesh,(x,.718,z+s*.184),(w*.78,.086,.038),CORAL if j==5 else PLASMA,1.47)
            for t in (-.25,0,.25):  # 底部通风切口。
                box(mesh,(x+w*t,.967,z+s*.164),(.127,.165,.043),STEEL)
        for j in range(10):  # 卡匣两侧有单独固定座和内收的导光条。
            x=(j-4.5)*1.85  # 与十列承载面共轴。
            bevel(mesh,(x,1.826,z),(1.81,.30,.327),INK,.042,.09)
            box(mesh,(x,1.883,z+s*.168),(1.63,.079,.032),PLASMA if j<9 else CORAL,1.47)
            saddle(mesh,x,1.989,z,1.59,.206,CERAMIC)
            saddle(mesh,x-.21,2.003,z,1.019,.075,INK)
            saddle(mesh,x+.61,2.007,z,.167,.083,WARM,1.1)

def player(contract):
    """前端动力舱、四路服务控制端与长种植台为一体化重载车。"""
    mesh=Mesh()  # 最终合并网格。
    height=contract["height"]  # 权威种植面高度。
    hx,hz=contract["soil"]  # 土壤外边界。
    gx,gz=contract["grid"]  # 可交互格子边界。
    axles=(-11.60,-7.80,-4.55,-1.30,1.95,5.20,8.45)  # 七组连续承重轮轴。
    chassis(mesh,-13.20,10.60,10.70,axles)
    bevel(mesh,(0,1.79,0),(2*hx+.19,.26,2*hz+.19),DARK,.035,.06)
    face(mesh,[(-hx,height,hz),(hx,height,hz),(hx,height,-hz),(-hx,height,-hz)],(0,1,0),((.24,.205,.155),.95,.0),soil=1.)
    for side in (-1,1):
        z=side*(hz+.105)  # 低矮压边只在非种植区。
        bevel(mesh,(0,1.955,z),(2*hx+.12,.13,.17),STEEL,.025,.035)
        box(mesh,(0,2.025,z),(2*hx-.10,.017,.055),EDGE)
        for x in (-8.3,-4.15,0,4.15,8.3):
            # 朝土壤内侧的暖工作灯，不使用发光边框包围整台车。
            bevel(mesh,(x,2.055,z),(1.28,.10,.15),DARK,.017,.035)
            box(mesh,(x,2.075,z-side*.079),(1.06,.035,.018),WARM,emission=.60)
            box(mesh,(x,1.46,side*5.40),(.17,.073,.025),WARM,emission=1.25)
        for x in (-6.2,-2.05,2.05,6.2):
            beam(mesh,(x-.63,1.30,z),(x+.63,1.64,z),.10,STEEL,.14)
    # 前端走廊与后端接驳区都高于底盘，和土壤为同一行走平面。
    for x,width in [(-9.95,1.0),(10.025,1.15)]:
        bevel(mesh,(x,height-.055,0),(width,.11,10.30),STEEL,.025,.07)
        for z in np.linspace(-4.75,4.75,24):
            box(mesh,(x,height+.004,float(z)),(width-.12,.007,.025),DARK)
    cockpit(mesh)
    skirts(mesh,axles)
    # 低于脚踝的框架压住四十个培养槽。窄边余下的检修区为真实防滑格板。
    for side in (-1,1):  # 玩家前后闸。
        for lane in range(4):  # 每行对应一组着陆指示。
            z=(lane-1.5)*2.45  # 中心深度。
            x=9.95*side  # 左侧供电与尾端卸载区。
            saddle(mesh,x,height+.021,z,.893,2.31,INK,tag=3 if side>0 else 4)
            for dz in (-1.02,1.02):  # 灯带防撞端盖。
                saddle(mesh,x,height+.035,z+dz,.71,.058,COPPER)
            saddle(mesh,x+.31*side,height+.038,z,.059,1.42,PLASMA if side<0 else WARM,.95)
    # 四条路线各有同高控制端，暴露服务走廊足以让进入控制区的威胁成立。
    for row in range(contract["rows"]):
        z=-gz+(row+5/6)*(2*gz/contract["rows"])  # 与原生僵尸脚点完全一致。
        bevel(mesh,(-10.52,2.275,z),(.33,.76,1.58),DARK,.045,.09)
        box(mesh,(-10.342,2.28,z),(.025,.55,1.33),PAINT)
        box(mesh,(-10.320,2.24,z+.45),(.026,.26,.032),EDGE)
        box(mesh,(-10.316,2.50,z-.40),(.028,.075,.25),((.39,.54,.47),.33,.04),emission=.28)
        for dz in (-.55,.55):
            box(mesh,(-10.319,2.28,z+dz),(.026,.58,.026),STEEL)
        box(mesh,(-10.335,2.685,z),(.05,.08,.54),DARK)
        # 小片斜向安全标记位于控制端脚下，没有荧光警戒线占画面。
        for offset in (-.30,.10):
            face(mesh,[(-10.18,height+.012,z+offset-.14),(-9.92,height+.012,z+offset),
                       (-9.92,height+.012,z+offset+.10),(-10.18,height+.012,z+offset-.04)],(0,1,0),OCHRE)
    return mesh


def raider(contract):
    """开放前端的追击登乘车；侧壁与卷帘货厢表明僵尸来自后方车厢。"""
    mesh=Mesh()  # 独立移动的实体车辆。
    height=contract["height"]  # 接桥后与玩家同一脚点高度。
    chassis(mesh,0,8.2,10.35,(1.45,4.30,6.95),((.23,.17,.16),.57,.51))
    bevel(mesh,(4.0,height-.07,0),(8.0,.14,10.15),DARK,.035,.10)
    for side in (-1,1):
        z=side*5.10  # 低护舷让最近行僵尸腿部可见。
        bevel(mesh,(4.20,2.17,z),(7.60,.46,.18),STEEL,.035,.10)
        for x in (1.10,4.1,7.4):
            box(mesh,(x,2.41,z),(.24,.045,.13),WARM,emission=.85)
            box(mesh,(x,1.50,z+side*.10),(.16,.065,.024),RED,emission=.85)
        beam(mesh,(.28,1.30,z),(.28,height+.03,z),.13,EDGE)
    for z in np.linspace(-4.80,4.80,19):
        box(mesh,(4.0,height+.004,float(z)),(7.7,.008,.038),STEEL)
    # 上车口靠近屏幕右缘。四块独立顶板、两侧的红色导轨和自动翻转的短舌板。
    for lane in range(4):  # 实际出怪行。
        z=(lane-1.5)*2.45  # 轨道中线。
        bevel(mesh,(1.62,height-.02,z),(3.20,.087,2.34),CRIMSON,.021,.114)
        saddle(mesh,1.62,height+.038,z,3.01,2.18,INK,tag=5)
        for s in (-1,1):  # 齿轨边缘。
            bevel(mesh,(1.53,height+.059,z+s*1.09),(2.94,.14,.128),STEEL,.022,.045)
            saddle(mesh,1.49,height+.14,z+s*1.09,2.60,.069,CORAL,1.29)
            bevel(mesh,(.182,height+.097,z+s*.97),(.38,.277,.281),CRIMSON,.047,.066)
            saddle(mesh,.182,height+.249,z+s*.97,.19,.116,WARM,2.1)
        for k in range(4):  # 逐片翻动的踏板。
            saddle(mesh,.237+.364*k,height+.073,z,.326,1.76,STEEL,tag=6)
    for s in (-1,1):  # 后车两翼的侧向警示灯。
        bevel(mesh,(1.4,1.467,5.25*s),(2.74,.32,.277),CRIMSON,.054,.091)
        box(mesh,(1.43,1.497,5.407*s),(2.35,.076,.046),CORAL,2.62)
    # 远端卷帘门。
    for z in (-3.70,-1.225,1.225,3.70):
        bevel(mesh,(6.80,2.70,z),(2.20,1.52,2.18),DARK,.09,.17)
        box(mesh,(5.675,2.65,z),(.035,1.18,1.78),((.16,.185,.18),.72,.18))
        for slat in range(6):
            box(mesh,(5.648,2.17+slat*.19,z),(.028,.032,1.78),STEEL)
    for z in (-4.45,4.45):
        bevel(mesh,(.10,1.75,z),(.42,.32,.60),STEEL,.055,.08)
    return mesh


def bridge(contract):
    """局部坐标顶面 Y=0；运行时置于 HEIGHT，只沿 X 伸长。"""
    mesh=Mesh()  # 可独立伸缩的接桥，不承担战斗碰撞。
    bevel(mesh,(1.55,-.085,0),(3.10,.17,10.00),STEEL,.028,.05)
    for z in (-4.60,-2.10,2.10,4.60):
        box(mesh,(1.55,-.23,z),(3.08,.24,.16),DARK)
    for lane in range(4):  # 各桥面分开显示压力灯和转动的横向格栅。
        z=(lane-1.5)*2.45  # 甲板中心。
        saddle(mesh,1.55,.025,z,3.09,2.399,INK,tag=7)
        for s in (-1,1):  # 低轨，保持四行互相通透。
            bevel(mesh,(1.55,.037,z+s*1.142),(3.08,.076,.095),STEEL,.016,.043)
            for k in range(5):  # 间断警戒灯。
                saddle(mesh,.31+k*.62,.09,z+s*1.142,.49,.061,CORAL if k>=3 else WARM,.814)
    for side in (-1,1):
        bevel(mesh,(1.55,.045,side*4.97),(3.08,.10,.10),DARK,.018,.025)
        for x in (.25,2.82):
            box(mesh,(x,.105,side*4.97),(.17,.025,.075),WARM,emission=.6)
    for x in (.05,1.05,2.05,3.05):
        box(mesh,(x,.008,0),(.025,.015,9.70),EDGE)
    return mesh


def alarm(contract):
    """四路控制灯单独成网格，失守时显示；正常状态只有暗色灯座。"""
    mesh=Mesh()  # 小网格统一闪烁，避免每盏灯独立节点/材质。
    gz=contract["grid"][1]  # 原生行脚点的纵深范围。
    for row in range(contract["rows"]):
        z=-gz+(row+5/6)*(2*gz/contract["rows"])
        box(mesh,(-10.303,2.685,z),(.02,.054,.45),RED,emission=2.0)
    return mesh


def main():
    """生成四个资源；以轻量 JSON 输出包围盒，供运行时锚点复核。"""
    contract=geometry_contract()  # 正式几何尺寸。
    report={"contract":contract,"assets":{}}  # 仅输出构建证据，不写诊断进游戏。
    for name,builder in (("convoy_player",player),("convoy_raider",raider),("convoy_bridge",bridge),("convoy_alarm",alarm)):
        mesh=builder(contract)
        mesh.write(name)
        report["assets"][name]={"vertices":len(mesh.vertices),"triangles":len(mesh.indices)//3,
                               "min":[min(vertex[axis] for vertex in mesh.vertices) for axis in range(3)],
                               "max":[max(vertex[axis] for vertex in mesh.vertices) for axis in range(3)]}
    print(json.dumps(report,ensure_ascii=False),flush=True)


if __name__=="__main__":
    main()
