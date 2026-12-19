"""只生成刚性腿/靴渲染分区副本：远离腿骨的衣料归3，踝圈以下归14/15；源数据只读。"""
from pathlib import Path
from collections import deque
import argparse, hashlib, json
import numpy as np
from PIL import Image, ImageDraw

def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()

def distance_squared(x,y,start,end):
    start=np.asarray(start,float);delta=np.asarray(end,float)-start
    fraction=np.clip(((x-start[0])*delta[0]+(y-start[1])*delta[1])/max(float(delta@delta),1e-12),0.,1.)
    return (x-start[0]-fraction*delta[0])**2+(y-start[1]-fraction*delta[1])**2

def connected_boot(mask,points):
    """仅保护原踝阈值以下、连到真实鞋锚点的组件，避免抬尖鞋后跟被距离近似误切。"""
    keep=np.zeros(mask.shape,bool);height,width=mask.shape;queue=deque()
    for point in points:
        x,y=np.rint(point).astype(int)
        for yy in range(max(0,y-2),min(height,y+3)):
            for xx in range(max(0,x-2),min(width,x+3)):
                if mask[yy,xx] and not keep[yy,xx]:keep[yy,xx]=True;queue.append((yy,xx))
    while queue:
        y,x=queue.popleft()
        for dy,dx in [(-1,-1),(-1,0),(-1,1),(0,-1),(0,1),(1,-1),(1,0),(1,1)]:
            yy,xx=y+dy,x+dx
            if 0<=yy<height and 0<=xx<width and mask[yy,xx] and not keep[yy,xx]:
                keep[yy,xx]=True;queue.append((yy,xx))
    return keep

def cleanup_leg_cloth(ids,visible,pose,margin):
    """沿用主皮肤旧距离规则，有限骨段之外的下摆不可由刚性大/小腿牵走。"""
    result=ids.copy();scale=float(pose['image_to_local']['scale']);offset=pose['image_to_local']['offset']
    x,y=np.meshgrid(np.arange(ids.shape[1])*scale+offset[0],np.arange(ids.shape[0])*scale+offset[1])
    anchors=pose['anchors'];counts={}
    for side,upper_id,lower_id in [('near',10,11),('far',12,13)]:
        thigh=distance_squared(x,y,anchors[side+'_hip'],anchors[side+'_knee'])
        calf=distance_squared(x,y,anchors[side+'_knee'],anchors[side+'_ankle'])
        shoe=distance_squared(x,y,anchors[side+'_heel'],anchors[side+'_forefoot'])
        upper=(ids==upper_id)&visible&(thigh>20.**2)
        trim_saved=int(upper.sum()) if int(pose['id'])==4 and side=='far' else 0
        if trim_saved:upper[:]=False  # 原04这137点全为远侧大腿外缘金属条，非衣摆；放大实审保留。
        raw_lower=(ids==lower_id)&visible&(calf>14.**2)&(shoe>12.**2)
        boot_candidate=(ids==lower_id)&visible&(y>=float(anchors[side+'_ankle'][1])-margin)
        boot_points=[(np.asarray(anchors[side+key],float)-offset)/scale for key in ('_ankle','_heel','_forefoot','_toe') if side+key in anchors]
        guard=connected_boot(boot_candidate,boot_points)
        edge_guard=np.zeros(ids.shape,bool)
        if int(pose['id'])==4 and side=='far':
            # 放大原图实审：这14点是完整护胫金属外缘，距离阈值误判，原像素保留。
            edge_points=[(142,259),(142,260),(142,261),(170,303),(170,304),(169,305),(169,306),(168,307),(168,308),(167,309),(166,311),(165,313),(164,315),(163,317)]
            for px,py in edge_points:edge_guard[py,px]=True
        lower=raw_lower&~guard&~edge_guard
        result[upper|lower]=3
        counts[side]={'thigh_to_pelvis':int(upper.sum()),'calf_to_pelvis':int(lower.sum()),'genuine_boot_pixels_saved':int((raw_lower&guard).sum()),'observed_calf_edge_pixels_saved':int((raw_lower&edge_guard).sum()),'observed_thigh_trim_pixels_saved':trim_saved}
    return result,counts

def component_sizes(mask):
    """仅用标准库检查八邻域连通性，忽略不超过15像素的抗锯齿孤点。"""
    visited=np.zeros(mask.shape,bool);sizes=[];height,width=mask.shape
    for y,x in zip(*np.nonzero(mask)):
        if visited[y,x]:continue
        queue=deque([(int(y),int(x))]);visited[y,x]=True;size=0
        while queue:
            yy,xx=queue.popleft();size+=1
            for dy,dx in [(-1,-1),(-1,0),(-1,1),(0,-1),(0,1),(1,-1),(1,0),(1,1)]:
                ny,nx=yy+dy,xx+dx
                if 0<=ny<height and 0<=nx<width and mask[ny,nx] and not visited[ny,nx]:
                    visited[ny,nx]=True;queue.append((ny,nx))
        if size>=16:sizes.append(size)
    return sorted(sizes,reverse=True)

def bake(assets, margin=12.0):
    bank=json.loads((assets/'pose_meshes.json').read_text())
    protected=[assets/'pose_meshes.json']
    # 权重packs由另一任务并行重烘焙，本脚本既不读取也不写入它们。
    for pattern in ('rig_regions_*.png',):
        protected.extend(sorted(assets.glob(pattern)))
    before={str(path):digest(path) for path in protected}
    review=Image.new('RGB',(len(bank['poses'])*220,500),(32,35,42))
    draw=ImageDraw.Draw(review);rows=[];out=assets.parent/'assets_work';out.mkdir(exist_ok=True)
    for column,pose in enumerate(bank['poses']):
        index=int(pose['id']);source=assets/f'rig_regions_{index:02d}.png'
        ids=np.array(Image.open(source).convert('L'));result=ids.copy()
        image=Image.open(assets/pose['file']).convert('RGBA');rgba=np.array(image)
        width,height=image.size
        if ids.shape!=(height,width):raise ValueError(f'pose {index}: 尺寸不一致')
        transform=pose['image_to_local'];scale=float(transform['scale']);offset=np.asarray(transform['offset'],float)
        if scale<=0 or not np.isfinite(scale) or offset.shape!=(2,):raise ValueError('无效image_to_local')
        repaired=ids.copy();ankle_patch=np.zeros(ids.shape,bool)
        if index==4:
            # 只修近踝：原8误吞了金属踝圈右半边，不改变原分区或其他腿部。
            poly=[(315,345),(346,345),(351,355),(357,370),(368,382),(376,393),(356,401),(340,384),(325,369)]
            cover=Image.new('L',(width,height));ImageDraw.Draw(cover).polygon(poly,fill=255)
            ankle_patch=(ids==8)&(rgba[:,:,3]>0)&(np.array(cover)>0);repaired[ankle_patch]=11
            socket=np.array([341.,365.5]);local=socket*scale+offset # 实审完整圈中心；只报告，不改root负责的hinges文件。
            socket_info={'source':socket.tolist(),'local':local.tolist(),'patch_source_polygon':poly}
        result,cleanup=cleanup_leg_cloth(repaired,(rgba[:,:,3]>0)&~ankle_patch,pose,margin)
        cleaned=result.copy();moved=(result==3)&(ids!=3)
        yy=np.arange(height)[:,None];record={'pose':index,'source':source.name,'output':f'render_regions_{index:02d}.png','margin_world':margin,'sides':{}}
        record['cloth_cleanup']=cleanup
        for row,(side,old_id,new_id,tint) in enumerate([('near',11,14,(83,222,255)),('far',13,15,(255,214,94))]):
            ankle=np.asarray(pose['anchors'][side+'_ankle'],float)
            cutoff=(ankle[1]-margin-offset[1])/scale
            selection=(cleaned==old_id)&(yy>=cutoff)&(rgba[:,:,3]>0)
            result[selection]=new_id
            if not selection.any():raise ValueError(f'pose {index} {side}: 没有可见靴像素')
            ys,xs=np.nonzero(selection)
            checks={}
            for key in (side+'_toe',side+'_forefoot',side+'_heel',side+'_ankle'):
                if key not in pose['anchors']:continue
                source_point=(np.asarray(pose['anchors'][key],float)-offset)/scale
                px,py=np.rint(source_point).astype(int)
                patch=result[max(0,py-2):min(height,py+3),max(0,px-2):min(width,px+3)]
                checks[key]={'source_pixel':source_point.round(3).tolist(),'new_id_in_5px_neighborhood':bool((patch==new_id).any())}
            record['sides'][side]={'old_id':old_id,'new_id':new_id,'ankle_source_y':float((ankle[1]-offset[1])/scale),'cutoff_source_y':float(cutoff),'first_selected_row':int(ys.min()),'pixel_count':int(selection.sum()),'bounds':[int(xs.min()),int(ys.min()),int(xs.max()+1),int(ys.max()+1)],'anchor_checks':checks}
            # 只为审片生成着色副本，绝不回写原纹理或原ID图。
            overlay=rgba.copy();overlay[selection,:3]=np.rint(rgba[selection,:3]*.74+np.asarray(tint)*.26).astype('uint8')
            box=(max(0,int(xs.min())-9),max(0,int(ys.min())-18),min(width,int(xs.max())+10),min(height,int(ys.max())+9))
            crop=Image.fromarray(overlay,'RGBA').crop(box)
            canvas=Image.new('RGBA',crop.size,(53,56,63,255));canvas.alpha_composite(crop)
            line=ImageDraw.Draw(canvas);line_y=cutoff-box[1]
            line.line((0,line_y,crop.width,line_y),fill=tint,width=1)
            ratio=min(200/crop.width,208/crop.height);canvas=canvas.resize((round(crop.width*ratio),round(crop.height*ratio)),Image.Resampling.NEAREST)
            x=column*220+(220-canvas.width)//2;y=row*250+29
            review.paste(canvas,(x,y));draw.text((column*220+10,row*250+8),f'{index:02d} {side.upper()} -> ID {new_id}',fill=tint)
            draw.text((column*220+10,row*250+234),f'y >= {cutoff:.2f} / {margin:g} world px',fill='white')
        changed=result!=ids
        assert np.all(np.isin(ids[changed],[8,10,11,12,13]))
        assert np.all(np.isin(result[(ids==8)&changed],[11,14]))
        assert np.all(result[np.isin(ids,[10,12])&changed]==3)
        assert np.all(np.isin(result[(ids==11)&changed],[3,14])) and np.all(np.isin(result[(ids==13)&changed],[3,15]))
        assert np.array_equal(result[~changed],ids[~changed])
        if index==2:
            far=record['sides']['far'];toe=pose['anchors']['far_toe']
            toe_y=(float(toe[1])-offset[1])/scale
            assert toe_y>=far['cutoff_source_y']
            assert all(item['new_id_in_5px_neighborhood'] for item in far['anchor_checks'].values())
            assert not ((cleaned==13)&(yy>=far['cutoff_source_y'])&(rgba[:,:,3]>0)&(result!=15)).any()
            record['pose02_left_boot_complete_id15']=True
        if index==4:
            record['near_ankle_metal_repaired_from_8']=int(ankle_patch.sum())
            record['near_socket']=socket_info
            record['source04_components']={name:component_sizes(np.isin(result,values)) for name,values in {'near_thigh':[10],'near_calf_boot':[11,14],'far_thigh':[12],'far_calf_boot':[13,15]}.items()}
            panels=[]
            for kind in range(3):
                rgb=rgba.copy()
                if kind==1:rgb[moved,:3]=np.rint(rgba[moved,:3]*.25+np.array([255,70,45])*.75).astype('uint8')
                if kind==2:
                    rgb[:,:,:3]=(rgb[:,:,:3]*.45).astype('uint8')
                    for values,color in [([10,11,14],[65,191,255]),([12,13,15],[122,232,144])]:
                        keep=np.isin(result,values);rgb[keep,:3]=np.rint(rgba[keep,:3]*.45+np.array(color)*.55).astype('uint8')
                panel=Image.new('RGBA',(width,height),(43,46,53,255));panel.alpha_composite(Image.fromarray(rgb,'RGBA'));panels.append(panel)
            sheet=Image.new('RGB',(width*3,height+35),(28,31,37));sd=ImageDraw.Draw(sheet)
            for k,panel in enumerate(panels):sheet.paste(panel,(k*width,35))
            for k,label in enumerate(['SOURCE POSE 04','RED: CLOTH RETURNED TO PELVIS 3','BLUE/GREEN: RETAINED RIGID LEGS']):sd.text((k*width+10,10),label,fill='white')
            sheet.save(out/'rigid_leg_cleanup_pose04.png')
        Image.fromarray(result,'L').save(assets/record['output'],optimize=True)
        rows.append(record)
    unchanged=all(digest(Path(name))==value for name,value in before.items())
    assert unchanged,'受保护源文件在运行期间被更改'
    review.save(out/'rigid_boots_review.png')
    report={'margin_world':margin,'changes':'far-from-bone leg cloth ->3 first; protect existing boot components attached to shoe anchors; then 11->14,13->15','cleanup_world_thresholds':{'thigh_distance':20.,'calf_distance':14.,'shoe_distance':12.},'weight_packs_accessed':False,'protected_files_unchanged':unchanged,'protected_file_count':len(before),'poses':rows}
    (out/'rigid_parts_report.json').write_text(json.dumps(report,ensure_ascii=False,indent=2))
    print(json.dumps({'outputs':[r['output'] for r in rows],'margin_world':margin,'protected_unchanged':unchanged,'pose02_left_boot_complete_id15':True,'source04':next(r for r in rows if r['pose']==4)},ensure_ascii=False))

if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--assets',type=Path,default=Path(__file__).resolve().parents[1]/'assets')
    parser.add_argument('--margin-world',type=float,choices=(8.0,12.0),default=12.0)
    args=parser.parse_args();bake(args.assets,args.margin_world)
