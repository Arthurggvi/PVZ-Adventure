## 大蒜转职外观附着在当前蒜瓣贴图，受咬换帧时重新对齐叼在嘴角的烟。
extends RefCounted
class_name AdventureGarlicPromotionArt

## 复用配饰子层，使墨镜和烟继承原生脸部的姿态。
const Binding = preload("res://scripts/adventure/plant_art/promotion_sprite_binding.gd")
## 伤势监听属于动态外观宿主。
const Pose = preload("res://scripts/adventure/plant_art/promotion_pose_binding.gd")
const DAMAGE_POSE: StringName = &"GarlicDamagePose"

## 大蒜的物种编号，供卡面、图鉴及依赖入口匹配。
const PLANT_TYPE: int = 37
## 绷带、墨镜和烟共用的透明图集。
const ATLAS_PATH: String = "res://assets/adventure/plants/garlic/promotion_accessories.png"
## 将绷带压到当前蒜瓣轮廓并渲染紫红染色的着色器。
const SHADER_PATH: String = "res://shaders/adventure/garlic_promotion_surface.gdshader"
## 对应 61×59 原生脸部的三倍分辨率绷带区域。
const WRAP: Rect2 = Rect2(2, 2, 183, 177)
## 覆盖大小眼的墨镜裁片。
const GLASSES: Rect2 = Rect2(190, 2, 138, 51)
## 烟嘴放在裁片靠左，滤嘴边紧贴牙齿。
const CIGARETTE: Rect2 = Rect2(190, 62, 86, 15)
## 图集至原生脸部局部坐标的比例。
const ART_SCALE: float = 1.0 / 3.0
## 重伤时被咬断的三个蒜顶分件。
const STEM_TIPS: Array[NodePath] = [^"Garlic_stem1", ^"Garlic_stem2", ^"Garlic_stem3"]
## 暂时收起断开发梢时记录原有的独立透明度。
const STEM_ALPHA: StringName = &"garlic_promotion_stem_alpha"

## 普通蒜色和染色共用各自的只读绷带材质。
static var _materials: Dictionary[bool, ShaderMaterial] = {}


## 为静态 [param preview] 应用 [param rank] 转外观。未找到原生角色时返回 false。
static func apply_to_preview(preview: Node2D, rank: int) -> bool:
	return preview != null and apply_to_body(preview.get_node_or_null(^"Plant037Garlic/Body/BodyCorrect") as Node2D, rank, false)


## 在 [param body] 上绘制 [param rank] 转外观。0 收起配饰并恢复原生蒜色。
## 缺少原生挂点或贴图时返回 false。
static func apply_to_body(body: Node2D, rank: int, animate: bool = true) -> bool:
	if body == null or rank < 0 or rank > 4:
		return false
	var face := body.get_node_or_null(^"Anim_face") as Sprite2D # 健康和两个破损阶段都用这个原生挂点。
	if face == null:
		return false
	var atlas: Texture2D = null # 只有转职个体加载配饰。
	if rank > 0:
		atlas = load(ATLAS_PATH) as Texture2D
		if atlas == null:
			return false
		face.material = _surface(atlas, rank >= 3)
	elif face.material is ShaderMaterial:
		var shader: Shader = face.material.shader # 还原本外观写入的材质。
		if shader != null and shader.resource_path == SHADER_PATH:
			face.material = null
	_set_piece(face, &"GarlicSunglasses", atlas if rank >= 2 else null, GLASSES, Vector2(13.3, 20.4))
	_set_piece(face, &"GarlicCigarette", atlas if rank == 4 else null, CIGARETTE, Vector2.ZERO)

	if rank >= 3:
		if not animate:
			Pose.remove(body, DAMAGE_POSE)
		Pose.bind(body if animate else null, DAMAGE_POSE, _sync_damage_art.bind(face), [face.texture_changed])
	else:
		Pose.remove(body, DAMAGE_POSE)
		_set_broken_stems(body, false)
	return true


## 为 [param atlas] 建立绷带材质并按 [param dyed] 选择是否染蒜顶。
static func _surface(atlas: Texture2D, dyed: bool) -> ShaderMaterial:
	if not _materials.has(dyed):
		var surface := ShaderMaterial.new() # 每种着色状态首次展示时建立。
		var size: Vector2 = atlas.get_size() # 取裁片像素中心，采样不会串到邻近配饰。
		surface.shader = load(SHADER_PATH) as Shader
		surface.set_shader_parameter(&"outfit_atlas", atlas)
		surface.set_shader_parameter(&"wrap_region", Vector4(
			(WRAP.position.x + 0.5) / size.x, (WRAP.position.y + 0.5) / size.y,
			(WRAP.size.x - 1.0) / size.x, (WRAP.size.y - 1.0) / size.y))
		surface.set_shader_parameter(&"dyed_crown", dyed)
		surface.set_meta(&"shared_static_surface", true) # 相位迷雾可派生独立的局部材质。
		_materials[dyed] = surface
	return _materials[dyed]


## 在 [param face] 的 [param origin] 绘制 [param atlas] 的 [param region]。
## [param layer_name] 为换阶时复用的子精灵名称，空图集时移除此层。
static func _set_piece(face: Sprite2D, layer_name: StringName, atlas: Texture2D, region: Rect2,
		origin: Vector2) -> void:
	if atlas == null:
		Binding.remove_layer(face, layer_name)
		return
	var piece: Sprite2D = Binding.ensure_layer(face, layer_name) # 继承脸部摆动，独立于蒜瓣染色材质。
	piece.texture = atlas
	piece.region_enabled = true
	piece.region_filter_clip_enabled = true
	piece.region_rect = region
	piece.centered = false
	piece.offset = Vector2.ZERO
	piece.position = origin
	piece.scale = Vector2.ONE * ART_SCALE
	piece.z_index = 1 # 墨镜在眨眼分件前，烟在嘴唇外缘。
	piece.use_parent_material = false


## 用 [param face] 的伤势更新断开发梢及烟嘴挂点。
static func _sync_damage_art(face: Sprite2D) -> void:
	var frame: String = face.texture.resource_path.get_file() if face.texture != null else "" # 读档也沿用实际伤势。
	_set_broken_stems(face.get_parent() as Node2D, frame == "Garlic_body3.png")
	var cigarette := face.get_node_or_null(^"GarlicCigarette") as Sprite2D # 四转个体才有烟。
	if cigarette == null:
		return
	cigarette.visible = face.texture != null
	var contact := Vector2(34.5, 37.2) # 未受伤时嘴角沿着右侧门牙。
	if frame == "Garlic_body2.png":
		contact = Vector2(35.5, 37.1)
	elif frame == "Garlic_body3.png":
		contact = Vector2(42.2, 35.6)
	cigarette.position = contact
	cigarette.offset = Vector2(-2, -CIGARETTE.size.y * 0.5)
	cigarette.rotation = 0.13


## [param hidden] 为真时收起 [param body] 上已与蒜瓣断开的发梢，保留动画写入的自身透明度。
static func _set_broken_stems(body: Node2D, hidden: bool) -> void:
	for path: NodePath in STEM_TIPS: # 三条原生发梢轨道各自保留状态。
		var stem := body.get_node_or_null(path) as Sprite2D # 卡面和实战中均同名。
		if stem == null:
			continue
		if hidden:
			if not stem.has_meta(STEM_ALPHA):
				stem.set_meta(STEM_ALPHA, stem.modulate.a)
				stem.modulate.a = 0.0
		elif stem.has_meta(STEM_ALPHA):
			stem.modulate.a = float(stem.get_meta(STEM_ALPHA))
			stem.remove_meta(STEM_ALPHA)
