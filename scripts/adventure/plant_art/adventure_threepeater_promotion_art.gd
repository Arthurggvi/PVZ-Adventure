## 三线射手三个头分别更换小路障、小铁桶与黑礼帽，四转再为每个头戴墨镜。
extends RefCounted
class_name AdventureThreepeaterPromotionArt

## 三线射手的物种编号。
const PLANT_TYPE: int = 19
## 原生变换与绘制层各自独立，统一撤销。
const Pose = preload("res://scripts/adventure/plant_art/promotion_pose_binding.gd")
const Binding = preload("res://scripts/adventure/plant_art/promotion_sprite_binding.gd")
## 四档头饰使用同一份双倍分辨率图集，仅在显示已转职角色时加载。
const ATLAS_PATH: String = "res://assets/adventure/plants/threepeater/promotion_headgear.png"
## 三条原生脸部轨道，分别驱动每个头的待机与开火变形。
const FACE_PATHS: Array[NodePath] = [
	^"Anim_head1/Node2D/Anim_face1", ^"Anim_head2/Node2D/Anim_face2", ^"Anim_head3/Node2D/Anim_face3",
]
## 同一个头在切换档位时复用的绘制层名称。
const GEAR_LAYER: StringName = &"ThreepeaterPromotionGear"
## 位于原有脸部下、驱动绘制层的挂点名称。
const MOUNT_NAME: StringName = &"ThreepeaterGearMount"
## 图集中每档画格的大小，单位为图集像素。
const TILE_SIZE: Vector2 = Vector2(74, 76)
## 画格左上角相对原生脸部贴图左上角的位置。
const TILE_ORIGIN: Vector2 = Vector2(-3, -24)
## 一至四转的裁片；四转与三转共用礼帽并遮住两只眼睛。
const REGIONS: Array[Rect2] = [
	Rect2(9, 16, 50, 49), Rect2(87, 20, 46, 45), Rect2(12, 101, 47, 40), Rect2(86, 101, 48, 50),
]
## 每张卡的原始比例，重复切换转数时用同一个基准重新构图。
const CARD_SCALE_META: StringName = &"threepeater_promotion_base_scale"
## 卡面预览容器内预留可见边距后的帽尖上界。
const CARD_TOP_LIMIT: float = -26.0


## 为 [param preview] 应用 [param rank] 转外观并校准卡面构图，返回是否找到全部头部。
static func apply_to_preview(preview: Node2D, rank: int) -> bool:
	if preview == null:
		return false
	var plant := preview.get_node_or_null(^"Plant019ThreePeater") as Node2D # 卡面小像的原始缩放枢轴。
	if plant == null:
		return false
	var body := plant.get_node_or_null(^"Body/BodyCorrect") as Node2D # 卡面沿用三个独立的头部结构。
	if not apply_to_body(body, rank, false):
		return false
	var base_scale: Vector2 = plant.get_meta(CARD_SCALE_META, plant.scale) # 恢复基准后再按本档裁片计算。
	plant.set_meta(CARD_SCALE_META, base_scale)
	plant.scale = base_scale
	if rank > 0:
		var top: float = INF # 取三个头饰中最高的可见画格上沿。
		for path: NodePath in FACE_PATHS: # 三个头的高度与倾角均沿用原卡面。
			var gear := body.get_node(path).get_parent().get_node(NodePath(GEAR_LAYER)) as Sprite2D # 当前档位的实际裁片。
			var transform: Transform2D = preview.global_transform.affine_inverse() * gear.global_transform # 转入卡面局部坐标。
			top = minf(top, (transform * gear.get_rect()).position.y)
		if top < CARD_TOP_LIMIT:
			plant.scale *= (plant.position.y - CARD_TOP_LIMIT) / (plant.position.y - top)
	return true


## 在 [param body] 的三个独立头部应用 [param rank] 转外观，0 恢复原图。
## 只在全部原生挂点齐备时应用，返回是否处理成功。
static func apply_to_body(body: Node2D, rank: int, animate: bool = true) -> bool:
	if body == null or rank < 0 or rank > REGIONS.size():
		return false
	var faces: Array[Sprite2D] = [] # 装配前先确认三个部件都在场景里。
	for path: NodePath in FACE_PATHS: # 依序取得下、中、上三个头的原生脸部。
		var face := body.get_node_or_null(path) as Sprite2D # 局部变换在待机和开火轨道中分别更新。
		if face == null:
			return false
		faces.append(face)
	if rank == 0:
		for face: Sprite2D in faces: # 零转卡面不需要加载任何头饰。
			Pose.remove(face, MOUNT_NAME)
			Binding.remove_layer(face.get_parent() as Node2D, GEAR_LAYER)
		return true
	var atlas := load(ATLAS_PATH) as Texture2D # 所有已转职三线射手共用 Godot 的纹理缓存。
	if atlas == null:
		return false
	var region: Rect2 = REGIONS[rank - 1] # 同档的三个头使用相同配饰，各自跟随动画。
	for face: Sprite2D in faces: # 独立绑定每个头，保留原有头部之间的前后顺序。
		_mount(face, atlas, region, animate)
	return true


## 将 [param atlas] 的 [param region] 裁片装到 [param face]，随脸部记录的位移、缩放和转动同步更新。
static func _mount(face: Sprite2D, atlas: Texture2D, region: Rect2, animate: bool) -> void:
	var head := face.get_parent() as Node2D # 该分支独立排列脸、眨眼和炮口。
	var gear := head.get_node_or_null(NodePath(GEAR_LAYER)) as Sprite2D # 放在同一头分支的最后，镜片盖住眨眼分件。
	if gear == null:
		gear = Sprite2D.new()
		gear.name = GEAR_LAYER
		gear.centered = false
		gear.region_enabled = true
		gear.region_filter_clip_enabled = true
		gear.use_parent_material = face.use_parent_material
		head.add_child(gear)
	var origin: Vector2 = face.get_rect().position + TILE_ORIGIN + region.position.posmodv(TILE_SIZE) * 0.5
	var fit := Transform2D(0.0, Vector2(0.5, 0.5), 0.0, origin)
	Pose.follow_transform(face, gear, MOUNT_NAME, fit, animate)
	gear.texture = atlas
	gear.region_rect = region
	gear.show()
