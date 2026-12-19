## 玉米投手按转数增添蛤蟆镜和卷胡子，四转用侦探帽替换 PopCap 帽。
extends RefCounted
class_name AdventureCornPultPromotionArt

## 玉米投手的物种编号，供卡面、图鉴和资源入口匹配。
const PLANT_TYPE: int = 35
## 一至三转使用的现有透明 PopCap 帽源图。
const POPCAP_PATH: String = "res://assets/image/plant/corn_popcap_hat.png"
## 蛤蟆镜、英伦卷胡子与侦探帽共用图集。
const ATLAS_PATH: String = "res://assets/adventure/plants/corn_pult/promotion_accessories.png"
## PopCap 帽未缩小导入前的图宽，用于还原帽身裁片。
const POPCAP_SOURCE_WIDTH: float = 1536.0
## PopCap 帽保留透明边缘的原图裁片。
const POPCAP_REGION: Rect2 = Rect2(204, 86, 1120, 856)
## 图集每三个像素对应一个脸部局部像素。
const ART_SCALE: float = 1.0 / 3.0
## 双帽檐、系结和压在头顶的接触阴影。
const DETECTIVE: Rect2 = Rect2(2, 2, 150, 100)
## 金边蛤蟆镜的近大远小裁片。
const AVIATORS: Rect2 = Rect2(158, 2, 98, 46)
## 贴在脸部偏下的戏剧卷胡子。
const MOUSTACHE: Rect2 = Rect2(158, 54, 82, 29)
## 共用原生精灵的配饰绑定，卡面换阶复用图层。
const Binding = preload("res://scripts/adventure/plant_art/promotion_sprite_binding.gd")


## 给静态 [param preview] 应用 [param rank] 转外观。缺少预期植物时返回 false。
static func apply_to_preview(preview: Node2D, rank: int) -> bool:
	if preview == null:
		return false
	var body := preview.get_node_or_null(^"Plant035CornPult/Body/BodyCorrect") as Node2D # 卡面与实战使用相同的脸部坐标。
	return apply_to_body(body, rank)


## 在 [param body] 上应用 [param rank] 转配饰。零转收起配饰，缺少挂点或贴图时返回 false。
static func apply_to_body(body: Node2D, rank: int) -> bool:
	if body == null or rank < 0 or rank > 4:
		return false
	var face := body.get_node_or_null(^"Anim_face") as Sprite2D # 脸部轨道同时驱动帽子、眼镜和卷胡子。
	if face == null:
		return false
	var popcap: Texture2D = null # 一至三转才加载原有的周边帽。
	if rank > 0 and rank < 4:
		popcap = load(POPCAP_PATH) as Texture2D
		if popcap == null:
			return false
	var atlas: Texture2D = null # 蛤蟆镜出现时加载新增配饰。
	if rank >= 2:
		atlas = load(ATLAS_PATH) as Texture2D
		if atlas == null:
			return false
	_set_popcap_hat(face, popcap)
	_set_piece(face, &"CornDetectiveHat", atlas if rank == 4 else null, DETECTIVE, Vector2(2, -9.5))
	_set_piece(face, &"CornAviators", atlas, AVIATORS, Vector2(18, 33.5))
	_set_piece(face, &"CornEnglishMoustache", atlas if rank >= 3 else null, MOUSTACHE, Vector2(23, 47))
	return true


## 给 [param face] 安装 [param source] 的 PopCap 帽图，按实际导入尺寸还原裁片。空纹理时移除帽子。
static func _set_popcap_hat(face: Sprite2D, source: Texture2D) -> void:
	if source == null:
		Binding.remove_layer(face, &"PopCapHat")
		return
	var sample_scale: float = float(source.get_width()) / POPCAP_SOURCE_WIDTH # 导入会把原图缩至较小纹理。
	var hat: Sprite2D = Binding.ensure_layer(face, &"PopCapHat") # 复用卡面已存在的帽子。
	var crop := hat.texture as AtlasTexture # 同一顶帽的裁片仅在首次安装时建立。
	if crop == null:
		crop = AtlasTexture.new()
		crop.atlas = source
		crop.region = Rect2(POPCAP_REGION.position * sample_scale, POPCAP_REGION.size * sample_scale)
		crop.filter_clip = true
		hat.texture = crop
	hat.centered = true
	hat.offset = Vector2.ZERO
	hat.position = Vector2(25, 6)
	hat.rotation = -0.035
	hat.scale = Vector2(0.047, 0.041) / sample_scale
	hat.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	hat.z_index = 1
	hat.use_parent_material = true


## 把 [param atlas] 的 [param bounds] 裁片绘制在 [param face] 的 [param origin]。
## [param layer_name] 用于换阶复用，空图集时移除配饰。
static func _set_piece(face: Sprite2D, layer_name: StringName, atlas: Texture2D,
		bounds: Rect2, origin: Vector2) -> void:
	if atlas == null:
		Binding.remove_layer(face, layer_name)
		return
	var part: Sprite2D = Binding.ensure_layer(face, layer_name) # 子节点继承原生脸部的变形。
	part.texture = atlas
	part.region_enabled = true
	part.region_filter_clip_enabled = true
	part.region_rect = bounds
	part.centered = false
	part.offset = Vector2.ZERO
	part.position = origin
	part.scale = Vector2.ONE * ART_SCALE
	part.z_index = 1
	part.use_parent_material = true
