## 两张既有原画的遮挡感知过渡。躯干双 UV 合成，刚性手臂与脸独立逆变换，不生成图集。
extends Node2D

const Data := preload("res://scripts/character/zombie_boss/john/transition_data.gd")
const SHADER := preload("res://shaders/character/john/transition.gdshader")
const ROOT := "res://assets/adventure/zombies/john/"
const REF := Vector2(600.,550.) # 既有对应点的坐标系。
const ORIGIN := Vector2(300.,550.) # 底部锚点。
const STAND_RATIO := 1218.0 / 1292.0 * 550.0 / 600.0
const STAND_BOUNDS := [Rect2(0,178,153,205),Rect2(388,177,208,252),Rect2(191,105,85,77)]
const CHARGE_BOUNDS := [Rect2(0,158,195,132),Rect2(85,157,316,144),Rect2(202,141,84,77)]
## 当前恒星动作的已准备原图组；起手与收势共用，动作结束由表现控制器归还。
var bank: RefCounted
var layers: Array[Polygon2D] = [] # 躯干、远臂、近臂、脸，按实际遮挡顺序。
var materials: Array[ShaderMaterial] = [] # 仅过渡期间存在。
var feet := PackedVector2Array() # 供熔炉接触光与脚底阴影使用。
var _captured := PackedVector2Array() # 接管瞬间的实际形变对应点。
var _rigid_capture: Dictionary = {} # 肩轴、手腕、眼睛在交接瞬间的固定坐标。
var _disk: Texture2D # 复用场景现有盘面，不持有额外视口。
## 仅弱绑定当前场景，四层材质仍归原过渡节点所有。
var _receiver_director: WeakRef
## John表现根的来源身份，避免原自光与共享外光重复。
var _source_owner_id: int = 0

## [param director]为原熔炉导演；[param source_owner_id]是本John原光源拥有者。
func bind_skill_receiver(director: Node, source_owner_id: int) -> void:
	_receiver_director = weakref(director); _source_owner_id = source_owner_id
	_register_skill_receiver()

## 原四层资源准备完成后只登记已有材质，不改变采样或过渡公式。
func _register_skill_receiver() -> void:
	var director: Node = _receiver_director.get_ref() as Node if _receiver_director != null else null # 场景可先退出。
	if is_instance_valid(director) and not materials.is_empty(): director.call("register_skill_light_receiver", self, materials, _source_owner_id)

## [param disk] 已有熔炉盘面；其它展示环境传 null。
func set_furnace_disk(disk: Texture2D) -> void:
	_disk=disk
	for mat in materials:
		mat.set_shader_parameter("furnace_enabled",disk!=null)
		mat.set_shader_parameter("furnace_disk",disk)

## 从当前真实网格采样起点，而非强制跳回标准站姿。
func begin(mesh_pose: Node2D, entry: bool) -> void:
	prepare()
	_captured.clear();_rigid_capture.clear()
	var source: Array=Data.STAND if entry else Data.CHARGE
	for p:Vector2 in source:
		_captured.append(mesh_pose.anchor(p/REF)+ORIGIN)
	for arm in Data.ARMS:
		for i in ([2,3] if entry else [0,1]):
			var p:Vector2=arm[i]
			_rigid_capture[p]=mesh_pose.anchor(p/REF)+ORIGIN
	var eye:=Vector2(233,142) if entry else Vector2(244,179)
	_rigid_capture[eye]=mesh_pose.anchor(eye/REF)+ORIGIN

## 初始化固定四层，四张原图与遮罩只读[member bank]，不读取文件或烘焙新图片。
func prepare() -> void:
	if not layers.is_empty():return
	assert(bank != null)
	var stand: Texture2D = bank.resource(ROOT+"stand.webp") as Texture2D # 原站姿，允许借本Boss待机组。
	var charge: Texture2D = bank.resource(ROOT+"charge.webp") as Texture2D # 原前推姿态。
	var sm: Texture2D = bank.resource(ROOT+"stand_mask.webp") as Texture2D # 原站姿分件遮罩。
	var cm: Texture2D = bank.resource(ROOT+"charge_mask.webp") as Texture2D # 原前推分件遮罩。
	assert(stand != null and charge != null and sm != null and cm != null)
	for part in range(4):
		var layer:=Polygon2D.new()
		var mat:=ShaderMaterial.new()
		mat.shader=SHADER
		mat.set_shader_parameter("stand_tex",stand)
		mat.set_shader_parameter("charge_tex",charge)
		mat.set_shader_parameter("stand_mask",sm)
		mat.set_shader_parameter("charge_mask",cm)
		mat.set_shader_parameter("part",part)
		mat.set_shader_parameter("furnace_enabled",_disk!=null)
		mat.set_shader_parameter("furnace_disk",_disk)
		layer.texture=stand
		layer.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		layer.material=mat
		add_child(layer)
		layers.append(layer);materials.append(mat)
	var uv:=PackedVector2Array()
	var colors:=PackedColorArray()
	for i in range(Data.STAND.size()):
		uv.append(Data.STAND[i]/REF*stand.get_size())
		var v:Vector2=Data.CHARGE[i]/REF*255.
		var hi:=v.floor()
		colors.append(Color(hi.x/255.,hi.y/255.,v.x-hi.x,v.y-hi.y))
	layers[0].polygon=PackedVector2Array(Data.STAND)
	layers[0].uv=uv
	layers[0].vertex_colors=colors
	_register_skill_receiver()

## 标准站姿保持原始宽高比，不能拉成前推素材的比例。
func _stand(p:Vector2)->Vector2:
	return Vector2(300.+(p.x-300.)*STAND_RATIO,p.y)

## [param pose] 0 站姿、1 前推；[param capture] 是否从实际交接帧采样。
func _endpoint(p:Vector2,pose:int,capture:bool)->Vector2:
	if capture and _rigid_capture.has(p):
		return _rigid_capture[p]
	return _stand(p) if pose==0 else p

## [param xf] 从原画参考坐标到目标局部坐标的刚性变换。
func _bounds(rect:Rect2,xf:Transform2D)->Rect2:
	var result:=Rect2(xf*rect.position,Vector2.ZERO)
	for p:Vector2 in [rect.end,Vector2(rect.end.x,rect.position.y),Vector2(rect.position.x,rect.end.y)]:
		result=result.expand(xf*p)
	return result

## 刚性裁片只提交实际包围盒。两个逆映射在同一片元内完成正确混合。
func _rigid(k:int,s:Transform2D,c:Transform2D,mix_value:float)->void:
	var box:=_bounds(STAND_BOUNDS[k-1],s).merge(_bounds(CHARGE_BOUNDS[k-1],c)).grow(3.)
	layers[k].polygon=PackedVector2Array([box.position,Vector2(box.end.x,box.position.y),box.end,Vector2(box.position.x,box.end.y)])
	var mat:=materials[k]
	var si:=s.affine_inverse()
	var ci:=c.affine_inverse()
	mat.set_shader_parameter("stand_x",si.x);mat.set_shader_parameter("stand_y",si.y);mat.set_shader_parameter("stand_o",si.origin)
	mat.set_shader_parameter("charge_x",ci.x);mat.set_shader_parameter("charge_y",ci.y);mat.set_shader_parameter("charge_o",ci.origin)
	mat.set_shader_parameter("pose_mix",mix_value)

## [param t] 起手秒数或归一化收势进度；[param opacity] 只用于精确端点交接。
func sample(t:float,entry:bool,blackout:float=0.,opacity:float=1.)->void:
	prepare()
	var b:=smoothstep(.12,1.40,t) if entry else 1.-t
	var front:=smoothstep(.15,.58,t) if entry else b
	var rear:=smoothstep(.54,1.02,t) if entry else b
	var fa:=smoothstep(.40,1.24,t) if entry else 1.-pow(t,.8)
	var na:=smoothstep(.52,1.46,t) if entry else fa
	var sink:=11.*exp(-pow((t-.52)/.32,2))+7.*exp(-pow((t-1.01)/.19,2)) if entry else 0.
	var mix_value:=smoothstep(.84,1.10,t) if entry else 1.-smoothstep(.47,.59,t)
	var dst:=PackedVector2Array()
	for i in range(Data.STAND.size()):
		var sp:Vector2=_captured[i] if entry and _captured.size()==Data.STAND.size() else _stand(Data.STAND[i])
		var cp:Vector2=_captured[i] if not entry and _captured.size()==Data.STAND.size() else Data.CHARGE[i]
		var f:=b
		var lift:=0.
		if entry and i>=31 and i<=36:
			f=front if i>=33 else .6*front+.4*b
			lift=sin(PI*front)*24.*(1. if i>=34 else .38)
		elif entry and i>=37 and i<=41:
			f=rear if i>=39 else .6*rear+.4*b
			lift=sin(PI*rear)*19.*(1. if i>=39 else .38)
		var p:=sp.lerp(cp,f)
		if i>=10 and (i<31 or i==51):p.y+=sink
		p.y-=lift
		dst.append(p-ORIGIN)
	# 对目标姿势重新三角化，避免静态拓扑在大幅转身时翻面和空洞。
	var triangles:=Geometry2D.triangulate_delaunay(dst)
	var polygons:Array[PackedInt32Array]=[]
	for i in range(0,triangles.size(),3):
		polygons.append(PackedInt32Array([triangles[i],triangles[i+1],triangles[i+2]]))
	layers[0].polygon=dst;layers[0].polygons=polygons
	materials[0].set_shader_parameter("pose_mix",mix_value)
	feet=PackedVector2Array([(dst[35]+dst[36])*.5,(dst[40]+dst[41])*.5])
	for arm in range(2):
		var p:=fa if arm==0 else na
		var cs:Vector2=Data.ARMS[arm][0];var cw:Vector2=Data.ARMS[arm][1]
		var ss:Vector2=Data.ARMS[arm][2];var sw:Vector2=Data.ARMS[arm][3]
		var a:=_endpoint(ss,0,entry);var aw:=_endpoint(sw,0,entry)
		var z:=_endpoint(cs,1,not entry);var zw:=_endpoint(cw,1,not entry)
		var av:=aw-a;var zv:=zw-z
		var angle:=av.angle()+wrapf(zv.angle()-av.angle(),-PI,PI)*p
		var length:=lerpf(av.length(),zv.length(),p)
		var pivot:=a.lerp(z,b)+Vector2(0,sink)-ORIGIN
		var sv:=_stand(sw)-_stand(ss);var cv:=cw-cs
		var st:=_arm_map(ss,sv,angle,length,pivot,STAND_RATIO)
		var ct:=_arm_map(cs,cv,angle,length,pivot,1.)
		var weight:=smoothstep(.36,.65,p) if arm==0 else smoothstep(.44,.74,p)
		_rigid(arm+1,st,ct,weight)
	# 两眼及下颌整体平移，不参与非刚性三角形。
	var es:=Vector2(233,142);var ec:=Vector2(244,179)
	var eye:=_endpoint(es,0,entry).lerp(_endpoint(ec,1,not entry),b)+Vector2(0,sink)-ORIGIN
	var sx:=Vector2(STAND_RATIO,0);var sy:=Vector2.DOWN
	_rigid(3,Transform2D(sx,sy,eye-sx*es.x-sy*es.y),Transform2D(Vector2.RIGHT,Vector2.DOWN,eye-ec),smoothstep(.40,.60,mix_value))
	for mat in materials:
		mat.set_shader_parameter("blackout",blackout)
		mat.set_shader_parameter("energy",.15*(1.-blackout))
		mat.set_shader_parameter("layer_opacity",opacity)

## 肩轴、前臂方向与长度，变换整个原始机械裁片。
func _arm_map(src:Vector2,v:Vector2,angle:float,length:float,pivot:Vector2,ratio:float)->Transform2D:
	var turn:=angle-v.angle()
	var k:=length/maxf(v.length(),.001)
	var x:=Vector2(ratio,0).rotated(turn)*k
	var y:=Vector2.DOWN.rotated(turn)*k
	return Transform2D(x,y,pivot-x*src.x-y*src.y)

## 过渡完毕后清掉原图和材质引用。
func release()->void:
	var director: Node = _receiver_director.get_ref() as Node if _receiver_director != null else null # 释放前撤回这一组weak材质。
	if is_instance_valid(director): director.call("unregister_skill_light_receiver", get_instance_id())
	for layer in layers:
		layer.hide()
		layer.queue_free()
	layers.clear();materials.clear();_captured.clear();_rigid_capture.clear();feet.clear()

