## 小喷菇每转更换一件帽顶配饰，风车叶片和帽沿都跟随原生菇帽的动画。
extends RefCounted
class_name AdventurePuffPromotionArt

## 小喷菇的物种编号，用于卡面和图鉴派发。
const PLANT_TYPE: int = 9
## 共享原生锚点下的独立绘制层管理。
const Binding = preload("res://scripts/adventure/plant_art/promotion_sprite_binding.gd")
## 共用姿态驱动的实例所有权。
const Pose = preload("res://scripts/adventure/plant_art/promotion_pose_binding.gd")
## 风车、纸箱、铁盆及接触阴影的共用图集。
const GEAR_ATLAS_PATH: String = "res://assets/adventure/plants/puff_shroom/promotion_accessories.png"
## 三转直接使用原版路障僵尸在完整状态下的路障纹理。
const CONE_TEXTURE_PATH: String = "res://assets/reanim/Zombie_cone1.png"
## 图集各格的双倍分辨率尺寸。
const FRAME_SIZE: Vector2 = Vector2(208, 232)
## 各格左上角相对菇帽贴图的锚点，单位为双倍分辨率像素。
const FRAME_ORIGIN: Vector2 = Vector2(-16, -104)
## 一至四转的正面部件，三转裁片仅绘制路障与菇帽之间的阴影。
const FRONT_REGIONS: Array[Rect2] = [Rect2(86, 60, 25, 64), Rect2(241, 71, 126, 82),
	Rect2(459, 104, 119, 54), Rect2(651, 80, 138, 69)]
## 纸箱和铁盆绕到菇帽后方的边沿。
const REAR_REGIONS: Array[Rect2] = [Rect2(), Rect2(245, 357, 116, 15), Rect2(), Rect2(651, 353, 138, 19)]
## 风车叶片的裁片，使用与支杆独立的转轴。
const ROTOR_REGION: Rect2 = Rect2(0, 232, 62, 62)
## 裁片中黄铜轴销的像素坐标。
const ROTOR_PIN: Vector2 = Vector2(31.1, 32.0)
## 叶片轴销与支杆上端重合的菇帽贴图坐标。
const ROTOR_ANCHOR: Vector2 = Vector2(41.0, -20.5)
## 旋转驱动属于真实角色的动画树，叶片本身仅保存当前绘制姿态。
const ROTOR_POSE: StringName = &"PuffPromotionRotorPose"
## 路障原图在菇帽坐标中的起点和等比缩放，和阴影裁片对齐。
const CONE_ORIGIN: Vector2 = Vector2(10, -42)
## 路障等比缩放后，底沿扣进菇帽轮廓。
const CONE_SCALE: Vector2 = Vector2(1.14, 1.14)


## 只在待机或实战使用的旋转叶片，卡面冻结在装配角度。
class PinwheelRotor:
	extends Node

	## 叶片每秒自然旋转的弧度。
	const TURN_RATE: float = TAU / 1.65

	## 同一角色菌盖上的纯绘制叶片。
	var rotor: Sprite2D

	## 以 [param delta] 秒推进旋转，随场景暂停。
	func _process(delta: float) -> void:
		rotor.rotation = fposmod(rotor.rotation + TURN_RATE * delta, TAU)


## 给卡面 [param preview] 应用 [param rank] 转外观，缺少预期主体部件时返回 false。
static func apply_to_preview(preview: Node2D, rank: int) -> bool:
	if preview == null:
		return false
	var body := preview.get_node_or_null(^"Plant009Puff/Body/BodyCorrect") as Node2D # 卡面与实战沿用同一个菇帽挂点。
	return apply_to_body(body, rank, false)


## 按 [param rank] 给 [param body] 更换帽顶配饰，0 恢复原图。只有 [param animate] 时旋转风车。
## 缺少挂点或图集时返回 false；变更转职时复用原有精灵。
static func apply_to_body(body: Node2D, rank: int, animate: bool = true) -> bool:
	if body == null or rank < 0 or rank > FRONT_REGIONS.size():
		return false
	var cap := body.get_node_or_null(^"PuffShroom_head") as Sprite2D # 待机、睡眠、喷射均由菇帽轨道变形。
	if cap == null:
		return false
	var atlas: Texture2D = null # 未转职的实体无需加载配饰纹理。
	var cone_texture: Texture2D = null # 普通橙色路障只在需要三转时装配。
	if rank > 0:
		atlas = load(GEAR_ATLAS_PATH) as Texture2D
		if atlas == null:
			return false
	if rank == 3:
		cone_texture = load(CONE_TEXTURE_PATH) as Texture2D
		if cone_texture == null:
			return false
	_set_atlas_part(cap, atlas, ^"PuffPromotionFront", FRONT_REGIONS[rank - 1] if rank > 0 else Rect2(), false)
	_set_atlas_part(cap, atlas, ^"PuffPromotionRear", REAR_REGIONS[rank - 1] if rank > 0 else Rect2(), true)
	var animation := body.get_node_or_null(^"../../AnimationTree") as AnimationTree # 动态角色独享动画源。
	_set_rotor(cap, atlas, rank == 1, animation, animate)
	_set_cone(cap, cone_texture)
	return true


## 在 [param cap] 上应用 [param atlas] 的 [param region]。由 [param path] 复用节点，[param behind_cap] 控制帽沿穿插。
static func _set_atlas_part(cap: Sprite2D, atlas: Texture2D, path: NodePath, region: Rect2, behind_cap: bool) -> void:
	var part := cap.get_node_or_null(path) as Sprite2D # 正面和后侧的裁片各自共用固定挂点。
	if not region.has_area():
		Binding.remove_layer(cap, StringName(path.get_name(0)))
		return
	if part == null:
		part = Sprite2D.new()
		part.name = path.get_name(0)
		part.texture = atlas
		part.centered = false
		part.region_enabled = true
		part.region_filter_clip_enabled = true
		part.scale = Vector2(0.5, 0.5)
		part.show_behind_parent = behind_cap
		part.use_parent_material = true
		cap.add_child(part)
	part.region_rect = region
	part.offset = FRAME_ORIGIN + region.position.posmodv(FRAME_SIZE)
	part.show()


## 在 [param cap] 上显示 [param atlas] 中的风车叶片，由 [param active] 控制是否佩戴。
## 仅 [param animate] 且具有 [param animation] 的实例创建旋转驱动。
static func _set_rotor(cap: Sprite2D, atlas: Texture2D, active: bool,
		animation: AnimationTree, animate: bool) -> void:
	var pose: PinwheelRotor = null # 已有驱动按动画实例查找，身体复制不携带它。
	if animation != null:
		pose = Pose.find(animation, ROTOR_POSE) as PinwheelRotor
	if not active:
		Pose.remove(animation, ROTOR_POSE)
		Binding.remove_layer(cap, &"PuffPromotionRotor")
		return
	var rotor: Sprite2D = Binding.ensure_layer(cap, &"PuffPromotionRotor") # 卡面、虚影与身体残留均为普通画片。
	rotor.texture = atlas
	rotor.centered = false
	rotor.region_enabled = true
	rotor.region_filter_clip_enabled = true
	rotor.region_rect = ROTOR_REGION
	rotor.offset = -ROTOR_PIN
	rotor.position = ROTOR_ANCHOR
	rotor.scale = Vector2(0.5, 0.5)
	rotor.use_parent_material = true
	if not animate or animation == null:
		Pose.remove(animation, ROTOR_POSE)
		return
	if pose == null:
		pose = PinwheelRotor.new()
		pose.name = ROTOR_POSE
		pose.rotor = rotor
		Pose.attach(animation, ROTOR_POSE, pose)
	else:
		pose.rotor = rotor


## 将原版 [param texture] 扣在 [param cap] 上；空纹理表示这档不戴路障。
static func _set_cone(cap: Sprite2D, texture: Texture2D) -> void:
	var cone := cap.get_node_or_null(^"PuffPromotionCone") as Sprite2D # 单独保留原版橙色路障的纹理和比例。
	if texture == null:
		Binding.remove_layer(cap, &"PuffPromotionCone")
		return
	if cone == null:
		cone = Sprite2D.new()
		cone.name = &"PuffPromotionCone"
		cone.texture = texture
		cone.centered = false
		cone.position = CONE_ORIGIN
		cone.scale = CONE_SCALE
		cone.use_parent_material = true
		cap.add_child(cone)
	cone.show()
