## 坚果的冬装转职外观，实战、卡面与图鉴沿用同一套原生挂点。
extends RefCounted
class_name AdventureWallnutPromotionArt

## 坚果的物种编号，与高坚果及保龄球分开。
const PLANT_TYPE: int = 4
## 转职撤销使用公共绘制层所有权。
const Binding = preload("res://scripts/adventure/plant_art/promotion_sprite_binding.gd")
## 只在实际需要转职外观时加载冬装图集。
const GEAR_ATLAS_PATH: String = "res://assets/adventure/plants/wallnut/winter_accessories.png"
## 图集每格在双倍分辨率下的像素尺寸。
const FRAME_SIZE: Vector2 = Vector2(224, 264)
## 每格左上角相对原生主体贴图的坐标，使用双倍分辨率像素。
const FRAME_ORIGIN: Vector2 = Vector2(-12, -62)
## 转职卡面缩进图框，为帽尖留出卡头空间。
const CARD_WINTER_SCALE: Vector2 = Vector2(0.8, 0.8)
## 卡面反复换阶时用它恢复原构图，避免累积缩放。
const CARD_BASE_POSE: StringName = &"wallnut_card_base_pose"
## 面向玩家的裁片，含压在完好与破损壳面共同区域里的接触阴影。
const FRONT_REGIONS: Array[Rect2] = [
	Rect2(26, 20, 156, 107),
	Rect2(250, 20, 172, 237),
	Rect2(474, 20, 172, 237),
	Rect2(698, 20, 172, 238),
]
## 绕过外沿的帽檐、镜带与围巾边缘，由原生壳体遮挡。
const REAR_REGIONS: Array[Rect2] = [
	Rect2(44, 351, 138, 29),
	Rect2(250, 351, 172, 141),
	Rect2(474, 351, 172, 141),
	Rect2(698, 351, 170, 141),
]

## 在卡面 [param preview] 上显示 [param rank] 转的冬装。找不到预期分件时返回 false。
static func apply_to_preview(preview: Node2D, rank: int) -> bool:
	if preview == null:
		return false
	var model := preview.get_node_or_null(^"Plant004WallNut") as Node2D # 卡面角色根节点控制图框构图。
	if model == null or not apply_to_body(model.get_node_or_null(^"Body/BodyCorrect") as Node2D, rank):
		return false
	if rank > 0 and not model.has_meta(CARD_BASE_POSE):
		model.set_meta(CARD_BASE_POSE, model.transform)
	if model.has_meta(CARD_BASE_POSE):
		var base_pose: Transform2D = model.get_meta(CARD_BASE_POSE) # 以原模板脚点为中心，保留卡头和费用区。
		model.transform = base_pose.scaled_local(CARD_WINTER_SCALE) if rank > 0 else base_pose
	return true


## 给 [param body] 套用 [param rank] 转的冬装，0 撤销已装配的配饰。
## 缺少主体或图集时返回 false；换阶复用壳前与壳后的精灵。
static func apply_to_body(body: Node2D, rank: int) -> bool:
	if body == null or rank < 0 or rank > FRONT_REGIONS.size():
		return false
	var shell := body.get_node_or_null(^"Anim_face") as Sprite2D # 原生待机、变形以及裂壳换图都落在同一节点。
	if shell == null:
		return false
	var front := shell.get_node_or_null(^"WallnutWinterGear") as Sprite2D # 前幅与接触阴影覆盖在壳面上。
	var rear := shell.get_node_or_null(^"WallnutWinterWrap") as Sprite2D # 卷到壳后的边缘与前幅同步摆动。
	if rank == 0:
		Binding.remove_layer(shell, &"WallnutWinterGear")
		Binding.remove_layer(shell, &"WallnutWinterWrap")
		return true
	if front == null or rear == null:
		var atlas := load(GEAR_ATLAS_PATH) as Texture2D # 同一图集同时容纳壳前和壳后的裁片。
		if atlas == null:
			return false
		if front == null:
			front = _add_layer(shell, atlas, &"WallnutWinterGear", false)
		if rear == null:
			rear = _add_layer(shell, atlas, &"WallnutWinterWrap", true)
	_set_region(front, FRONT_REGIONS[rank - 1])
	_set_region(rear, REAR_REGIONS[rank - 1])
	return true


## 在 [param shell] 下创建使用 [param atlas] 的 [param layer_name]。[param behind_shell] 决定是否被壳体挡住。
static func _add_layer(shell: Sprite2D, atlas: Texture2D, layer_name: StringName, behind_shell: bool) -> Sprite2D:
	var sprite := Sprite2D.new() # 原生动画只动壳体，裁片直接继承位置、缩放与倾斜。
	sprite.name = layer_name
	sprite.texture = atlas
	sprite.centered = false
	sprite.region_enabled = true
	sprite.region_filter_clip_enabled = true
	sprite.scale = Vector2(0.5, 0.5)
	sprite.show_behind_parent = behind_shell
	sprite.z_index = 0 if behind_shell else 1 # 镜片在眨眼分件前，镜带在壳体后。
	sprite.use_parent_material = true
	shell.add_child(sprite)
	return sprite


## 让 [param sprite] 显示 [param region]，用格内偏移恢复裁切前的贴合坐标。
static func _set_region(sprite: Sprite2D, region: Rect2) -> void:
	sprite.region_rect = region
	sprite.offset = FRAME_ORIGIN + region.position.posmodv(FRAME_SIZE)
	sprite.show()
