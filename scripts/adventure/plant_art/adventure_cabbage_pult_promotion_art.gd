## 卷心菜投手按转数佩戴棒球帽、领结及单片眼镜，四转使用同版型的蓝色图集。
extends RefCounted
class_name AdventureCabbagePultPromotionArt

## 通用的配饰子层绑定，共用原生精灵的动画。
const Binding = preload("res://scripts/adventure/plant_art/promotion_sprite_binding.gd")

## 卷心菜投手的物种编号，供卡面、图鉴和资源入口匹配。
const PLANT_TYPE: int = 33
## 暖色在首行，蓝色在次行；只有转职外观需要加载图集。
const ATLAS_PATH: String = "res://assets/adventure/plants/cabbage_pult/promotion_accessories.png"
## 两种配色在图集内相隔的像素距离。
const BLUE_ROW: Vector2 = Vector2(0, 106)
## 图集每三个像素对应脸部贴图的一个局部像素。
const ART_SCALE: float = 1.0 / 3.0
## 压低后的帽冠、前倾的帽檐以及与原生头叶对齐的接触阴影。
const CAP: Rect2 = Rect2(2, 2, 154, 100)
## 帽冠以头叶上缘为支点，帽圈向后包住头顶，帽檐贴向额前。
const CAP_ORIGIN: Vector2 = Vector2(6, -12)
## 领结的双侧褶皱和结心。
const BOW: Rect2 = Rect2(158, 2, 66, 38)
## 带有短链的单片眼镜，镜片内部透出本来的眼睛。
const MONOCLE: Rect2 = Rect2(158, 46, 46, 54)


## 给静态 [param preview] 显示 [param rank] 转配饰，使用与实战相同的脸部锚点。
## 返回是否找到并装配角色；0 恢复原本的卡面。
static func apply_to_preview(preview: Node2D, rank: int) -> bool:
	if preview == null:
		return false
	var body := preview.get_node_or_null(^"Plant033CabbagePult/Body/BodyCorrect") as Node2D # 卡面保留原生脸部坐标。
	return apply_to_body(body, rank)


## 在 [param body] 上安装 [param rank] 转的配饰。0 收起全部配饰。
## 缺少原生脸部或所需贴图时返回 false。
static func apply_to_body(body: Node2D, rank: int) -> bool:
	if body == null or rank < 0 or rank > 4:
		return false
	var face := body.get_node_or_null(^"Anim_face") as Sprite2D # 各配饰继承投掷动画里的头部旋转和变形。
	if face == null:
		return false
	var atlas: Texture2D = null # 原生卡面和战斗实例保持惰性加载。
	if rank > 0:
		atlas = load(ATLAS_PATH) as Texture2D
		if atlas == null:
			return false
	var palette_offset: Vector2 = BLUE_ROW if rank == 4 else Vector2.ZERO # 四转换色时使用相同的剪裁和挂点。
	_set_piece(face, &"CabbageBaseballCap", atlas, CAP, palette_offset, CAP_ORIGIN, 0)
	_set_piece(face, &"CabbageBowTie", atlas if rank >= 2 else null, BOW, palette_offset, Vector2(27, 37), 1)
	_set_piece(face, &"CabbageMonocle", atlas if rank >= 3 else null, MONOCLE, palette_offset, Vector2(31, 23.5), 1)
	return true


## [param anchor] 的子精灵绘制 [param atlas] 的 [param bounds] 裁片。
## [param layer_name] 用于反复换阶，[param palette_offset] 切换配色，[param origin] 使用脸部局部坐标。
## [param depth] 将领结放在前叶交界处，并使镜框覆盖眨眼分件。空图集时移除配饰。
static func _set_piece(anchor: Sprite2D, layer_name: StringName, atlas: Texture2D, bounds: Rect2,
		palette_offset: Vector2, origin: Vector2, depth: int) -> void:
	if atlas == null:
		Binding.remove_layer(anchor, layer_name)
		return
	var piece: Sprite2D = Binding.ensure_layer(anchor, layer_name) # 小像换阶复用已有精灵。
	piece.texture = atlas
	piece.region_enabled = true
	piece.region_filter_clip_enabled = true
	piece.region_rect = Rect2(bounds.position + palette_offset, bounds.size)
	piece.centered = false
	piece.offset = Vector2.ZERO
	piece.position = origin
	piece.scale = Vector2.ONE * ART_SCALE
	piece.z_index = depth
	piece.use_parent_material = true
