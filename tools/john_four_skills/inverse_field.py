"""从已批准预览导出数值逆变换。只保存坐标，不保存任何画面帧。"""
import math # math 提供骨段旋转角与三角函数。
import numpy as np # np 提供批量关节坐标、网格及权重运算。
import cv2 as cv # cv 提供数值场重采样、距离场和导出阶段的光流。

## 将 [param value] 钳制到零至一并返回三次平滑进度，支持标量或数组。
def smooth(value):
    value=np.clip(value,0,1) # value 是钳制到零至一的插值输入。
    return value*value*(3-2*value)

## 在 [param xy] 指定的画布坐标重采样 [param field]；[param size] 为画布宽高，越界取最近边界。
def sample_grid(field,xy,size):
    # 固定网格端点对齐，避免半像素偏移造成角色边缘抖动。
    grid=np.float32(xy)/np.float32([size[0]-1,size[1]-1])*np.float32([field.shape[1]-1,field.shape[0]-1]) # grid 将画布像素坐标换算为数值网格的连续采样坐标。
    return cv.remap(np.float32(field),grid,None,cv.INTER_LINEAR,borderMode=cv.BORDER_REPLICATE)

## [param rig] 提供源画、网格和约束；[param points] 为目标关节；[param a]、[param b] 是源画编号。
## [param progress] 是逐关节交接进度，[param is_barrage] 选择过载的独立部件策略；返回双源逆场和交接权重。
def inverse_maps(rig,points,a,b,progress,is_barrage):
    # 位置、骨骼外缘约束和刚性掌面沿用预览，拓扑在整个技能中固定。
    names=rig.names;lookup={name:i for i,name in enumerate(names)} # names 为关节名序列；lookup 把枚举中的名称 name 映射到索引 i。
    dst=rig.control(points) if is_barrage else rig._control(points) # dst 是当前姿态的关节、掌缘和画布边界约束点。
    sources=rig.src if is_barrage else rig.src_extra # sources 保存各原画对应的完整源约束点。
    g=rig.g;size=rig.canvas_size # g 是展平的目标采样网格；size 是预览画布的宽高像素。
    delta=g[:,None,:]-dst[None,:,:] # delta 是每个目标采样点相对各约束点的位移。
    weights=1./np.power(np.sum(delta*delta,axis=2)+9,1.43 if is_barrage else 1.45) # weights 是随约束点距离衰减的局部蒙皮权重。
    if is_barrage and a!=b:
        # 身体层完全排除两臂的跨胸控制点；两条手臂由独立遮挡层接管。
        excluded=[lookup[side+name] for side in ['l','r'] for name in ['upper','wrist','hand','finger']] # excluded 收集需排除的手臂控制点；side 为左右前缀，name 为骨点后缀。
        excluded+=list(range(len(names),len(names)+8));weights[:,excluded]=0 # 补入八个掌缘约束索引，使身体权重不受跨胸手臂牵引。
    weights/=weights.sum(1,keepdims=True) # 逐采样点归一化权重，供局部重心和变换共用。
    pc=weights@dst;pd=dst[None,:,:]-pc[:,None,:] # pc 是目标约束重心；pd 是各目标约束相对重心的位移。
    denominator=np.sum(weights*np.sum(pd*pd,axis=2),axis=1)+.00001 # denominator 是加权目标方差，微量正数避免退化骨架除零。
    dg=g-pc # dg 是目标采样点相对局部重心的位移。
    keys=[('lwrist','lhand','lfinger'),('rwrist','rhand','rfinger')] # keys 保存左右手腕、掌心和指端的约束名称。
    fields=[] # fields 依次收集两个源的连续逆坐标场。
    for source in (a,b): # source 是本轮求解的原画编号。
        q=sources[source];qc=weights@q;qd=q[None,:,:]-qc[:,None,:] # q 是源约束点；qc 是对应局部重心；qd 是源约束相对重心的位移。
        av=np.sum(weights*np.sum(pd*qd,axis=2),axis=1)/denominator # av 是局部相似变换的实部系数。
        bv=np.sum(weights*(pd[:,:,0]*qd[:,:,1]-pd[:,:,1]*qd[:,:,0]),axis=1)/denominator # bv 是局部相似变换的旋转虚部系数。
        mapped=qc+np.stack([av*dg[:,0]-bv*dg[:,1],bv*dg[:,0]+av*dg[:,1]],1) # mapped 保存每个目标格点对应的源画布位置。
        eye=points[lookup['eye']];source_eye=rig.pts[source][lookup['eye']] # eye 是目标眼部锚点；source_eye 是当前原画中的眼部锚点。
        radius=[42.,42.] if is_barrage else [46.,50.] # radius 是头部刚性保护区域的横纵半径。
        rr=np.sum(((g-eye)/radius)**2,axis=1) # rr 是格点到眼部中心的归一化平方距离。
        rigid=1-smooth((rr-(.45 if is_barrage else .50))/(.65 if is_barrage else .70)) # rigid 是头部平移约束的局部混合权重。
        mapped=mapped*(1-rigid[:,None])+(g+source_eye-eye)*rigid[:,None] # 以局部权重锁住头部，避免脸部随身体蒙皮拉伸。
        for side,hand_keys in enumerate(keys if not (is_barrage and a!=b) else []): # side 是左右手序号；hand_keys 是该手的三个解剖约束名。
            ids=[lookup[name] for name in hand_keys] # ids 是手部约束索引；name 是当前查询的关节名。
            dw,dp,df=points[ids];sw,sp,sf=rig.pts[source][ids] # dw、dp、df 是目标腕、掌、指；sw、sp、sf 是对应源位置。
            dv=df-dw;sv=sf-sw # dv 是目标腕至指的方向；sv 是源腕至指的方向。
            angle=math.atan2(sv[1],sv[0])-math.atan2(dv[1],dv[0]) # angle 是目标掌面转回源掌面的弧度角。
            scale=np.clip(np.linalg.norm(sv)/max(np.linalg.norm(dv),1),.52,1.9) # scale 是受上下限约束的源掌面相对目标掌面尺寸比。
            v=g-dp;c,s=math.cos(angle)*scale,math.sin(angle)*scale # v 是格点相对目标掌心的位移；c、s 是含尺寸比的旋转系数。
            fixed=sp+np.stack([c*v[:,0]-s*v[:,1],s*v[:,0]+c*v[:,1]],1) # fixed 是掌面刚性约束产生的源坐标。
            radii=[[(55,54),(61,57)],[(41,43),(44,45)],[(43,41),(43,42)]] # radii 按震击原画编号和左右手记录保护半径。
            radius=([49.,50.] if source==0 else ([32.,37.] if side==0 else [52.,62.])) if is_barrage else radii[source][side] # radius 选取当前技能、原画及手侧对应的掌面保护半径。
            rr=np.sum(((g-dp)/(np.array(radius)/scale))**2,axis=1) # rr 是目标掌心保护椭圆内的归一化平方距离。
            weight=1-smooth((rr-(.35 if is_barrage else .36))/(.68 if is_barrage else .70)) # weight 是掌面刚性映射与身体映射的交接权重。
            mapped=mapped*(1-weight[:,None])+fixed*weight[:,None] # 只在掌面保护区逐渐接入刚体映射。
        if is_barrage and a!=b:
            # 胸核保持圆形，不随躯干局部权重发生橡皮式拉伸。
            core=lookup['core'];rr=np.sum(((g-points[core])/[33,35])**2,axis=1) # core 是胸核关节索引；rr 是胸核保护椭圆的归一化平方距离。
            lock=1-smooth((rr-.65)/.55) # lock 是保持胸核圆形的局部刚性权重。
            mapped=mapped*(1-lock[:,None])+(g+rig.pts[source][core]-points[core])*lock[:,None] # 以胸核平移映射替换保护区内的身体形变。
            for prefix in ['l','r']: # prefix 是当前处理脚部的左右前缀。
                toe,heel=[lookup[prefix+name] for name in ['toe','heel']] # toe、heel 是脚尖和脚跟索引；name 是对应骨点后缀。
                dc=(points[toe]+points[heel])*.5;sc=(rig.pts[source][toe]+rig.pts[source][heel])*.5 # dc 是目标脚底中点；sc 是当前源脚底中点。
                dv=points[heel]-points[toe];sv=rig.pts[source][heel]-rig.pts[source][toe] # dv 是目标脚底方向；sv 是源脚底方向。
                angle=math.atan2(sv[1],sv[0])-math.atan2(dv[1],dv[0]) # angle 是目标脚底转回源脚底的弧度角。
                factor=np.clip(np.linalg.norm(sv)/max(np.linalg.norm(dv),1),.75,1.3) # factor 是限制在合理范围的脚底尺寸比。
                c,s=math.cos(angle)*factor,math.sin(angle)*factor;v=g-dc # c、s 是含尺寸比的旋转系数；v 是格点相对目标脚底中点的位移。
                fixed=sc+np.stack([c*v[:,0]-s*v[:,1],s*v[:,0]+c*v[:,1]],1) # fixed 是足部刚性约束下的源坐标。
                rr=np.sum(((g-dc-[0,-28])/[80,60])**2,axis=1);lock=1-smooth((rr-.6)/.6) # rr 是足部保护椭圆的归一化平方距离；lock 是其混合权重。
                mapped=mapped*(1-lock[:,None])+fixed*lock[:,None] # 在足部保护区接入刚性映射，保持鞋底和甲片形状。
        fields.append(np.float32(mapped.reshape(rig.gh,rig.gw,2)))
    named=weights[:,:len(names)] # named 只保留解剖关节权重，不把额外掌缘或画布边界计入材质交接。
    mix=(named@progress)/np.maximum(named.sum(1),1e-7) # mix 是按局部关节权重汇总的双源交接进度。
    mix=smooth((mix.reshape(rig.gh,rig.gw)-(.19 if is_barrage else .18))/(.62 if is_barrage else .64)) # 将交接进度限制在技能规定的平滑窗口。
    if is_barrage:return fields[0],fields[1],mix
    if a==b or progress.max()<.001:return fields[0],fields[0],mix*0
    if progress.min()>.999:return fields[1],fields[1],mix*0+1
    # 光流仅在导出时注册装甲细节；运行时没有视频、图集或图像解算。
    full=[sample_grid(field,rig.xy,size) for field in fields] # full 是两个全分辨率逆场；field 是当前待放大的微型数值场。
    images=[cv.remap(rig.images[source],field,None,cv.INTER_LINEAR) for source,field in zip((a,b),full)] # images 是临时重采样的双源原画；source 与 field 分别是源编号和逆场。
    small=(size[0]//2,size[1]//2) # small 是导出阶段光流估计使用的半尺寸。
    gray=[np.uint8(np.clip(cv.resize(im[:,:,:3].mean(2)*.82+im[:,:,3]*.18,small)*255,0,255)) for im in images] # gray 是双源光流输入；im 是当前图像，灰度混入轮廓以稳定装甲匹配。
    protect=smooth((np.sum(((g-eye)/[42,49])**2,axis=1)-.6)/1.3) # protect 限制眼部附近的光流修正强度。
    for hand_keys in keys: # hand_keys 是当前手部的腕、掌、指约束名。
        for key,radius in zip(hand_keys,[50,58,37]): # key 是受保护的手部关节；radius 是对应保护半径。
            protect*=smooth((np.sum(((g-points[lookup[key]])/radius)**2,axis=1)-.62)/.75) # 累乘手部保护权重，避免光流扭曲掌面和手指。
    for side in range(2): # side 是当前光流的源侧，另一侧作为匹配目标。
        flow=cv.resize(rig.flow.calc(gray[side],gray[1-side],None),size)*2 # flow 是恢复到画布像素尺度的双源光流位移。
        at_grid=cv.remap(flow,np.float32(g.reshape(rig.gh,rig.gw,2)),None,cv.INTER_LINEAR) # at_grid 是光流在固定数值格点处的采样。
        factor=mix if side==0 else 1-mix # factor 是当前源参与光流校正的交接比例。
        limit=6 if is_barrage else 44 # limit 是单方向光流位移的像素限幅。
        shifted=g.reshape(rig.gh,rig.gw,2)-np.clip(at_grid,-limit,limit)*protect.reshape(rig.gh,rig.gw,1)*factor[:,:,None] # shifted 是经限幅、解剖保护和交接比例修正后的目标采样位置。
        fields[side]=sample_grid(fields[side],shifted,size) # 将修正位置重采样回固定逆坐标网格。
    return fields[0],fields[1],mix

## 按 [param rig] 的既有原画，为源编号 [param source]、手侧前缀 [param side] 返回上臂、前臂和掌面覆盖。
def arm_masks(rig,source,side):
    # 上臂、前臂与完整掌面分别定界，腕部保留有限搭接，避免掌面重复取样。
    ids={name:i for i,name in enumerate(rig.names)};p=rig.pts[source];xy=rig.xy;masks=[] # ids 按名称 name 建立索引 i；p 是源关节，xy 是画布格点，masks 收集骨段遮罩。
    radius=([[52,58],[70,76]] if source==0 else [[46,43],[70,76]])[0 if side=='l' else 1] # radius 是当前原画与手侧的完整掌面椭圆半径。
    rr=np.sum(((xy-p[ids[side+'hand']])/radius)**2,axis=-1) # rr 是画布像素相对源掌心的归一化平方距离。
    hand=1-smooth((rr-.86)/.22) # hand 是带软边的完整掌面覆盖权重。
    widths=([[39,42],[43,61]] if source==0 else [[21,22],[29,50]])[0 if side=='l' else 1] # widths 是当前原画上臂和前臂胶囊的半宽。
    for first,last,radius in [('shoulder_base','upper',widths[0]),('upper','wrist',widths[1])]: # first、last 是当前骨段的两端后缀；radius 是该段胶囊半宽。
        a,b=p[ids[side+first]],p[ids[side+last]];d=b-a # a、b 是源骨段端点；d 是从起点到终点的方向。
        along=np.clip(np.sum((xy-a)*d,axis=-1)/max(float(d@d),1),0,1) # along 是像素在线段上的投影进度，端部限制为胶囊圆帽。
        distance=np.linalg.norm(xy-a-along[...,None]*d,axis=-1) # distance 是像素到骨段中心线的最短距离。
        masks.append((1-smooth((distance-radius+1)/3))*(1-smooth((hand-.82)/.18)))
    return masks+[hand]

## [param rig] 须已缓存部件距离场；[param points] 是目标关节，[param source]、[param side] 选择原画和手侧。
## 返回三个独立连续逆场及对应目标轮廓，保留掌面刚性和腕部连接。
def arm_maps(rig,points,source,side):
    # 腕部以整掌的真实刚体位置为准，伸缩前臂连接它，禁止在掌根拉出裂口。
    ids={name:i for i,name in enumerate(rig.names)};original=rig.pts[source];g=rig.g # ids 按名称 name 建立索引 i；original 是源姿态；g 是目标采样格点。
    wi,hi,fi=[ids[side+name] for name in ['wrist','hand','finger']] # wi、hi、fi 是腕、掌、指索引；name 为当前骨点后缀。
    dv=points[fi]-points[wi];sv=original[fi]-original[wi] # dv 是目标腕指轴；sv 是源腕指轴。
    angle=math.atan2(sv[1],sv[0])-math.atan2(dv[1],dv[0]);c,s=math.cos(angle),math.sin(angle) # angle 是掌面逆旋转角；c、s 是对应余弦与正弦。
    v=g-points[hi];hand=original[hi]+np.stack([c*v[:,0]-s*v[:,1],s*v[:,0]+c*v[:,1]],1) # v 是目标格点相对掌心的位移；hand 是完整掌面的刚性逆坐标。
    offset=original[wi]-original[hi];wrist=points[hi]+[c*offset[0]+s*offset[1],-s*offset[0]+c*offset[1]] # offset 是源腕相对掌心的位移；wrist 是刚性掌面对应的真实目标腕位。
    dst=points.copy();dst[wi]=wrist;maps=[] # dst 是校正腕位后的目标关节副本；maps 依次收集三个连续骨段映射。
    for first,last in [('shoulder_base','upper'),('upper','wrist')]: # first、last 是当前上臂或前臂的两端关节后缀。
        a,b=dst[[ids[side+first],ids[side+last]]];sa,sb=original[[ids[side+first],ids[side+last]]] # a、b 是目标骨段端点；sa、sb 是对应源端点。
        d=b-a;length=max(np.linalg.norm(d),1);axis=d/length;normal=np.array([-axis[1],axis[0]]) # d 是目标骨段方向，length 是保底长度，axis 是单位轴，normal 是横向法线。
        v=sb-sa;unit=v/max(np.linalg.norm(v),1);sn=np.array([-unit[1],unit[0]]) # v 是源骨段方向；unit 是源单位轴；sn 是源横向法线。
        maps.append(sa+np.outer((g-a)@axis,v/length)+np.outer((g-a)@normal,sn))
    maps.append(hand);maps=[np.float32(m.reshape(rig.gh,rig.gw,2)) for m in maps] # maps 追加掌面后统一还原网格形状；m 是当前连续逆场。
    distances=[cv.remap(distance,m,None,cv.INTER_LINEAR,borderMode=cv.BORDER_CONSTANT,borderValue=-32) for distance,m in zip(rig.arm_distances[source][side],maps)] # distances 保存各段目标轮廓；distance 是源段距离场，m 是对应逆坐标场。
    # 每段单独输出连续仿射UV，禁止在粗格内切换不同关节坐标系。
    return list(zip(maps,distances))

## 按 [param rig]、目标关节 [param points]、双源编号 [param a]、[param b] 及关节进度 [param progress] 建立数值层。
## 首次调用缓存源部件轮廓；主动作返回单层，过渡按身体、远臂三段、近臂三段返回七层。
def barrage_layers(rig,points,a,b,progress):
    # 过渡为身体加六个连续关节层；主动作依旧单层，不增加常驻帧图。
    ma,mb,mix=inverse_maps(rig,points,a,b,progress,True) # ma、mb 是双源身体逆场；mix 是身体材质交接权重。
    if a==b:return [(ma,mb,mix,np.zeros_like(mix))]
    if not hasattr(rig,'part_distances'):
        rig.part_distances=[];rig.part_cuts=[];rig.arm_distances=[] # rig.part_distances 缓存身体及双臂轮廓；part_cuts 缓存身体剔除区；arm_distances 缓存六段轮廓。
        for source,image in enumerate(rig.images): # source 是原画编号；image 是该原画在统一画布中的预乘颜色与透明度。
            parts={side:arm_masks(rig,source,side) for side in ['l','r']};arm_distances={} # parts 按左右 side 保存三个段遮罩；arm_distances 收集当前原画的分段距离场。
            for side in ['l','r']: # side 是当前处理手臂的左右前缀。
                arm_distances[side]=[] # 为当前手侧依次收集上臂、前臂和掌面的距离场。
                for mask in parts[side]: # mask 是当前上臂、前臂或掌面的覆盖权重。
                    binary=np.uint8(image[:,:,3]*mask>.5) # binary 是原画透明度与当前骨段遮罩相交后的二值轮廓。
                    arm_distances[side].append(cv.distanceTransform(binary,cv.DIST_L2,3)-cv.distanceTransform(1-binary,cv.DIST_L2,3))
            rig.arm_distances.append(arm_distances)
            left=np.maximum.reduce(parts['l']);right=np.maximum.reduce(parts['r']) # left、right 分别是左右手臂三个段遮罩的并集。
            body=(1-left)*(1-right) # body 是剔除两臂后的身体覆盖权重。
            if source==0:
                # 只保护站姿实际可见的胸甲，不能把AIM跨胸旧臂作为躯干补底。
                guard=np.zeros(body.shape,np.float32) # guard 是只保护站姿可见胸甲的内部区域。
                cv.fillConvexPoly(guard,np.int32([[267,292],[355,274],[447,295],[416,408],[384,425],[290,408]]),1)
                body=np.maximum(body,guard) # 将受保护胸甲恢复到身体层，不恢复外侧旧臂。
            masks=[body,left,right];distances=[] # masks 依次为身体、左臂和右臂；distances 收集对应距离场。
            for mask in masks: # mask 是当前完整身体或手臂覆盖权重。
                binary=np.uint8(image[:,:,3]*mask>.5) # binary 是原画透明度与当前整体遮罩相交后的轮廓。
                distances.append(cv.distanceTransform(binary,cv.DIST_L2,3)-cv.distanceTransform(1-binary,cv.DIST_L2,3))
            rig.part_distances.append(distances);rig.part_cuts.append(1-body)
    # 原画胸甲在遮挡臂离开后接管补底，保持真实颜色、避免两张剔除区相交成洞。
    da=cv.remap(rig.part_distances[a][0],ma,None,cv.INTER_LINEAR,borderMode=cv.BORDER_CONSTANT,borderValue=-32) # da 是源 a 的身体距离场在目标姿态中的采样。
    db=cv.remap(rig.part_distances[b][0],mb,None,cv.INTER_LINEAR,borderMode=cv.BORDER_CONSTANT,borderValue=-32) # db 是源 b 的身体距离场在目标姿态中的采样。
    cut_a=cv.remap(rig.part_cuts[a],ma,None,cv.INTER_LINEAR) # cut_a 是源 a 在目标姿态中的手臂剔除权重。
    cut_b=cv.remap(rig.part_cuts[b],mb,None,cv.INTER_LINEAR) # cut_b 是源 b 在目标姿态中的手臂剔除权重。
    mix=np.where((cut_a>.5)&(db>0),1,mix);mix=np.where((cut_b>.5)&(da>0),0,mix) # 被一源手臂切掉的区域优先使用另一源仍可见的身体像素。
    # 胸侧原画视角负空间也需补底：不能只检测被臂遮挡的胶囊切口。
    core=points[rig.names.index('core')];waist=points[rig.names.index('waist')] # core、waist 是目标胸核与腰部位置，用于限定内部补底范围。
    torso=((rig.g[:,0]>core[0]-125)&(rig.g[:,0]<core[0]+95)&(rig.g[:,1]>core[1]-80)&(rig.g[:,1]<waist[1]+14)).reshape(mix.shape) # torso 是目标网格中允许跨源补底的胸腰区域。
    mix=np.where(torso&(da>0)&(db<2),0,mix);mix=np.where(torso&(db>0)&(da<2),1,mix) # 只在内部躯干用仍有覆盖的原画补足另一源的负空间。
    layers=[(ma,mb,np.float32(mix),np.float32(da*(1-mix)+db*mix))] # layers 从身体层开始收集两套逆场、交接权重和目标轮廓。
    ids={name:i for i,name in enumerate(rig.names)} # ids 将关节名称 name 映射到枚举索引 i。
    near=float(progress[[ids['r'+name] for name in ['upper','wrist','hand','finger']]].mean()) # near 是近侧手臂的平均交接进度；name 遍历其上臂、腕、掌、指。
    for side in ['l','r']: # side 决定先添加远臂，再添加近臂，保持遮挡顺序。
        left=arm_maps(rig,points,a,side);right=arm_maps(rig,points,b,side) # left、right 分别保存源 a、源 b 的三个独立骨段映射及轮廓。
        amount=float(progress[[ids[side+name] for name in ['upper','wrist','hand','finger']]].mean()) # amount 是当前手侧的平均交接进度；name 遍历上臂、腕、掌、指。
        # AIM远臂原画下缘被近臂遮挡，入场等遮挡到位才换；退场先换完整站姿臂。
        material=(smooth((near-.88)/.10) if a==0 else smooth((near-.02)/.10)) if side=='l' else smooth((amount-.38)/.24) # material 是依照近臂遮挡条件调整后的当前手臂材质交接比例。
        # 交接仅在相同关节的局部轮廓内进行，避免甲片与手型一帧整块翻换。
        weight=np.full((rig.gh,rig.gw),material,np.float32) # weight 将当前手臂交接比例填入固定网格。
        for (ma,da),(mb,db) in zip(left,right): # ma、da 是源 a 的当前段逆场和轮廓；mb、db 是源 b 的对应数据。
            layers.append((ma,mb,weight,np.float32(da*(1-weight)+db*weight)))
    return layers
