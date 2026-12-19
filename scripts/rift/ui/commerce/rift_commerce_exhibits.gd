## 管理固定图层上的实物、印版弱缓存及总览阴影片，不拥有任何交易逻辑。
extends RefCounted
class_name RiftCommerceExhibits

## 只比较投影实际依赖的姿态、承面和开度，固定货品在其它实物运动时不重复算影。
const CONTACT_POSE:=&"shop_contact_pose"
## 工坊软影的位置与高度签名，用来跳过未动的货格。
const FORGE_SHADOW_POSE:=&"forge_shadow_pose"
## 工坊软影所依赖的实物尺寸。
const FORGE_SHADOW_SCALE:=&"forge_shadow_scale"
## 按原房间实例键存放可选择物件。
var objects:Dictionary={}
## 相应实物的辅助阴影；商店近景仍复用固定陈列时的同一张半影。
var _patches:Dictionary={}
## 记录上次静态布局，避免打断动作或正在抓持的姿态。
var _layouts:Dictionary={}
## 本房存活印版的弱引用。
var _prints:Dictionary={}
## 房间舞台；RefCounted 不延长 Node 的树内寿命。
var stage:Control

## [param room] 只处理本房间世界中新挂入的网格，包括迟到的订单蜡印与增量换装件。
func attach(room:Control)->void:
	stage=room
	stage.get_tree().node_added.connect(_inherit_layer)
	stage.tree_exiting.connect(_unlink)

## 舞台退出时立即断开 SceneTree 的监听，避免持有已释放的房间。
func _unlink()->void:
	stage.get_tree().node_added.disconnect(_inherit_layer)

## [param node] 刚进入场景的几何节点。从最近的已分类部件继承，不覆盖独立活动工具。
func _inherit_layer(node:Node)->void:
	if not node is GeometryInstance3D or not stage.world.is_ancestor_of(node): return
	var owner_node:Node=node # 后加蜡印、相邻卡扣和增量细节都走同一层规则。
	while owner_node!=stage.world:
		if owner_node.has_meta("commerce_layer"):
			node.layers=int(owner_node.get_meta("commerce_layer"))
			return
		owner_node=owner_node.get_parent()

## [param key] 实例键，[param facts] 展示事实，[param center] 布局像素，[param height] 像素高，[param prepared] 已经完成的印面。
## [param sample] 固定货格的简化陈列模型；同一实例键始终保留原本的展示用途。返回可原位复用的实体。
func place(key:String,facts:Dictionary,center:Vector2,height:float,prepared:Texture2D=null,sample:bool=false)->RiftPhysicalObject:
	var obj:RiftPhysicalObject=objects.get(key) # 同一实例保留翻背与开合。
	var fresh:bool=obj==null # 首次载入时才登记工位与默认姿态。
	var layer:int=stage.WORK if key.ends_with("_main") else stage.SHELF # 由工序临时借用的材料回陈列时还原其层。
	if fresh:
		obj=RiftPhysicalObject.new()
		obj.sample_only=sample
		stage.world.add_child(obj)
		objects[key]=obj
		_patches[key]=RiftPhysicalLight.shadow(stage.world,stage.room_kind=="shop")
		obj.set_meta("commerce_layer",layer)
	var plate:Texture2D=prepared # 由后台准备的印版也登记到本房弱引用入口。
	if facts.get("kind")!="book":
		plate=_remember_print(RiftPhysicalInk.face_key(facts),plate) if plate else print_for(facts)
	obj.configure(facts,plate)
	if fresh or int(obj.get_meta("commerce_layer",layer))!=layer: stage.set_layer(obj,layer)
	if fresh:
		obj.rotation=Vector3(-.035,-.24 if obj.is_book else -.082,.015 if obj.is_book else -.016)
	var layout:=Vector3(center.x,center.y,height) # 同版重绘时工件不会跳回静态位置。
	if _layouts.get(key)!=layout:
		obj.position=stage.point(center)
		obj.scale=Vector3.ONE*maxf(.01,height/336.0)
		_layouts[key]=layout
	sync_shadow(key,obj)
	stage.request_layout_update()
	if stage.room_kind!="blacksmith" or layer==stage.WORK: stage.wake(.12)
	return obj

## [param facts] 实物印刷资料。调用方可先持有印版，将取图与实体装配分到不同帧。
func print_for(facts:Dictionary)->Texture2D:
	if facts.get("kind")=="book": return null
	var mark: String=RiftPhysicalInk.face_key(facts) # 反面与纸面印刷同档。
	var existing: Texture2D=_held_print(mark) # 同房间内尚持有的实物印面。
	if existing!=null: return existing
	return _remember_print(mark,RiftPhysicalInk.face(facts))

## [param facts] 当前可见的新纸卡，[param tree] 调用方所在树。命中在用印版直接返回，其余画窗用已有后台合成。
func prepare_print(facts: Dictionary,tree: SceneTree) -> Texture2D:
	if facts.get("kind")=="book": return null
	var mark: String=RiftPhysicalInk.face_key(facts) # 同种原画与工艺可共享版面。
	var existing: Texture2D=_held_print(mark) # 工作台或相邻货格已经持有的印版。
	if existing!=null: return existing
	return _remember_print(mark,await RiftPhysicalInk.prepare_face(facts,tree))

## [param mark] 一份印面键。只有在用纹理才值得复用。
func _held_print(mark: String) -> Texture2D:
	return _prints[mark].get_ref() if _prints.has(mark) else null

## [param mark] 同一工艺和原画，[param plate] 已生成或原版纹理。房间只保留弱引用。
func _remember_print(mark: String,plate: Texture2D) -> Texture2D:
	for old:String in _prints.keys(): # 清掉不再展示的弱键。
		if _prints[old].get_ref()==null: _prints.erase(old)
	var existing:Texture2D=_held_print(mark) # 并发准备结束后优先复用已经上桌的同版。
	if existing!=null: return existing
	if plate: _prints[mark]=weakref(plate)
	return plate

## [param key] 在近景独立运动的实体；空托或未检视时无需重算货架上的软影。
func sync_work_shadow(key:String)->void:
	var obj: RiftPhysicalObject=objects.get(key) # 正在交割或未安装时可能没有该实体。
	if obj!=null: sync_shadow(key,obj)

## [param key] 实体键，[param obj] 真正的实物。商店软影落在各自承面，铁匠近景用机台实体投影。
func sync_shadow(key:String,obj:RiftPhysicalObject)->void:
	var patch:MeshInstance3D=_patches[key] # 阴影在总览中与其本体共享可见层。
	var layer: int=int(obj.get_meta("commerce_layer",stage.WORK)) # 与所属实体的投影机位对应。
	if patch.layers!=layer: patch.layers=layer
	var near_work: bool=stage.director.is_close and layer==stage.WORK # 近景可用实际托面接住光影。
	var shop: bool=stage.room_kind=="shop" # 商店在两台相机继续沿用同一接触影。
	var handoff: bool=stage.room_kind=="blacksmith" and layer==stage.WORK # 工作件的两类阴影有一段重合。
	var strength: float=1.0-smoothstep(.02,.59,stage.closeup.amount) if handoff else 1.0 # 真实接触影长出后才收走软影。
	var shown: bool=obj.is_visible_in_tree() and (not near_work or shop or (handoff and strength>0.0)) # 近景完全展开后不再绘制旧影。
	if patch.visible!=shown: patch.visible=shown
	if not patch.visible:
		return
	if shop and obj.has_meta(RiftPhysicalLight.SHOP_SURFACE):
		var target: Transform3D=obj.get_meta(RiftPhysicalLight.SHOP_SURFACE) # 格内用已存的切线，靠近桌面时无需重复反投影。
		var body: Transform3D=obj.body.global_transform # 实际抓取和翻面后的主体变换。
		var opening: float=obj.opening # 书页独立于主体旋转，改变时也要更新。
		var previous: Variant=patch.get_meta(CONTACT_POSE,false) # 随实物和同一份影子一同移交或销毁。
		if previous is Array and previous[0]==body and previous[1]==target and previous[2]==opening:
			return
		var received: Transform3D=target if obj.global_position.distance_squared_to(target.origin)<3.10*obj.scale.y*obj.scale.y else stage.shop_table.shadow_plane(obj.global_position) # 搬运与抬起时保持影子沿桌走。
		RiftPhysicalLight.shade_at_foot(patch,target,received,body,opening)
		patch.set_meta(CONTACT_POSE,[body,target,opening])
		return
	if patch.has_meta(CONTACT_POSE): patch.remove_meta(CONTACT_POSE)
	if handoff:
		var shade: StandardMaterial3D=patch.material_override # 只有主工件的半影需要独立不透明度。
		if shade==null and strength<1.0:
			shade=patch.mesh.surface_get_material(0).duplicate() as StandardMaterial3D
			patch.material_override=shade
		if shade!=null and not is_equal_approx(shade.albedo_color.a,strength):
			shade.albedo_color=Color(1.0,1.0,1.0,strength)
	var position_at: Vector3=obj.global_position # 总览软影只读取实物中心、比例和离台高度。
	var span: float=obj.global_basis.get_scale().x # 同一块受影纹理在原位复用。
	var lift: float=obj.body.position.length() # 无论正面或背面，离托程度由实际移量决定。
	var pose := Vector4(position_at.x,position_at.y,position_at.z,lift) # 不受单纯的印面和按钮更新影响。
	if patch.has_meta(FORGE_SHADOW_POSE) and patch.get_meta(FORGE_SHADOW_POSE)==pose and patch.get_meta(FORGE_SHADOW_SCALE)==span:
		return
	RiftPhysicalLight.shade(patch,position_at,span,lift)
	patch.set_meta(FORGE_SHADOW_POSE,pose)
	patch.set_meta(FORGE_SHADOW_SCALE,span)

## [param key] 实例键。从清单移除后尾声独占原物与阴影，返回交接用的阴影节点。
func detach(key:String)->MeshInstance3D:
	var patch:MeshInstance3D=_patches[key] # 实物由调用者保存，不在此函数释放。
	objects.erase(key)
	_patches.erase(key)
	_layouts.erase(key)
	stage.request_layout_update()
	return patch

## [param old_key] 离开的工位，[param new_key] 未占用的新工位。实物、印版和投影原件一起移交。
func transfer(old_key: String,new_key: String) -> RiftPhysicalObject:
	var obj: RiftPhysicalObject = objects.get(old_key) # 付款尾声已摘除的实物不参与换位。
	if obj==null or objects.has(new_key):
		return null
	stage.release_key(old_key)
	var patch: MeshInstance3D = detach(old_key) # 同一软影随同实物交换工位。
	objects[new_key] = obj
	_patches[new_key] = patch
	stage.set_layer(obj,stage.WORK if new_key.ends_with("_main") else stage.SHELF)
	sync_shadow(new_key,obj)
	return obj

## [param key] 确认取走的实物，[param done] 飞行完成回调，[param cue] 离手拟音。
## 匹配退镜途中保留实际抓取的朝向及开度。
func toss(key:String,done:Callable,cue:String)->void:
	var obj:RiftPhysicalObject=objects.get(key) # 权威成功后才调用本入口。
	if obj==null:
		if done.is_valid(): done.call()
		return
	var spin:Vector2=obj.angle_velocity # 局部抬手复位后仍将真实旋转速度交给飞行。
	stage.release_key(key)
	obj.angle_velocity=spin
	var patch:=detach(key) # 松开捕获后摘除键，后续选择不会重用正在成交的物体。
	var near:bool=stage.director.is_close # 准备动作与退镜重叠，不增加空等时间。
	if near:
		var prep:=obj.create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT) # 从既有姿态向柜面轻压。
		prep.tween_property(obj,"position",obj.position+Vector3(0,-.07,-.026),.18)
		stage.director.exit(_launch.bind(obj,patch,done,cue,prep))
	else: _launch(obj,patch,done,cue,null)

## [param obj] 已脱离交互清单的真物，[param patch] 辅助影，[param done] 飞行尾声。
## [param cue] 离手拟音，[param prep] 可能被新检视中断的蓄势。
func _launch(obj:RiftPhysicalObject,patch:MeshInstance3D,done:Callable,cue:String,prep:Tween)->void:
	if prep: prep.kill()
	stage.set_layer(obj,stage.SHELF)
	patch.layers=stage.SHELF
	patch.show()
	var flight:=RiftPhysicalFlight.new() # 飞行属布局世界；快速选择下一件不会把已买货物带走。
	stage.world.add_child(flight)
	flight.launch(stage,obj,patch,done,cue)
	stage.set_layer(flight,stage.SHELF)
	stage.request_layout_update(1.28)
