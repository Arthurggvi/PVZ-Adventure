## 乔的原画分关节播放器。只有当前动作原画驻留；刚性肢段不拉伸，脚点始终为节点原点。
extends Node2D

## 角色专属目录，只在实际实例化乔时加载。
const ROOT:="res://assets/adventure/zombies/joe/"
const IDLE_ART:=preload(ROOT+"idle.png")
## 连续动作与承重曲线，不包含任何颜色帧。
const Motion:=preload("res://scripts/character/zombie_boss/joe/joe_motion.gd")
## 父体形变和原画配准着色器。
const BODY:=preload("res://shaders/character/joe/body.gdshader")
## 各个刚性机械臂段共用一份受光材质。
const LIMB:=preload("res://shaders/character/joe/limb.gdshader")
## 真实关节后方的程序化能量体，单批几何不占纹理显存。
const Aura:=preload("res://scripts/character/zombie_boss/joe/joe_energy_aura.gd")
## 固定鞋底的缓存柔边阴影，不随身体发力漂浮。
const SurfaceShadow:=preload("res://scripts/character/zombie_boss/joe/joe_surface_shadow.gd")
## 原画中的统一脚底锚点，单位为400×600计算坐标。
const FEET:=Vector2(205.,592.)
## 实际可见身高，保持与约翰同一世界尺度。
var body_height:=290.0
## 由当前身体姿态变换产生的世界锚点。
var anchors:Dictionary={}
## 本次动作的能量与压力结果，由外部环境和特效共用。
var state:Dictionary={}
## 当前父体原画和机械层定义。
var _metadata:Dictionary={}
## 始终保留的原始待机图，动作结束后立即复位到此图。
var _idle:Texture2D
## 父体的唯一绘制矩形，不创建视口。
var _parent:ColorRect
## 父体和机械层的独立材质实例。
var _body:ShaderMaterial
## 所有机械臂共用的材质实例。
var _limb:ShaderMaterial
## 当前动作的固定节点池，每臂上臂与前臂各一个旋转节点。
var _arms:Dictionary={}
## 当前动作原画组；空字符串表示不驻留动作资源。
var _art:=""
## 当前外部动作名。
var action:StringName=&"idle"
## 角色当前真实动画时钟，保留呼吸连续性。
var _clock:=0.
## 固定的全身供能节点，与本体同步创建和释放。
var _aura:Aura

## 创建四个固定臂段节点与父体绘制节点；仅加载待机图和少量元数据。
func _ready()->void:
	scale=Vector2.ONE*body_height/580.
	_metadata=JSON.parse_string(FileAccess.get_file_as_string(ROOT+"art.json")) as Dictionary
	_idle=IDLE_ART
	_body=ShaderMaterial.new();_body.shader=BODY
	_limb=ShaderMaterial.new();_limb.shader=LIMB
	add_child(SurfaceShadow.new())
	_aura=Aura.new();add_child(_aura)
	for side:String in ["left","right"]: # 两条手臂的固定节点池。
		var upper:=Node2D.new() # 肩关节旋转节点。
		var fore:=Node2D.new() # 机械肘相对旋转节点。
		add_child(upper);upper.add_child(fore)
		var us:=Sprite2D.new() # 上臂原画裁片。
		var fs:=Sprite2D.new() # 前臂与整掌保持同一刚体。
		us.centered=false;fs.centered=false;us.material=_limb;fs.material=_limb
		us.scale=Vector2.ONE/1.6;fs.scale=Vector2.ONE/1.6
		upper.add_child(us);fore.add_child(fs)
		_arms[side]={"upper":upper,"fore":fore,"us":us,"fs":fs,"shoulder":Vector2.ZERO,"elbow":Vector2.ZERO}
	_parent=ColorRect.new();_parent.position=-FEET;_parent.size=Vector2(400,600)
	_parent.z_index=1;_parent.mouse_filter=Control.MOUSE_FILTER_IGNORE;_parent.material=_body;add_child(_parent)
	_body.set_shader_parameter("idle_art",_idle);_body.set_shader_parameter("active_art",_idle)
	select(&"idle");sample(0.,0.)

## 返回 [param request] 的精确原画依赖，由工程现有资源批次后台准备，不在选招时同步读取。
func resource_paths(request:StringName)->PackedStringArray:
	var wanted:String="command" if request==&"summon" else ("" if request==&"idle" else "open") # 唯一当前姿态组。
	var paths:=PackedStringArray() # 不包含常驻待机原图。
	if wanted.is_empty():return paths
	for suffix:String in ["_parent.png","_flow.png","_distance.png"]:paths.append(ROOT+wanted+suffix) # 父体和配准数据。
	for side:String in _arms: # 元数据只列实际存在的机械臂。
		for limb:String in ["upper","fore"]: # 每臂固定两个刚性裁片。
			var key:String=wanted+"_"+side+"_"+limb # 当前原画部件键。
			if _metadata.parts.has(key):paths.append(ROOT+String(_metadata.parts[key].file))
	return paths

## [param prepared] 只接已完成的资源；验证后一次绑定，绝不隐式回退同步load。
func select(request:StringName,prepared:Dictionary={})->bool:
	var wanted:String="command" if request==&"summon" else ("" if request==&"idle" else "open") # 当前原画组。
	if wanted==_art:action=request;return true
	for path:String in resource_paths(request): # 先验证所有依赖，失败不会破坏现有身体。
		if not prepared.get(path) is Texture2D:return false
	action=request
	_art=wanted
	for side:String in _arms: # 先解除上一动作裁片引用。
		var record:Dictionary=_arms[side] # 当前骨段池记录。
		record.us.texture=null;record.fs.texture=null;record.upper.hide()
	if wanted.is_empty():
		_body.set_shader_parameter("active_art",_idle)
		_body.set_shader_parameter("flow_map",null);_body.set_shader_parameter("distances",null)
		return true
	_body.set_shader_parameter("active_art",prepared[ROOT+wanted+"_parent.png"])
	_body.set_shader_parameter("flow_map",prepared[ROOT+wanted+"_flow.png"])
	_body.set_shader_parameter("distances",prepared[ROOT+wanted+"_distance.png"])
	for side:String in _arms: # 每种姿态只使用实际存在的原画臂段。
		var key:String=wanted+"_"+side # 元数据中的部件前缀。
		if not _metadata.parts.has(key+"_upper"):continue
		var record:Dictionary=_arms[side] # 当前肩肘与原画节点。
		var upper:Dictionary=_metadata.parts[key+"_upper"] # 上臂原画区域。
		var fore:Dictionary=_metadata.parts[key+"_fore"] # 前臂原画区域。
		record.shoulder=Vector2(upper.pivot[0],upper.pivot[1]);record.elbow=Vector2(fore.pivot[0],fore.pivot[1])
		record.fore.position=record.elbow-record.shoulder
		record.us.texture=prepared[ROOT+String(upper.file)];record.fs.texture=prepared[ROOT+String(fore.file)]
		record.us.position=Vector2(upper.origin[0],upper.origin[1])-record.shoulder
		record.fs.position=Vector2(fore.origin[0],fore.origin[1])-record.elbow
		record.upper.show()
	return true

## [param point]为原画坐标，[param lean]、[param sink]与父体shader共用，返回承重后的局部坐标。
func _bend(point:Vector2,lean:float,sink:float)->Vector2:
	var weight:float=1.-smoothstep(265.,550.,point.y) # 固定鞋底的连续蒙皮权重。
	return point-FEET+Vector2(lean*(580.-point.y)*weight,sink*weight)

## [param t]是动作秒数，[param continuous_clock]是连续呼吸时钟；锚点和画面使用同一关节变换。
func sample(t:float,continuous_clock:float)->void:
	apply_pose(Motion.pose(action,t),continuous_clock)

## 死亡交接也复用原生关节、原画配准与世界锚点求解。
func apply_pose(pose:Dictionary,continuous_clock:float)->void:
	_clock=continuous_clock;state=pose
	_body.set_shader_parameter("pose_mix",state.mix);_body.set_shader_parameter("lean",state.lean)
	_body.set_shader_parameter("sink",state.sink);_body.set_shader_parameter("cloth",state.cloth)
	for mat:ShaderMaterial in [_body,_limb]: # 身体所有裁片同拍发光。
		mat.set_shader_parameter("clock",_clock);mat.set_shader_parameter("energy",state.energy);mat.set_shader_parameter("strain",state.strain)
		mat.set_shader_parameter("body_feet",global_position);mat.set_shader_parameter("body_world_height",global_transform.y.length()*580.)
	for side:String in _arms: # 保持每个机械段的长度，只改变两个合法关节角。
		var record:Dictionary=_arms[side] # 同一侧上臂与前臂记录。
		record.upper.position=_bend(record.shoulder,float(state.lean),float(state.sink))
		record.upper.rotation=deg_to_rad(float(state[side]))+float(state.lean)*.4
		record.fore.rotation=deg_to_rad(float(state.le if side=="left" else state.re))
		record.upper.visible=not _art.is_empty() and record.us.texture!=null and float(state.mix)>.01
	var left:Dictionary=_arms.left # 远侧实际指尖。
	var right:Dictionary=_arms.right # 近侧实际指尖，原图指向不镜像。
	anchors.chest=to_global(_bend(Vector2(143,181),float(state.lean),float(state.sink)))
	anchors.head=to_global(_bend(Vector2(172,47),float(state.lean),float(state.sink)))
	anchors.left_hand=left.fore.to_global(Vector2(22,154)-left.elbow)
	anchors.right_hand=right.fore.to_global((Vector2(382,65) if _art=="command" else Vector2(352,112))-right.elbow)
	for side:String in _arms: # 全身光焰读取真正肩肘，避免贴图与特效脱节。
		anchors[side+"_shoulder"]=_arms[side].upper.global_position
		anchors[side+"_elbow"]=_arms[side].fore.global_position
		anchors[side+"_active"]=_arms[side].us.texture!=null # 指向原画未展开的远臂不产生悬空光焰。
	anchors.feet=global_position
	if _art.is_empty():anchors.left_hand=to_global(Vector2(-105,-305));anchors.right_hand=to_global(Vector2(48,-325))
	_aura.sample(anchors,state,_clock,body_height,action!=&"idle")
	queue_redraw()

## [param sources]最多四个世界坐标光源，[param disk]借用既有熔炉光场，不复制纹理。
func set_lighting(sources:Array[Vector4],disk:Texture2D=null)->void:
	var filled:Array[Vector4]=sources.slice(0,4) # 保持shader固定容量。
	var count:int=filled.size() # 有效光源个数。
	while filled.size()<4:filled.append(Vector4.ZERO)
	for mat:ShaderMaterial in [_body,_limb]: # 两份材质共享同一外部光场。
		mat.set_shader_parameter("light_count",count);mat.set_shader_parameter("light_sources",filled)
		mat.set_shader_parameter("furnace_disk",disk);mat.set_shader_parameter("has_furnace",disk!=null)

## 返回已有身体/机械臂材质供场景登记互照，不复制任何材质或纹理。
func lighting_materials()->Array[ShaderMaterial]:
	return [_body,_limb]

## 原画袖根的遮缝内衬，随同一肩轴承重；地面阴影由独立缓存节点绘制。
func _draw()->void:
	if _art!="command" or float(state.get("mix",0.))<.03:return
	var root:Dictionary=_arms.right # 袖根位于固定肩章后面，随上臂承重而不是留下透明楔缝。
	var centre:Vector2=root.upper.position # 同一实际肩轴，不另设身体附着点。
	var turn:float=root.upper.rotation # 上臂方向和关节连接面共用旋转。
	var cuff:=PackedVector2Array([centre+Vector2(-12,-12),centre+Vector2(14,-14),centre+Vector2(22,7).rotated(turn),centre+Vector2(-5,21).rotated(turn)]) # 被肩章和原画袖筒遮挡的内衬面。
	draw_colored_polygon(cuff,Color(.155,.115,.19,clampf(float(state.mix)*2.,0.,1.)))

## 节点退出时清空动作和光场引用，原生场景树回收固定节点。
func _exit_tree()->void:
	if _body!=null:_body.set_shader_parameter("furnace_disk",null)
	if _limb!=null:_limb.set_shader_parameter("furnace_disk",null)
	_idle=null;_metadata.clear();anchors.clear()
