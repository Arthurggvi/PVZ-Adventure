## 试炼整页主视觉。只装配今日海报，早期存档与未配海报的首领可回退到图鉴肖像。
extends Control

## 画面资产按独立试炼身份保存，未开放的首领只登记美术。
const ROOT := "res://assets/adventure/ui/daily_trial/posters/"
## 给当日海报的独立效果层赋材质，底图始终只负责绘制原画。
const MOTION_SHADER = preload("res://shaders/adventure/daily_trial_poster_motion.gdshader")
## 未配专属海报时使用的中性底色、标题及情报。
const DEFAULT := {
	"title": "", "site": "", "threat": "", "symbol": &"warning",
	"accent": Color("edd2a7"), "shadow": Color("241d1c"), "motion": 0,
}
## 标题作为活字叠印。标志性危险来自对应的已经实装的试炼。
const POSTERS := {
	"black_general": {"title": "征兵令", "site": "没落营地", "threat": "二阶段冲锋残影", "symbol": &"flag",
		"accent": Color("eab288"), "shadow": Color("201816"), "motion": 1},
	"white_duke": {"title": "墓园演唱会", "site": "墓地下游", "threat": "墓碑复生 · 短时免伤", "symbol": &"grave",
		"accent": Color("f2d2ec"), "shadow": Color("20182b"), "motion": 2},
	"ming_lantern": {"title": "海潮警报", "site": "致幻洋流", "threat": "双向海啸", "symbol": &"wave",
		"accent": Color("ccdfff"), "shadow": Color("141a2c"), "motion": 3},
	"cailleach": {"title": "雪线禁行", "site": "边境雪山", "threat": "极光冰封 · 冻结斩杀", "symbol": &"ice",
		"accent": Color("ceebec"), "shadow": Color("18252b"), "motion": 4},
	"savior": {"title": "午夜弥撒", "site": "圣堂", "threat": "登场熄灯 · 半血三身", "symbol": &"lamp",
		"accent": Color("e7cd96"), "shadow": Color("211c18"), "motion": 5},
	"sky_duke": {"title": "空袭警报", "site": "花园飞艇", "threat": "二阶段 · 2 秒一架俯冲机", "symbol": &"plane",
		"accent": Color("ffd598"), "shadow": Color("16202e"), "motion": 6},
	"john": {"title": "熔炉开工令", "site": "约翰兄弟熔炉", "threat": "半血解除限制 · 狂暴", "symbol": &"charge",
		"accent": Color("ffd29e"), "shadow": Color("241a29"), "motion": 7},
	"joe": {"title": "引力禁区", "site": "熔炉",
		"accent": Color("bae8fd"), "shadow": Color("172333"), "motion": 8},
}

## 无海报、不同纵横比露边时的同色底。
var _ground: ColorRect
## 相机取景只改变这层真画与效果的共同坐标。
var _subject: Control
## 开战取景已经前进的视口宽比例，默认原画构图。
var _entry_look := 0.0
## 边到边的高分辨率主视觉。
var _art: TextureRect
## 只在没有专属美术时启用的静态图鉴头像。
var _portrait: TextureRect
## 右侧墨色用于保证文字对比度，渐变与当前海报共用一套底色。
var _side: GradientTexture2D
## 上下渐晕避免导航与大字压在亮部。
var _edge: GradientTexture2D
## 旗面光、环境和粒子都在独立承载层，既不采样也不变换人物底图。
var _effects: ColorRect
## 0 表示静止，1 至 8 对应画面着色器内的主题。
var _motion_style := 0
## 效果层仅在当前海报可用且兼容设置允许时绑定材质。
var _motion_material: ShaderMaterial

## 返回 [param trial_id] 的标题、地点、主题色和已确认的危险提示。
static func profile_for(trial_id: String) -> Dictionary:
	var result: Dictionary = POSTERS.get(trial_id, DEFAULT).duplicate()
	for field_id: String in ["title", "site", "threat"]:
		result[field_id] = DailyTrialDisplayText.field(trial_id, "poster." + field_id, str(result.get(field_id, "")))
	return result

## 返回 [param trial_id] 的海报路径，未配图时返回空串；此处只读注册表。
static func path_for(trial_id: String) -> String:
	return ROOT + trial_id + ".webp" if POSTERS.has(trial_id) else ""

## 构造跨整页的图层。渐变皆为一维静态纹理。
func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ground = ColorRect.new()
	_full_bleed(_ground)
	_subject = Control.new()
	_full_bleed(_subject)
	_art = TextureRect.new()
	_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_full_bleed(_art, _subject)
	_effects = ColorRect.new()
	_effects.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_effects.hide()
	_subject.add_child(_effects)
	_portrait = TextureRect.new()
	_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_subject.add_child(_portrait)
	_side = _shade(false)
	_edge = _shade(true)
	resized.connect(_align_subject)
	Global.config_service.optional_rendering_changed.connect(_set_motion_disabled)
	_align_subject()
	reset(DEFAULT.shadow)

## 用 [param shadow] 和 [param motion_style] 重置今日配色及动效，释放上一张海报。
func reset(shadow: Color, motion_style: int = 0) -> void:
	_art.texture = null
	_effects.hide()
	_effects.material = null
	_motion_style = motion_style
	_portrait.texture = null
	_ground.color = shadow
	_side.gradient.colors = PackedColorArray([Color(shadow, 0.0), Color(shadow, 0.0),
		Color(shadow, 0.70), Color(shadow, 0.85), Color(shadow, 0.92)])
	_edge.gradient.colors = PackedColorArray([Color(shadow, 0.78), Color(shadow, 0.0),
		Color(shadow, 0.0), Color(shadow, 0.46), Color(shadow, 0.89)])

## 采用共享队列准备完成的 [param picture]。[param full_scene] 区分整页海报和头像回退。
func show_picture(picture: Texture2D, full_scene: bool) -> void:
	if full_scene:
		_art.texture = picture
		var disabled: bool = Global.config_service.optional_rendering_disabled # 与游戏的兼容画质同步。
		_set_motion_disabled(disabled)
	else:
		_portrait.texture = picture

## 返回当前全幅原画和两份墨色包络。告示栏中的印相直接使用同一张图。
func notice_picture() -> Dictionary:
	return {"art": _art.texture, "side": _side, "edge": _edge}

## [param disabled] 为真时停止绘制效果层。底图在两种设置下都保持同一位置和比例。
func _set_motion_disabled(disabled: bool) -> void:
	if disabled or _art.texture == null or _motion_style == 0:
		_effects.hide()
		_effects.material = null
		return
	if _motion_material == null:
		_motion_material = ShaderMaterial.new()
		_motion_material.shader = MOTION_SHADER
	_motion_material.set_shader_parameter("motif", _motion_style)
	_effects.material = _motion_material
	_fit_effects()
	_effects.show()

## 按海报的居中填充计算同一份源图裁边，效果矩形只罩住有动效的左侧区域。
func _fit_effects() -> void:
	if _effects.material == null or _art.texture == null or minf(size.x, size.y) <= 0:
		return
	var source := _art.texture.get_size() # 原画像素尺寸只供比例换算。
	var cover := maxf(size.x / source.x, size.y / source.y) # 与底图 KEEP_ASPECT_COVERED 同一居中缩放。
	var span := size / (source * cover) # 视口覆盖的源图宽高，范围为 0 至 1。
	var origin := (Vector2.ONE - span) * 0.5 # 原画被裁掉的左边和上边。
	var fraction := clampf((0.78 - origin.x) / span.x, 0.0, 1.0) # 限制额外绘制范围，减少栏下 overdraw。
	_effects.size = Vector2(size.x * fraction, size.y)
	_motion_material.set_shader_parameter("source_region", Vector4(origin.x, origin.y, span.x * fraction, span.y))

## [param node] 覆盖 [param parent] 但不占用输入。默认覆盖本页视口。
func _full_bleed(node: Control, parent: Control = null) -> void:
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mount := parent if parent != null else self # 取景层和固定层分别保有自己的坐标系。
	mount.add_child(node)
	node.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

## [param distance] 是进入选卡前向右取景的视口宽比例。统一变换保证环境效果紧贴原画。
func set_entry_look(distance: float) -> void:
	_entry_look = distance
	_subject.position.x = -size.x * distance
	_subject.pivot_offset = size * Vector2(0.5, 0.46)
	_subject.scale = Vector2.ONE * (1.0 + 3.5 * absf(distance))

## [param vertical] 为真生成上下渐晕，否则生成由左向右的墨色。
func _shade(vertical: bool) -> GradientTexture2D:
	var gradient := Gradient.new() # 从主体无损过渡到文字背后的深色。
	gradient.offsets = PackedFloat32Array([0.0, 0.235, 0.61, 0.89, 1.0] if vertical
		else [0.0, 0.43, 0.59, 0.74, 1.0])
	var texture := GradientTexture2D.new() # 只需一行或一列像素，缩放后由 GPU 插值。
	texture.width = 1 if vertical else 256
	texture.height = 256 if vertical else 1
	texture.fill_to = Vector2.DOWN if vertical else Vector2.RIGHT
	texture.gradient = gradient
	var layer := TextureRect.new() # 纹理与海报使用同样的视口范围。
	layer.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	layer.texture = texture
	_full_bleed(layer)
	return texture

## 调整海报效果和静态回退肖像，保持各自与主体对齐。
func _align_subject() -> void:
	_fit_effects()
	var diameter := size.y * 0.56 # 图鉴头像占视口高度的一半左右。
	_portrait.size = Vector2(diameter, diameter)
	_portrait.position = size * Vector2(0.33, 0.47) - _portrait.size * 0.5
	set_entry_look(_entry_look)
