"""导出原画逆UV数值轨、关节事件表及微型轮廓距离场，正式工程不保存帧图。"""
from pathlib import Path # Path 负责本次导出目录与源素材路径。
import sys,os,json,zlib,struct,shutil,math # sys 读参数和搜索路径，os 限制线程，json 写元信息，zlib 压缩，struct 写二进制头，shutil 当前未使用，math 计算时序曲线。
for key in ['OPENBLAS_NUM_THREADS','OMP_NUM_THREADS','MKL_NUM_THREADS']: # key 是需限制为单线程的数值库环境变量名。
    os.environ[key]='1' # 导出阶段固定数值库线程数，避免与验收录制争用。
import numpy as np # np 提供网格、关节和二进制通道数组操作。
import cv2 as cv # cv 提供源轮廓距离场计算及重采样。
from PIL import Image # Image 读取既有原画并做裁边与尺寸归一。
from inverse_field import inverse_maps,barrage_layers # inverse_maps 求单层逆场；barrage_layers 求过载的连续部件层。

## 按命令行的动作名和输出目录导出数值轨、源轮廓和事件；仅写本次暂存目录，正式资源由转换器安装。
def main():
    # 输出只进入本次暂存目录；根代理统一审阅后安装到工程。
    action=sys.argv[1];out=Path(sys.argv[2]);out.mkdir(parents=True,exist_ok=True) # action 是动作名；out 是本次暂存目录，缺失时创建。
    root=Path(r'C:\Dev\PvZ');barrage=action=='barrage' # root 是现有工程工作目录；barrage 决定使用过载或震击预览。
    source=root/'_review'/('barrage-preview' if barrage else 'earthbreaker-preview-v2') # source 指向对应的已批准预览及其原画。
    sys.path.insert(0,str(source));cv.setNumThreads(1)
    if barrage:
        import rig as module # module 是过载预览骨架与时序模块。
        rig=module.Rig();duration=18.5;art_names=['stand','aim'];shifts=[(0,0),(-63,7)] # rig 是预览驱动；duration 是动作秒数；art_names 是源姿势名；shifts 是源画布偏移。
        # 起手与卸力用五次曲线衔接，关节速度、加速度在边界均归零。
        ## [param t] 为当前秒数，[param a]、[param b] 为起止秒数；返回区间外钳制的五次进度，端点速度及加速度归零。
        def quintic_phase(t,a,b):
            x=float(np.clip((t-a)/(b-a),0,1));return x*x*x*(x*(x*6-15)+10) # x 是钳制后的区间进度，返回五次平滑曲线值。
        original_transition=rig.transition # original_transition 保留原预览的绑定过渡方法。
        ## [param a]、[param b] 为起止姿态，[param t] 为过渡秒数，[param entry] 区分起手和收势。
        ## 暂借原预览过渡计算关节，返回原权重与修正位置；结束时恢复被替换的模块函数。
        def refined_transition(a,b,t,entry):
            old=module.phase;module.phase=quintic_phase # old 暂存原平滑函数，临时换入五次曲线。
            try:w,p=original_transition(a,b,t,entry) # w 是各关节交接权重；p 是本次过渡的关节坐标。
            finally:module.phase=old # 无论调用是否成功，均恢复原模块的平滑函数。
            # 去除旧恢复曲线起点的非零下沉，防止接管第一帧突然跳动。
            if not entry:
                correction=15*math.exp(-(.72/.46)**2)*(1-quintic_phase(t,0,.42)) # correction 是恢复起点额外下沉的逐渐撤销量，单位为局部像素。
                for group in ['torso','head','tankL','tankR','armL','armR']: # group 是需消除起点下沉的上半身骨骼组名。
                    for name in module.GROUPS[group]:p[module.idx[name],1]-=correction # name 是当前组内关节，只校正其竖直坐标。
            return w,p
        rig.transition=refined_transition # 仅本次导出驱动使用保留原时序的细化过渡。
    else:
        import rig as module # module 是震击预览的关节定义与源素材配置。
        from rig_v2 import RigV2 # RigV2 是已批准震击修订版的姿态驱动。
        rig=RigV2();duration=15.5;art_names=['stand','lift','land'];shifts=module.SHIFT # rig 是震击驱动；duration 是动作秒数；art_names 是源姿势名；shifts 沿用预览画布偏移。
    rig.names=module.NAMES;rig.canvas_size=module.SIZE # rig.names 记录解剖名称，rig.canvas_size 记录统一画布尺寸。
    sizes=[];art_paths=[];frame_data=[];modes=[];anchors=[] # sizes 存源画布矩形，art_paths 存资源名，frame_data 存数值块，modes 存双源编号，anchors 存关节轨。
    frame_layers=[];frame_offsets=[];raw_offset=0 # frame_layers 存每帧层数；frame_offsets 存字节起点；raw_offset 累计未压缩字节长度。
    for name,shift in zip(art_names,shifts): # name 是当前源姿势；shift 是该姿势相对统一画布的偏移。
        original=Image.open(source/(name+'.webp')).convert('RGBA');bbox=original.getbbox() # original 是既有透明原画；bbox 是其非透明包围盒。
        image=original.crop(bbox);w=round(image.width*550/image.height) # image 是裁边后的原画；w 是按角色高550像素等比归一后的宽度。
        x=round(module.O[0]-w/2+shift[0]);y=round(module.O[1]+shift[1]) # x、y 是该归一原画在预览画布中的左上角像素。
        sizes.append((x,y,w,550))
        asset='stand' if name=='stand' else ('barrage_aim' if barrage else 'earthbreaker_'+name) # asset 是工程内复用站姿或保存批准姿势的资源名。
        art_paths.append(asset)
        if name!='stand':image.save(out/(asset+'.webp'),lossless=True)
        normalized=image.resize((w,550),Image.Resampling.LANCZOS) # normalized 只为低分辨率距离场提供归一原画。
        alpha=np.asarray(normalized)[:,:,3];mask=np.uint8(alpha>127) # alpha 是源透明度；mask 是按半透明阈值得到的内部轮廓。
        sdf=cv.distanceTransform(mask,cv.DIST_L2,3)-cv.distanceTransform(1-mask,cv.DIST_L2,3) # sdf 是内部为正、外部为负的像素距离场。
        data=np.uint8(np.clip(sdf/64+.5,0,1)*255+.5).tobytes() # data 将正负32像素的轮廓距离量化为R8字节。
        (out/(asset+'.sdfbin')).write_bytes(struct.pack('<3I',w,550,len(data))+zlib.compress(data))
    frame_count=round(duration*48)+1 # frame_count 按48帧每秒包含动作首尾两个端点。
    for index in range(frame_count): # index 是当前导出的零基帧索引。
        t=index/48;a,b,progress,points=rig.state(t) # t 是动作秒数；a、b 是双源编号；progress 是关节交接权重；points 是实际姿态。
        if barrage:layers=barrage_layers(rig,points,a,b,progress) # layers 是过载当前帧的单层主动作或七层过渡数据。
        else:
            ma,mb,mix=inverse_maps(rig,points,a,b,progress,False) # ma、mb 是震击双源逆场；mix 是两源交接权重。
            layers=[(ma,mb,mix,None)] # layers 为震击保留兼容的单层格式，不附加部件轮廓通道。
        maps=[];weights=[] # maps 收集各层RGBAH字节；weights 收集各层R8或RG8字节。
        for ma,mb,mix,distance in layers: # ma、mb 是当前层双源逆场；mix 是交接权重；distance 是目标部件距离场。
            uv=[] # uv 收集当前层归一化后的两套源坐标。
            for mapped,source_index in [(ma,a),(mb,b)]: # mapped 是当前逆场；source_index 是其对应的原画编号。
                x,y,w,h=sizes[source_index];uv.append((mapped-[x,y])/[w,h]) # x、y 是源矩形起点；w、h 是尺寸，用于将画布位置换为原画UV。
            maps.append(np.concatenate(uv,axis=2).astype('<f2').tobytes())
            if barrage:
                # 按采样格交错写入RG，而非先写一幅R平面再写一幅G平面。
                coverage=np.clip(distance/64+.5,0,1) if len(layers)>1 else np.zeros_like(mix) # coverage 将部件距离映射到零至一；单层时第二通道不参与绘制。
                channels=np.stack([np.clip(mix,0,1),coverage],axis=-1) # channels 按每格交错保存交接权重和部件距离，匹配运行时RG8。
            else:channels=np.clip(mix,0,1) # channels 在旧单层格式中只保存交接权重。
            weights.append(np.uint8(channels*255+.5).tobytes())
        chunk=b''.join(maps)+b''.join(weights) # chunk 先拼接全部层坐标，再拼接全部层权重，形成当前帧数值块。
        frame_offsets.append(raw_offset);frame_layers.append(len(layers));raw_offset+=len(chunk) # 先记录本帧偏移与层数，再推进下一帧的字节起点。
        frame_data.append(chunk);modes.extend([a,b])
        anchors.extend((points-module.O-[0,550]).astype('<f4').flatten().tolist())
        if index%96==0:print('POSE',action,index,frame_count,flush=True)
    raw=b''.join(frame_data) # raw 是按帧连接的完整未压缩数值轨。
    metadata={'fps':48,'count':frame_count,'columns':rig.gw,'rows':rig.gh,'size':list(module.SIZE), # metadata 记录网格、时序、双源选择和关节信息，供资源转换器读取。
              'origin':(-module.O-[0,550]).tolist(),'arts':art_paths,'names':module.NAMES,
              'modes':modes,'raw_size':len(raw),'anchors':anchors}
    if barrage:metadata.update(layers=7,mix_channels=2,frame_layers=frame_layers,frame_offsets=frame_offsets) # 过载元信息记录固定七层GPU容量及逐帧实际层数、字节偏移。
    header=json.dumps(metadata,separators=(',',':')).encode() # header 是紧凑UTF-8元信息，用四字节长度头定位后续压缩数据。
    (out/(action+'.posebin')).write_bytes(struct.pack('<I',len(header))+header+zlib.compress(raw,6))
    if barrage:
        shots=[] # shots 收集与预览相同的发射事件及原生角色局部出生点。
        for birth,side,target,speed,kind,seed,gain in rig.events.shots: # birth 是出生秒数，side 是手侧，target 是目标纵坐标，speed 是速度，kind 是类型，seed 是种子，gain 是光强。
            points=rig.state(birth)[3];origin=points[module.idx['lhand' if side==0 else 'rhand']]-module.O-[0,550] # points 是实际发射时姿态；origin 是对应手掌相对角色脚底原点的位置。
            screen=np.array([1152*.82,576*.772])+origin*.465 # screen 是批准预览构图中的掌心像素位置，用于保持射击方向。
            direction=np.array([140-screen[0],target-screen[1]]);direction/=np.linalg.norm(direction) # direction 是从掌心指向预览目标位置的归一化方向。
            shots.append([birth,side,*direction,speed/.465,kind,seed,gain,*origin])
        (out/'barrage_schedule.json').write_text(json.dumps({'shots':shots,'strikes':rig.events.strikes.tolist()},separators=(',',':')),encoding='utf-8')
    print('POSE_READY',action,len(raw),(out/(action+'.posebin')).stat().st_size,flush=True)

if __name__=='__main__':main()
