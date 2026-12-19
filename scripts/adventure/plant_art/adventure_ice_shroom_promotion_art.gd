## 寒冰菇逐转佩戴口罩、墨镜和白色鸭舌帽，四转更换冰晶印花。
extends RefCounted
class_name AdventureIceShroomPromotionArt

## 供战场、卡面与图鉴复用的物种编号。
const PLANT_TYPE: int = 15
## 常规款与印花款的双倍分辨率透明图集。
const ATLAS_PATH: String = "res://assets/adventure/plants/ice_shroom/promotion_accessories.png"
## 复用精灵子层，以原生分件提供材质与变换。
const Binding = preload("res://scripts/adventure/plant_art/promotion_sprite_binding.gd")
## 动态事件独立于可复制的脸部画片。
const Pose = preload("res://scripts/adventure/plant_art/promotion_pose_binding.gd")
const FACE_POSE: StringName = &"IceShroomFacePose"
## 口罩的常规裁片，含两侧收紧的短带。
const MASK_REGION: Rect2 = Rect2(1, 3, 123, 59)
## 墨镜的常规裁片，镜片盖住原生眼位。
const SHADES_REGION: Rect2 = Rect2(130, 7, 111, 31)
## 白帽的常规裁片，帽檐的阴影贴到冰晶上。
const CAP_REGION: Rect2 = Rect2(251, 14, 145, 74)
## 第二行相对常规款的图集像素偏移。
const PRINT_ROW: Vector2 = Vector2(0, 96)
## 口罩裁片左上角在脸部贴图内的绘制原点。
const MASK_ORIGIN: Vector2 = Vector2(1.5, 7.5)
## 墨镜裁片左上角在脸部贴图内的绘制原点。
const SHADES_ORIGIN: Vector2 = Vector2(5.0, -1.5)
## 白帽裁片左上角在原生菌盖贴图内的绘制原点。
const CAP_ORIGIN: Vector2 = Vector2(17.5, -12.0)
## 绘制在眨眼分件前、菌盖后的脸部配饰层名称。
const FACE_LAYER: StringName = &"IceShroomPromotionFace"
## 脸部配饰层内的口罩节点名称。
const MASK_LAYER: StringName = &"IceShroomMask"
## 脸部配饰层内的墨镜节点名称。
const SHADES_LAYER: StringName = &"IceShroomShades"
## 菌盖上的帽子节点名称。
const CAP_LAYER: StringName = &"IceShroomCap"


## [param gear] 是纯绘制容器；从 [param face] 采样当前脸部姿态。
static func _sync_face(face: Sprite2D, gear: Sprite2D) -> void:
	gear.transform = face.transform
	gear.visible = face.visible
	gear.modulate.a = face.self_modulate.a


## 给静态卡面 [param preview] 应用 [param rank] 转配饰，返回是否找到挂点。
static func apply_to_preview(preview: Node2D, rank: int) -> bool:
	if preview == null:
		return false
	var body := preview.get_node_or_null(^"Plant015IceShroom/Body/BodyCorrect") as Node2D # 与战斗场景共用部件名称。
	return apply_to_body(body, rank, false)


## 给 [param body] 装配 [param rank] 转服饰。0 收起配饰，4 使用印花裁片。
## 返回是否找到挂点与所需资源；原生贴图始终由动画控制。
static func apply_to_body(body: Node2D, rank: int, animate: bool = true) -> bool:
	if body == null or rank < 0 or rank > 4:
		return false
	var face := body.get_node_or_null(^"Anim_face") as Sprite2D # 脸部原生贴图含两眼和嘴线。
	var crown := body.get_node_or_null(^"IceShroom_head") as Sprite2D # 冰晶菌盖与脸部分别伸缩。
	var gear := body.get_node_or_null(NodePath(FACE_LAYER)) as Sprite2D # 换阶复用纯绘制层。
	var animation := body.get_node_or_null(^"../../AnimationTree") as AnimationTree # 真实动画源。
	if face == null or crown == null:
		return false
	if rank == 0:
		Pose.remove(animation, FACE_POSE)
		Binding.remove_layer(body, FACE_LAYER)
		Binding.remove_layer(crown, CAP_LAYER)
		return true
	var atlas := load(ATLAS_PATH) as Texture2D # 第一次使用带配饰的外观才载入图集。
	if atlas == null:
		return false
	if gear == null:
		gear = Binding.ensure_layer(body, FACE_LAYER)
		gear.use_parent_material = true
		body.move_child(gear, crown.get_index())
	if not animate:
		Pose.remove(animation, FACE_POSE)
	var host: Node = animation if animate else null # 静态卡面不订阅事件。
	var signals: Array[Signal] = []
	if host != null:
		signals.append(animation.mixer_applied)
	Pose.bind(host, FACE_POSE, _sync_face.bind(face, gear), signals)
	var row: Vector2 = PRINT_ROW if rank == 4 else Vector2.ZERO # 印花款沿用相同的挂点。
	_set_piece(gear, MASK_LAYER, atlas, Rect2(MASK_REGION.position + row, MASK_REGION.size), MASK_ORIGIN)
	_set_piece(gear, SHADES_LAYER, atlas if rank >= 2 else null,
		Rect2(SHADES_REGION.position + row, SHADES_REGION.size), SHADES_ORIGIN)
	_set_piece(crown, CAP_LAYER, atlas if rank >= 3 else null,
		Rect2(CAP_REGION.position + row, CAP_REGION.size), CAP_ORIGIN)
	return true


## 将 [param atlas] 内的 [param region] 挂在 [param anchor] 的 [param origin]。
## [param layer_name] 为该配饰的独立子层名，空图集移除对应子层。
static func _set_piece(anchor: Sprite2D, layer_name: StringName, atlas: Texture2D, region: Rect2, origin: Vector2) -> void:
	if atlas == null:
		Binding.remove_layer(anchor, layer_name)
		return
	var part: Sprite2D = Binding.ensure_layer(anchor, layer_name) # 每档共用原来的节点和层级。
	part.texture = atlas
	part.region_enabled = true
	part.region_filter_clip_enabled = true
	part.region_rect = region
	part.centered = false
	part.offset = Vector2.ZERO
	part.position = origin
	part.scale = Vector2(0.5, 0.5)
	part.use_parent_material = true
