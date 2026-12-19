## 杨桃逐转单眼眨眼、戴耳机和眼镜，四转仅将果身换成青白配色。
extends RefCounted
class_name AdventureStarfruitPromotionArt

## 杨桃的物种编号。
const PLANT_TYPE: int = 30
## 二转起才加载的耳机和眼镜图集，素材以三倍像素打包。
const ATLAS_PATH: String = "res://assets/adventure/plants/starfruit/promotion_accessories.png"
## 原生眨眼帧提供右眼闭合的墨线。
const WINK_PATH: String = "res://assets/reanim/Starfruit_eyes2.png"
## 在同一果身表面重建右眼周围的果皮、画出闭眼线并应用青白配色。
const SHADER_PATH: String = "res://shaders/adventure/starfruit_promotion_surface.gdshader"
## 在原生脸部精灵下复用图层，保留脸部的动画枢轴。
const Binding = preload("res://scripts/adventure/plant_art/promotion_sprite_binding.gd")

## 耳机和眼镜在图集上的裁片。
const HEADPHONES_REGION := Rect2(2, 2, 210, 135)
const GLASSES_REGION := Rect2(2, 141, 126, 54)
## 睁眼向左、眨眼向右各移动的果身纹理像素数。
const EYE_OUTSETS := Vector2(2.2, 2.6)
## 耳罩分别贴在两侧，头梁顺着上方星角盖住顶部。
const HEADPHONES_POSITION := Vector2(17.0, -1.0)
## 两个镜框围绕调整后的眼位，露出完整的眨眼线。
const GLASSES_POSITION := Vector2(34.8, 24.0)
## 耳机略微加宽并压低头梁，使耳罩避开镜片。
const HEADPHONES_SCALE := Vector2(71.0 / 210.0, 42.0 / 135.0)
## 将眼镜的图集像素还原到果身纹理像素。
const GLASSES_SCALE := Vector2(1.0 / 3.0, 1.0 / 3.0)

## 复用耳机裁片的子层名称。
const HEADPHONES_LAYER: StringName = &"StarfruitPromotionHeadphones"
## 复用大框眼镜裁片的子层名称。
const GLASSES_LAYER: StringName = &"StarfruitPromotionGlasses"
## 原生射击可能闪现双闭眼，转职后让单眼表情接管这两个绘制层。
const BLINK_PARTS: Array[NodePath] = [^"Starfruit_eyes", ^"Starfruit_eyes2"]

## 果身使用单眼表情，嘴角仅使用青白果皮的色阶。
enum Surface { FACE, JADE_FACE, JADE }
## 首次使用对应表面才建立共享材质。
static var _surfaces: Dictionary[int, ShaderMaterial] = {}


## 给 [param preview] 中的卡面应用 [param rank] 转外观，返回是否找到原生果身。
static func apply_to_preview(preview: Node2D, rank: int) -> bool:
	return preview != null and apply_to_body(preview.get_node_or_null(^"Plant030StarFruit/Body/BodyCorrect") as Node2D, rank)


## 给 [param body] 应用 [param rank] 转外观。零转恢复原生双眼和配色。
## 缺少原生果身或贴图时返回 false。
static func apply_to_body(body: Node2D, rank: int) -> bool:
	if body == null or rank < 0 or rank > 4:
		return false
	var face := body.get_node_or_null(^"Anim_face") as Sprite2D # 待机和发射都由这个分件驱动果身。
	if face == null:
		return false
	var atlas := load(ATLAS_PATH) as Texture2D if rank >= 2 else null # 首转只需要果身材质。
	var face_mode: Surface = Surface.JADE_FACE if rank == 4 else Surface.FACE # 两种配色共用眼距和闭眼墨线。
	var fruit: ShaderMaterial = _surface(face_mode) if rank > 0 else null # 零转按原生双眼绘制。
	if (rank > 0 and fruit == null) or (rank >= 2 and atlas == null):
		return false

	_set_surface(face, fruit)
	var smile := body.get_node_or_null(^"Starfruit_smile") as Sprite2D # 嘴角只同步果皮色阶。
	if smile != null:
		_set_surface(smile, _surface(Surface.JADE) if rank == 4 else null)
	for path: NodePath in BLINK_PARTS: # 透明度使用独立于原轨道的通道，轨道仍能照常播放。
		var blink := body.get_node_or_null(path) as Sprite2D # 静态卡与本体都保留这两个眨眼分件。
		if blink != null:
			blink.modulate.a = 0.0 if rank > 0 else 1.0
	_mount_accessory(face, HEADPHONES_LAYER, atlas, HEADPHONES_REGION, HEADPHONES_POSITION, HEADPHONES_SCALE)
	_mount_accessory(face, GLASSES_LAYER, atlas if rank >= 3 else null, GLASSES_REGION, GLASSES_POSITION, GLASSES_SCALE, 1)
	return true


## 为 [param face] 装配 [param layer_name]。从 [param atlas] 取 [param region]，
## 按果身像素放在 [param position] 后应用 [param draw_scale]。[param depth] 控制绘制层级。
static func _mount_accessory(face: Sprite2D, layer_name: StringName, atlas: Texture2D, region: Rect2,
		position: Vector2, draw_scale: Vector2, depth: int = 0) -> void:
	if atlas == null:
		Binding.remove_layer(face, layer_name)
		return
	var layer: Sprite2D = _mount(face, layer_name, atlas, region, position) # 每件配饰独立贴在同一张脸上。
	layer.scale = draw_scale
	layer.z_index = depth


## 返回 [param face] 上名为 [param layer_name] 的裁片，使用 [param texture]、
## [param region] 和 [param position] 表示原图尺寸及挂点。
static func _mount(face: Sprite2D, layer_name: StringName, texture: Texture2D, region: Rect2,
		position: Vector2) -> Sprite2D:
	var layer: Sprite2D = Binding.ensure_layer(face, layer_name) # 切换同一卡面转数时复用现有节点。
	layer.texture = texture
	layer.region_enabled = true
	layer.region_rect = region
	layer.region_filter_clip_enabled = true
	layer.position = position
	return layer


## 给 [param part] 应用 [param material]。空值仅清除本外观拥有的表面。
static func _set_surface(part: Sprite2D, material: ShaderMaterial) -> void:
	if material != null:
		part.material = material
	elif part.material is ShaderMaterial:
		var shader: Shader = part.material.shader # 场景内复制的材质也保留相同着色器身份。
		if shader != null and shader.resource_path == SHADER_PATH:
			part.material = null


## 返回 [param mode] 的共享材质，只有首次使用此模式时加载着色器。
static func _surface(mode: Surface) -> ShaderMaterial:
	if not _surfaces.has(mode):
		var material := ShaderMaterial.new() # 用途相同的所有外观共享参数。
		material.shader = load(SHADER_PATH) as Shader
		var fruit_face: bool = mode == Surface.FACE or mode == Surface.JADE_FACE # 只有带原生双眼的果身参与眼距调整。
		material.set_shader_parameter(&"eye_outsets", EYE_OUTSETS if fruit_face else Vector2.ZERO)
		material.set_shader_parameter(&"tint_jade", mode != Surface.FACE)
		if fruit_face:
			var ink := load(WINK_PATH) as Texture2D # 着色时只采样闭眼帧的墨线浓度。
			if ink == null:
				return null
			material.set_shader_parameter(&"wink_ink", ink)
		material.set_meta(&"shared_static_surface", true) # 相位迷雾按场景派生，不改写共享参数。
		_surfaces[mode] = material
	return _surfaces[mode]
