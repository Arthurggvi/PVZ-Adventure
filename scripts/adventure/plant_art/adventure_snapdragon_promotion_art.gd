## 火龙草逐转佩戴草编遮阳帽、滨海领巾和冲浪镜，四转加鸡蛋花帽饰。
extends RefCounted
class_name AdventureSnapdragonPromotionArt

## 卡面、图鉴和出战共用的物种编号。
const PLANT_TYPE: int = 55
## 双倍分辨率的透明配饰图集，首次展示转职外观时加载。
const ATLAS_PATH: String = "res://assets/adventure/plants/snapdragon/promotion_resort.png"
## 复用卡面和原生精灵的配饰子层。
const Binding = preload("res://scripts/adventure/plant_art/promotion_sprite_binding.gd")
## 原生播放器拥有头饰姿态驱动，不复制到画片。
const Pose = preload("res://scripts/adventure/plant_art/promotion_pose_binding.gd")
const HEAD_POSE: StringName = &"SnapdragonHeadPose"
## 头部共用的遮阳帽、冲浪镜和帽饰节点。
const HEAD_LAYER: StringName = &"SnapdragonResortHead"
## 领巾在实战跟随原生上茎，卡面使用静态挂点。
const SCARF_LAYER: StringName = &"SnapdragonBandana"
## 裁片及其摆放坐标的顺序。
enum Tile { VISOR, SCARF, SHADES, FLOWER }
## 图集内各件配饰的像素范围，裁片之间留有滤镜余量。
const REGIONS: Array[Rect2] = [
	Rect2(2, 2, 210, 52),
	Rect2(216, 2, 88, 78),
	Rect2(2, 84, 156, 54),
	Rect2(162, 84, 70, 64),
]
## 相对于原生头部或上茎画片左上角的局部像素。
const OFFSETS: Array[Vector2] = [
	Vector2(27, 27.5),
	Vector2(-18, 44),
	Vector2(38, 56.5),
	Vector2(35, 19.5),
]
## 双倍裁片缩回与原生分件相同的单位。
const ART_SCALE: Vector2 = Vector2(0.5, 0.5)
## 张嘴时槽位换成另一张头部画片，眼、角和帽沿仍沿用头部局部坐标。
const BREATH_FACE: Rect2 = Rect2(646, 611, 118, 123)
## 合成卡图中头部画片的比例与原点，坐标从卡图左上角计算。
const CARD_HEAD := Transform2D(Vector2(0.4163, 0), Vector2(0, 0.4086), Vector2(5.12, -0.8))
## 卡图中上茎的比例、斜角与原点；包括茎结与向后垂下的领巾。
const CARD_STEM := Transform2D(Vector2(0.3547, 0.2003), Vector2(-0.2083, 0.3538), Vector2(11.44, 21.45))


## [param head] 为纯绘制头饰，跟随 [param closed_face] 或 [param open_face] 当前画片。
static func _sync_head(head: Sprite2D, closed_face: Sprite2D, open_face: Sprite2D) -> void:
	var texture := open_face.texture as AtlasTexture # 张嘴画片与待机眼睛共享槽位。
	var mount: Sprite2D = closed_face # 默认闭嘴槽位。
	if open_face.visible and texture != null and texture.region == BREATH_FACE:
		mount = open_face
	head.transform = mount.transform
	head.visible = mount.visible
	head.modulate = mount.self_modulate


## 给 [param preview] 的静态合成卡图装配 [param rank] 转配饰。找不到原画片时返回 false。
static func apply_to_preview(preview: Node2D, rank: int) -> bool:
	if preview == null or rank < 0 or rank > 4:
		return false
	var portrait := preview.get_node_or_null(^"Artwork") as Sprite2D # 火龙草的卡面是一张合成画。
	if portrait == null:
		return false
	if rank == 0:
		Binding.remove_layer(portrait, HEAD_LAYER)
		Binding.remove_layer(portrait, SCARF_LAYER)
		return true
	var atlas := load(ATLAS_PATH) as Texture2D # 原版不依赖配饰图集。
	if atlas == null:
		return false
	var origin: Vector2 = portrait.get_rect().position # 将卡图左上角坐标换算到合成画片原点。
	var scarf: Sprite2D = _set_piece(portrait, SCARF_LAYER, atlas if rank >= 2 else null, Tile.SCARF) # 同一战场领巾裁片。
	if scarf != null:
		scarf.transform = CARD_STEM * scarf.transform
		scarf.position += origin
	var head: Sprite2D = Binding.ensure_layer(portrait, HEAD_LAYER) # 与所有头饰共用固定的卡面姿态。
	head.use_parent_material = true
	head.transform = CARD_HEAD
	head.position += origin
	_set_headwear(head, atlas, rank)
	return true


## 在 [param body] 的原生动画中绑定 [param rank] 转配饰。零转收起头饰与领巾。
## 找不到动画或挂点时返回 false。领巾随茎弯曲，头饰跟随原生张嘴和闭嘴画片。
static func apply_to_body(body: Node2D, rank: int) -> bool:
	if body == null or rank < 0 or rank > 4:
		return false
	var visual := body.get_node_or_null(^"SnapdragonVisual") as Node2D # 场景持有原生槽位和播放器。
	if visual == null:
		return false
	var rig := visual.get_node_or_null(^"Rig") as Node2D # 配饰继承原生分件公共缩放。
	var player := visual.get_node_or_null(^"AnimationPlayer") as AnimationPlayer # 动画写完后同步头部。
	if rig == null or player == null:
		return false
	var stem := rig.get_node_or_null(^"Layer03") as Sprite2D # 上茎在四段原生动画中使用固定槽位。
	var closed_face := rig.get_node_or_null(^"Layer06") as Sprite2D # 闭嘴画片所在槽位。
	var open_face := rig.get_node_or_null(^"Layer07") as Sprite2D # 张嘴时向后顺移一个槽位。
	var spark := rig.get_node_or_null(^"Layer15") as Sprite2D # 由此开始绘制独立的前景火星。
	if stem == null or closed_face == null or open_face == null or spark == null:
		return false
	var head := rig.get_node_or_null(NodePath(HEAD_LAYER)) as Sprite2D # 复用纯绘制层。
	if rank == 0:
		Pose.remove(player, HEAD_POSE)
		Binding.remove_layer(rig, HEAD_LAYER)
		Binding.remove_layer(stem, SCARF_LAYER)
		return true
	var atlas := load(ATLAS_PATH) as Texture2D # 转职实例共享 Godot 的纹理资源。
	if atlas == null:
		return false
	if head == null:
		head = Binding.ensure_layer(rig, HEAD_LAYER)
		head.use_parent_material = true
		rig.move_child(head, spark.get_index())
	_set_headwear(head, atlas, rank)
	_set_piece(stem, SCARF_LAYER, atlas if rank >= 2 else null, Tile.SCARF)
	Pose.bind(player, HEAD_POSE, _sync_head.bind(head, closed_face, open_face), [player.mixer_applied])
	return true


## 给 [param head] 以 [param atlas] 装上 [param rank] 转佩戴的帽子、眼镜和花饰。
static func _set_headwear(head: Sprite2D, atlas: Texture2D, rank: int) -> void:
	_set_piece(head, &"Visor", atlas, Tile.VISOR)
	_set_piece(head, &"SurfShades", atlas if rank >= 3 else null, Tile.SHADES)
	_set_piece(head, &"PlumeriaPin", atlas if rank == 4 else null, Tile.FLOWER)


## 在 [param anchor] 下装配 [param layer]，返回使用 [param atlas] 的 [param tile] 裁片。
## 空图集移除指定裁片，并返回 null。
static func _set_piece(anchor: Sprite2D, layer: StringName, atlas: Texture2D, tile: Tile) -> Sprite2D:
	if atlas == null:
		Binding.remove_layer(anchor, layer)
		return null
	var piece: Sprite2D = Binding.ensure_layer(anchor, layer) # 直接继承原装精灵材质及镜像朝向。
	piece.texture = atlas
	piece.region_enabled = true
	piece.region_filter_clip_enabled = true
	piece.region_rect = REGIONS[tile]
	piece.centered = false
	piece.offset = Vector2.ZERO
	piece.transform = Transform2D(0.0, ART_SCALE, 0.0, OFFSETS[tile])
	piece.use_parent_material = true
	return piece
