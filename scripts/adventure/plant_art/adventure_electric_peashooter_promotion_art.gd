## 电能豌豆专属的冷电配色；保留原版分层、表情和能量白芯，不复用芦苇的金色五阶。
extends RefCounted
class_name AdventureElectricPeashooterPromotionArt

## 电能豌豆在卡片、图鉴和存档中的稳定编号。
const PLANT_TYPE: int = 52
## 按原画彩色区域换色、保留白芯与线条的专属材质。
const PALETTE_SHADER: Shader = preload("res://shaders/electric_peashooter_palette.gdshader")
## 本体根部到头顶的局部参考高度，单位为原版动作坐标像素。
const BODY_HEIGHT: float = 84.0
## 一至五阶的亮芯、主电光和细辅色；所有电球、电弧与矩阵共用该只读色表。
const EFFECT_PALETTES: Array[Dictionary] = [
	{"core": Color("f0fff9"), "rim": Color("4cebbd"), "glow": Color("74cfff")},
	{"core": Color("f0fbff"), "rim": Color("64c8ff"), "glow": Color("728eff")},
	{"core": Color("f0f4ff"), "rim": Color("7d9cff"), "glow": Color("b18dff")},
	{"core": Color("faf3ff"), "rim": Color("c08aff"), "glow": Color("71deff")},
	{"core": Color("f5fdff"), "rim": Color("48e8ff"), "glow": Color("a481ff")},
]
## 二至五阶的根、茎和头顶轮廓色；五阶以电青为主，紫色只留在根部和辅光。
const BODY_PALETTES: Array[Dictionary] = [
	{"root": Color("507edb"), "stem": Color("58b1ec"), "tip": Color("75d7ff")},
	{"root": Color("8767d2"), "stem": Color("648bea"), "tip": Color("91b9ff")},
	{"root": Color("8660ba"), "stem": Color("ad7be1"), "tip": Color("d3a8ff")},
	{"root": Color("8e7ccc"), "stem": Color("42bfd9"), "tip": Color("79edff")},
]
## 特效不使用空间渐变，每阶只创建一份只读共享材质。
static var _effect_materials: Dictionary[int, ShaderMaterial] = {}
## 每阶共用小尺寸根光纹理，避免逐株创建图像。
static var _root_textures: Dictionary[int, GradientTexture2D] = {}

## 统一空间坐标材质与根光所有权，静态卡面只使用局部基底。
const Spatial = preload("res://scripts/adventure/plant_art/promotion_spatial_binding.gd")


## 返回 [param rank] 对应的电光颜色副本，键为 core、rim、glow；越界值夹到一至五阶。
## core 为细亮芯，rim 为主电色，glow 为低透明度辅光，调用方可独立设置透明度。
static func effect_colors(rank: int) -> Dictionary:
	return EFFECT_PALETTES[clampi(rank, 0, EFFECT_PALETTES.size() - 1)].duplicate()


## 为身体容器 [param body] 应用 [param rank] 转配色；0 恢复原画，1～4 对应二至五阶。
## 返回是否找到完整的原版美术层；保留隐藏部件以支持后续动作切换。
static func apply_to_body(body: Node2D, rank: int) -> bool:
	if body == null:
		return false
	var visual := body.get_node_or_null(^"ElectricPeashooterVisual") as Node2D # 根部对齐的原版动画容器。
	if visual == null:
		return false
	var rig := visual.get_node_or_null(^"Rig") as Node2D # PAM 转换后的分层精灵。
	if rig == null:
		return false
	var sprites: Array[Sprite2D] = [] # 同一植株所有动作部件共享渐变坐标。
	for child: Node in rig.get_children(): # 包括暂时隐藏的眨眼、发射和电光部件。
		if child is Sprite2D:
			sprites.append(child)
	return _apply_palette(visual, sprites, rank, BODY_HEIGHT)


## 为静态预览 [param preview] 应用 [param rank] 转配色；返回是否成功找到卡面。
static func apply_to_preview(preview: Node2D, rank: int) -> bool:
	if preview == null:
		return false
	var visual := preview.get_node_or_null(^"ElectricPeashooter") as Node2D # 与场上植株一致的根部锚点。
	if visual == null:
		return false
	var artwork := visual.get_node_or_null(^"Artwork") as Sprite2D # 原版透明种子包插图。
	if artwork == null or artwork.texture == null:
		return false
	var portrait_height: float = maxf(1.0, -artwork.position.y + artwork.texture.get_height() * absf(artwork.scale.y) * 0.5) # 顶边距根部的实际局部高度。
	return _apply_palette(visual, [artwork], rank, portrait_height, false)


## 为电球、电弧或命中特效 [param effect] 应用 [param rank] 转配色；缺少原版 Rig 时不作更改。
## 一阶也使用专属白芯/薄色边材质，确保所有电光入口遵循同一色表。
static func apply_to_effect(effect: Node2D, rank: int) -> void:
	if effect == null:
		return
	var rig := effect.get_node_or_null(^"Rig") as Node2D # 原动画继续驱动所有分层的位姿与透明度。
	if rig == null:
		return
	var safe_rank: int = clampi(rank, 0, EFFECT_PALETTES.size() - 1) # 缓存只使用合法阶级。
	if not _effect_materials.has(safe_rank):
		var material := _new_material(safe_rank) # 缓存拥有该只读特效材质。
		material.set_shader_parameter(&"projectile", true)
		material.set_meta(&"shared_static_surface", true)
		_effect_materials[safe_rank] = material
	for child: Node in rig.get_children(): # 隐藏层在后续动画中亮起时沿用同一颜色。
		if child is Sprite2D:
			child.material = _effect_materials[safe_rank]


## 返回原版电球片段 [param clip] 的球面半径，单位为外观场景局部像素，不含向下垂尾。
static func projectile_radius(clip: StringName) -> float:
	match clip:
		&"projectile2":
			return 24.0
		&"projectile3":
			return 32.0
	return 16.0


## 为飞行电球 [param effect] 应用 [param rank] 配色；[param clip] 决定保留原球面的尺寸。
## 原动画会跨帧复用球面和垂尾图层，所以只在球面范围外柔和隐去垂尾，不抢写任何动画属性。
static func apply_to_projectile(effect: Node2D, rank: int, clip: StringName) -> void:
	if effect == null:
		return
	var rig := effect.get_node_or_null(^"Rig") as Node2D # 保留原动画控制的全部图层和循环片段。
	if rig == null:
		return
	var material: ShaderMaterial = _new_material(clampi(rank, 0, EFFECT_PALETTES.size() - 1))
	material.set_shader_parameter(&"projectile", true)
	material.set_shader_parameter(&"trim_projectile_tail", true)
	material.set_shader_parameter(&"projectile_radius", projectile_radius(clip))
	Spatial.bind_coordinates(effect, &"ElectricProjectilePalette", material)
	for child: Node in rig.get_children(): # 攻击和命中仍使用另一共享材质，不受飞行电球裁尾影响。
		if child is Sprite2D:
			child.material = material


## 为 [param anchor] 下的 [param sprites] 绑定 [param rank] 专属颜色及参考高度 [param height]。
## 返回是否完成绑定；0 撤下本套材质，保持其他状态系统的材质所有权。
static func _apply_palette(anchor: Node2D, sprites: Array[Sprite2D], rank: int, height: float,
		dynamic: bool = true) -> bool:
	if rank < 0 or rank > BODY_PALETTES.size() or sprites.is_empty():
		return false
	var material: ShaderMaterial = _new_material(rank) if rank > 0 else null # 仅实际装配时分配。
	if material != null:
		material.set_shader_parameter(&"body_height", height)
	Spatial.apply(anchor, sprites, &"ElectricPromotionPalette", material, _root_texture(rank) if rank > 0 else null,
		Vector2(0.0, -3.0), dynamic)
	return true


## 返回第 [param rank] 阶的新材质；调用方负责本体坐标或将其标记为特效材质。
static func _new_material(rank: int) -> ShaderMaterial:
	var colors: Dictionary = effect_colors(rank) # 所有入口共用的电光色。
	var body: Dictionary = BODY_PALETTES[clampi(rank - 1, 0, BODY_PALETTES.size() - 1)] # 一阶特效不使用本体参数。
	var material := ShaderMaterial.new() # 当前植株或特效缓存拥有此实例。
	material.shader = PALETTE_SHADER
	material.set_shader_parameter(&"root_tone", body.root)
	material.set_shader_parameter(&"stem_tone", body.stem)
	material.set_shader_parameter(&"tip_tone", body.tip)
	material.set_shader_parameter(&"rim_tone", colors.rim)
	material.set_shader_parameter(&"core_tone", colors.core)
	return material


## 返回 [param rank] 对应的低透明根光，38×12 像素内渐隐，不叠加全身辉光。
static func _root_texture(rank: int) -> GradientTexture2D:
	if _root_textures.has(rank):
		return _root_textures[rank]
	var hue: Color = BODY_PALETTES[rank - 1].root # 五阶紫根光与电青头部形成小面积冷色层次。
	var gradient := Gradient.new() # 边缘完全透明，中心也不遮盖叶片。
	gradient.offsets = PackedFloat32Array([0.0, 0.42, 1.0])
	gradient.colors = PackedColorArray([Color(hue, 0.24), Color(hue, 0.10), Color(hue, 0.0)])
	var texture := GradientTexture2D.new() # 同阶卡面和战斗外观复用这一资源。
	texture.gradient = gradient
	texture.width = 38
	texture.height = 12
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	_root_textures[rank] = texture
	return texture
