## 蒲公英逐转佩戴绒围脖、额头眼罩和软拖鞋，四转以格纹小披肩替换绒围脖。
extends RefCounted
class_name AdventureDandelionPromotionArt

## 卡面、图鉴和资源入口使用的物种编号。
const PLANT_TYPE: int = 54
## 仅在实际展示转职配饰时加载的双倍分辨率图集。
const ATLAS_PATH: String = "res://assets/adventure/plants/dandelion/promotion_loungewear.png"
## 复用原生画片下的配饰子层。
const Binding = preload("res://scripts/adventure/plant_art/promotion_sprite_binding.gd")
## 独立于原生画片的姿态所有权。
const Pose = preload("res://scripts/adventure/plant_art/promotion_pose_binding.gd")
const OUTFIT_POSE: StringName = &"DandelionWardrobePose"
## 同一个实例换转时复用的整套配饰节点。
const OUTFIT: StringName = &"DandelionLoungewear"
## 配饰裁片按围脖、眼罩、左右拖鞋和披肩的顺序登记。
enum Tile { COWL, EYE_MASK, LEFT_SLIPPER, RIGHT_SLIPPER, SHAWL }
## 每个裁片在配饰图集中的像素范围。
const REGIONS: Array[Rect2] = [
	Rect2(2, 2, 108, 54),
	Rect2(114, 2, 126, 46),
	Rect2(244, 2, 96, 54),
	Rect2(344, 2, 96, 54),
	Rect2(2, 60, 146, 62),
]
## 裁片左上角相对对应原生分件的局部像素。眼罩抬过两眼，鞋沿扣在脚叶上。
const OFFSETS: Array[Vector2] = [
	Vector2(11.5, 45),
	Vector2(7.5, -3),
	Vector2(2, 7),
	Vector2(11, 4),
	Vector2(2, 44),
]
## 衣物位图是原生分件的两倍采样。
const ART_SCALE: Vector2 = Vector2(0.5, 0.5)
## 原图集中脸部和前脚叶的裁片身份，各动作可以使用不同的显示列表槽位。
const HEAD: Rect2 = Rect2(92, 603, 77, 62)
const LEFT_LEAF: Rect2 = Rect2(852, 607, 62, 39)
const RIGHT_LEAF: Rect2 = Rect2(916, 607, 63, 35)
## 合成卡面中的脸部与脚叶在画片左上角坐标系内的原点和比例。
const CARD_HEAD := Transform2D(0.0, Vector2(0.45, 0.45), 0.0, Vector2(25, 26.5))
const CARD_LEFT := Transform2D(0.0, Vector2(0.49, 0.49), 0.0, Vector2(14, 57))
const CARD_RIGHT := Transform2D(0.0, Vector2(0.49, 0.49), 0.0, Vector2(38.9, 57.2))


## 保留同一套配饰节点，在原动画换槽时重新定位，不复制原生分件。
class Wardrobe:
	extends Node

	## 原生 PAM 的固定槽位，按该帧是否绘制对应裁片选择挂点。
	var sources: Array[Sprite2D] = []
	## 围脖或披肩、眼罩、左右拖鞋。当前档未佩戴的元素为空。
	var pieces: Array[Sprite2D] = []
	## 首选上一帧仍适用的脸部与两片脚叶槽位。
	var face: Sprite2D
	var left: Sprite2D
	var right: Sprite2D

	## 原生动画完成本帧属性写入后同步衣物，保留头部和鞋底各自的姿态。
	func sync_pose() -> void:
		if pieces.is_empty():
			return
		face = _anchor(face, HEAD)
		_follow(pieces[0], face)
		_follow(pieces[1], face)
		if pieces[2] != null:
			left = _anchor(left, LEFT_LEAF)
			right = _anchor(right, RIGHT_LEAF)
			_follow(pieces[2], left)
			_follow(pieces[3], right)

	## 查找实际显示 [param region] 的原生分件。稳定帧优先使用 [param previous]。
	func _anchor(previous: Sprite2D, region: Rect2) -> Sprite2D:
		if _matches(previous, region):
			return previous
		for source: Sprite2D in sources: # 仅在原动画切换显示列表槽位后搜索。
			if _matches(source, region):
				return source
		return null

	## 返回 [param source] 当前是否绘制 [param region]。
	func _matches(source: Sprite2D, region: Rect2) -> bool:
		if source == null or not source.visible or source.self_modulate.a <= 0.0:
			return false
		var tile := source.texture as AtlasTexture # 槽位的身份随播放的画片改变。
		return tile != null and tile.region == region

	## 将 [param piece] 随 [param mount] 的变换及本帧透明度合成。
	func _follow(piece: Sprite2D, mount: Sprite2D) -> void:
		if piece == null:
			return
		piece.visible = mount != null
		if mount != null:
			piece.transform = mount.transform.scaled_local(ART_SCALE)
			piece.self_modulate = mount.self_modulate


## 为静态 [param preview] 的合成画片应用 [param rank] 转服饰，返回是否找到画片。
static func apply_to_preview(preview: Node2D, rank: int) -> bool:
	if preview == null or rank < 0 or rank > 4:
		return false
	var portrait := preview.get_node_or_null(^"Artwork") as Sprite2D # 卡面使用单张原生合成图。
	if portrait == null:
		return false
	if rank == 0:
		Binding.remove_layer(portrait, OUTFIT)
		return true
	var atlas := load(ATLAS_PATH) as Texture2D # 零转时不加载位图。
	if atlas == null:
		return false
	var outfit: Sprite2D = Binding.ensure_layer(portrait, OUTFIT) # 卡面换转时复用子层。
	outfit.use_parent_material = true
	var pieces: Array[Sprite2D] = _set_outfit(outfit, atlas, rank) # 卡面与实战使用同一个图集裁片。
	var mounts: Array[Transform2D] = [CARD_HEAD, CARD_HEAD, CARD_LEFT, CARD_RIGHT] # 卡面使用固定的原画坐标。
	for slot: int in range(pieces.size()): # 衣领、眼罩和两只鞋各用对应的标准分件比例。
		var piece: Sprite2D = pieces[slot] # 未佩戴的配饰不会占绘制层。
		if piece != null:
			var pose: Transform2D = mounts[slot].scaled_local(ART_SCALE) # 双倍图集缩回到合成画片比例。
			pose.origin += portrait.get_rect().position
			piece.transform = pose
	return true


## 为 [param body] 的原生动画配上 [param rank] 转服饰。零转移除衣物及其动画监听。
static func apply_to_body(body: Node2D, rank: int) -> bool:
	if body == null or rank < 0 or rank > 4:
		return false
	var visual := body.get_node_or_null(^"DandelionVisual") as Node2D # 原生分件和动画播放器在同一场景。
	if visual == null:
		return false
	var rig := visual.get_node_or_null(^"Rig") as Node2D # 与原生动作及转职后坐共用这一层坐标。
	var player := visual.get_node_or_null(^"AnimationPlayer") as AnimationPlayer # 每次原画姿态写入后更新衣物。
	if rig == null or player == null:
		return false
	var outfit := rig.get_node_or_null(NodePath(OUTFIT)) as Sprite2D # 纯绘制容器。
	var pose := Pose.find(player, OUTFIT_POSE) as Wardrobe # 独立动画宿主。
	if rank == 0:
		Pose.remove(player, OUTFIT_POSE)
		Binding.remove_layer(rig, OUTFIT)
		return true
	var atlas := load(ATLAS_PATH) as Texture2D # 仅在带配饰的实例上加载。
	if atlas == null:
		return false
	if outfit == null:
		outfit = Binding.ensure_layer(rig, OUTFIT)
		outfit.use_parent_material = true
	if pose == null:
		pose = Wardrobe.new()
		for source: Node in rig.get_children(): # 只缓存原生显示列表。
			if source is Sprite2D and source != outfit:
				pose.sources.append(source)
		pose.pieces = _set_outfit(outfit, atlas, rank)
		Pose.attach(player, OUTFIT_POSE, pose)
		Pose.connect_once(player.mixer_applied, pose.sync_pose)
	else:
		pose.pieces = _set_outfit(outfit, atlas, rank)
	pose.sync_pose()
	return true


## 给 [param outfit] 按 [param rank] 从 [param atlas] 装配裁片，返回按挂点顺序排列的衣物。
static func _set_outfit(outfit: Sprite2D, atlas: Texture2D, rank: int) -> Array[Sprite2D]:
	return [
		_set_piece(outfit, &"Neckwear", atlas, Tile.SHAWL if rank == 4 else Tile.COWL),
		_set_piece(outfit, &"SleepMask", atlas if rank >= 2 else null, Tile.EYE_MASK),
		_set_piece(outfit, &"LeftSlipper", atlas if rank >= 3 else null, Tile.LEFT_SLIPPER),
		_set_piece(outfit, &"RightSlipper", atlas if rank >= 3 else null, Tile.RIGHT_SLIPPER),
	]


## 给 [param outfit] 中的 [param layer] 应用 [param atlas] 的 [param tile] 裁片。
## 空图集移除相应衣物。裁片偏移以原生分件左上角为准。
static func _set_piece(outfit: Sprite2D, layer: StringName, atlas: Texture2D, tile: Tile) -> Sprite2D:
	if atlas == null:
		Binding.remove_layer(outfit, layer)
		return null
	var piece: Sprite2D = Binding.ensure_layer(outfit, layer) # 独立衣物层共用宿主材质。
	piece.texture = atlas
	piece.region_enabled = true
	piece.region_filter_clip_enabled = true
	piece.region_rect = REGIONS[tile]
	piece.centered = false
	piece.offset = OFFSETS[tile] / ART_SCALE
	piece.use_parent_material = true
	return piece
