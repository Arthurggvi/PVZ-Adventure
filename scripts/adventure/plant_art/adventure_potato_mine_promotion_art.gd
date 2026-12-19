## 土豆雷转职后更换警示灯罩与闪光配色，二转起佩戴跟随眼睛分件的墨镜。
extends RefCounted
class_name AdventurePotatoMinePromotionArt

## 土豆雷的物种编号，供卡面和图鉴匹配。
const PLANT_TYPE: int = 5
## 警示灯与樱桃、辣椒共用等阶色表。
const RankColors = preload("res://scripts/adventure/plant_art/adventure_promotion_colors.gd")
## 复用豌豆射手图集中已有的黑色墨镜裁片。
const PeaArt = preload("res://scripts/adventure/plant_art/adventure_peashooter_promotion_art.gd")
## 首次显示转职灯时加载，原始土豆雷不需要加载着色器。
const LAMP_SHADER_PATH: String = "res://shaders/potato_mine_promotion_light.gdshader"
## 墨镜裁片左上角在原眼睛贴图中的像素位置。
const GLASSES_ORIGIN: Vector2 = Vector2(-26, -4)
## 按土豆雷双眼间距调整裁片比例，以眼睛贴图像素为单位。
const GLASSES_SIZE: Vector2 = Vector2(74, 32)
## 配饰是否装备独立于此刻脸部是否已经出土。
const SUNGLASSES_EQUIPPED_META: StringName = &"potato_sunglasses_equipped"
## 原生眼位事件由身体拥有，不进入静态卡或快照。
const Pose = preload("res://scripts/adventure/plant_art/promotion_pose_binding.gd")
const GLASSES_POSE: StringName = &"PotatoGlassesPose"
const Binding = preload("res://scripts/adventure/plant_art/promotion_sprite_binding.gd")

## 键为转职次数和闪光标记。每档灯罩和闪光材质由战场、卡面和图鉴只读共用。
static var _lamp_materials: Dictionary[Vector2i, ShaderMaterial] = {}


## 在静态卡面 [param preview] 上应用 [param rank] 转外观，返回是否找到并处理灯和眼睛。
static func apply_to_preview(preview: Node2D, rank: int) -> bool:
	if preview == null:
		return false
	var body := preview.get_node_or_null(^"Plant005PotatoMine/Body/BodyCorrect") as Node2D # 卡面保留原动画分件名称。
	return apply_to_body(body, rank, false)


## 为 [param body] 应用 [param rank] 转灯色和配饰；0 恢复原灯，低于二转时隐藏墨镜。
## 返回是否成功绑定各分件。状态切换由原生动画决定。
static func apply_to_body(body: Node2D, rank: int, animate: bool = true) -> bool:
	if body == null or rank < 0 or rank > RankColors.PALETTES.size():
		return false
	var bulb := body.get_node_or_null(^"Anim_light") as Sprite2D # 埋伏时也可见的灯罩。
	var glow := body.get_node_or_null(^"Anim_glow") as Sprite2D # 出土后由原动画开关的独立闪光。
	var eyes := body.get_node_or_null(^"Anim_eye") as Sprite2D # 眼睛的姿态和可见性跟随埋伏、出土与就绪。
	var face := body.get_node_or_null(^"Anim_face") as Sprite2D # 脸部贴图到位后才有可以佩戴墨镜的表面。
	if bulb == null or glow == null or eyes == null or face == null:
		return false
	var bulb_material: ShaderMaterial = _lamp_material(rank, false) if rank > 0 else null # 灭灯时仍能识别灯罩色。
	var glow_material: ShaderMaterial = _lamp_material(rank, true) if rank > 0 else null # 亮灯时用同一色表的亮部。
	if rank > 0 and (bulb_material == null or glow_material == null):
		return false

	var glasses := eyes.get_node_or_null(^"PromotionSunglasses") as Sprite2D # 当前纯绘制层。
	if rank < 2:
		Pose.remove(body, GLASSES_POSE)
		Binding.remove_layer(eyes, &"PromotionSunglasses")
	else:
		if glasses == null:
			glasses = _add_sunglasses(eyes)
			if glasses == null:
				return false
		glasses.set_meta(SUNGLASSES_EQUIPPED_META, true)
		if not animate:
			Pose.remove(body, GLASSES_POSE)
		Pose.bind(body if animate else null, GLASSES_POSE,
			_sync_sunglasses_visibility.bind(face, glasses), [face.visibility_changed, face.texture_changed])
	if rank > 0:
		bulb.material = bulb_material
		glow.material = glow_material
	else:
		# 只撤销这套转职外观设置的材质，恢复原警示灯。
		var promotion_materials: Array = _lamp_materials.values()
		if promotion_materials.has(bulb.material):
			bulb.material = null
		if promotion_materials.has(glow.material):
			glow.material = null
	return true


## 在 [param eyes] 下创建墨镜，并检查 [param face] 的贴图是否到位。图集缺失时返回 null。
static func _add_sunglasses(eyes: Sprite2D) -> Sprite2D:
	var atlas := load(PeaArt.GEAR_ATLAS_PATH) as Texture2D # 复用已经导入的黑色墨镜素材。
	if atlas == null:
		return null
	var region: Rect2 = PeaArt.HEAD_REGIONS[0] # 一转豌豆头饰裁片只含墨镜。
	var glasses := Sprite2D.new() # 继承眼睛的变换，埋伏时随眼睛一起隐藏。
	glasses.name = &"PromotionSunglasses"
	glasses.centered = false
	glasses.region_enabled = true
	glasses.region_filter_clip_enabled = true
	glasses.region_rect = region
	glasses.texture = atlas
	glasses.position = GLASSES_ORIGIN
	glasses.scale = GLASSES_SIZE / region.size
	glasses.z_index = 1 # 覆盖眼皮分件，眨眼不会穿过镜片。
	glasses.use_parent_material = eyes.use_parent_material
	eyes.add_child(glasses)
	return glasses


## 仅在 [param face] 的原贴图实际出现时展示已装备的 [param glasses]。
static func _sync_sunglasses_visibility(face: Sprite2D, glasses: Sprite2D) -> void:
	glasses.visible = face.visible and face.texture != null and bool(glasses.get_meta(SUNGLASSES_EQUIPPED_META, false))


## 返回 [param rank] 转的灯材质；[param glowing] 为真时返回闪光材质。
## 仅资源无法加载时返回 null；成功后同类分件共享只读资源。
static func _lamp_material(rank: int, glowing: bool) -> ShaderMaterial:
	var key := Vector2i(rank, int(glowing)) # 区分同档灯罩与闪光。
	var material: ShaderMaterial = _lamp_materials.get(key) # 构建一次即可跨实例复用。
	if material != null:
		return material
	var shader := load(LAMP_SHADER_PATH) as Shader # 初次换色时才装配着色器。
	if shader == null:
		return null
	var palette: Dictionary = RankColors.PALETTES[rank - 1] # 金、蓝、紫、黑沿用同一组暗部和高光。
	material = ShaderMaterial.new()
	material.shader = shader
	material.set_shader_parameter(&"shade_tone", palette["shade"])
	material.set_shader_parameter(&"body_tone", palette["body"])
	material.set_shader_parameter(&"light_tone", palette["light"])
	material.set_shader_parameter(&"glowing", glowing)
	material.set_meta(&"shared_static_surface", true)
	_lamp_materials[key] = material
	return material
