## 晶石商店展台。货品居中静置，换货、待机和到账由材质光路表现。
extends Control

## 展品定位、缺图符号与商店共用设计坐标。
const Chrome = preload("res://scripts/ladder/ui/ladder_panel_skin.gd")
## 货品原画的揭幕和扫光材质。
const EXHIBIT_SHADER = preload("res://shaders/ladder_shop_exhibit.gdshader")
## 石台局部染光、涟漪和软阴影材质。
const PEDESTAL_SHADER = preload("res://shaders/ladder_shop_pedestal.gdshader")
## 光场范围，只覆盖左侧展品和台面。
const BOUNDS := Rect2(96, 151, 308, 287)
## 原画贴图在光场内的固定位置，布局不随补间改变。
const ART_BOUNDS := Rect2(73, 69, 163, 163)
## 台面光圈在光场内的中心，和展品处于同一垂直中轴。
const PEDESTAL_CENTER := Vector2(154.5, 259.0)

## 原生贴图控件负责按实际资源的长宽比显示完整商品。
var _art: TextureRect
## 缺少贴图时使用同一中心的道具占位。
var _fallback: Control
## 位于展品后方的局部台面光场。
var _pedestal: ColorRect
## 到账和选中颜色仅写入本页的展品材质实例。
var _surface: ShaderMaterial
## 光场与展品分别渲染，亮斑不会越过透明轮廓。
var _light: ShaderMaterial
## 当前角色或道具的染光色。
var _accent := Chrome.GOLD
## 当前货品的单次揭幕补间，快速换货时收回。
var _reveal_motion: Tween
## 一次成交回响，连续成交时从台面中心重播。
var _receipt_motion: Tween
## 可选渲染关闭时只显示静止道具。
var _reduced := false

## 构建台面光场，再将展品和缺图占位放在光场前方。
func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pedestal = ColorRect.new()
	_pedestal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_light = ShaderMaterial.new()
	_light.shader = PEDESTAL_SHADER
	_light.set_shader_parameter(&"stage_size", BOUNDS.size)
	_light.set_shader_parameter(&"item_center", ART_BOUNDS.get_center())
	_light.set_shader_parameter(&"pedestal", PEDESTAL_CENTER)
	_pedestal.material = _light
	Chrome.place(self, _pedestal, Rect2(Vector2.ZERO, BOUNDS.size))
	_pedestal.hide()
	_art = TextureRect.new()
	_art.name = "SelectedOfferArt"
	_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_art.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_surface = ShaderMaterial.new()
	_surface.shader = EXHIBIT_SHADER
	_art.material = _surface
	Chrome.place(self, _art, ART_BOUNDS)
	_fallback = Control.new()
	_fallback.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fallback.draw.connect(_draw_fallback)
	Chrome.place(self, _fallback, ART_BOUNDS)
	_fallback.hide()

## 显示 [param texture] 和原画色 [param tint]，用 [param accent] 染光；[param animate] 只触发材质揭幕。
func present(texture: Texture2D, tint: Color, accent: Color, animate: bool) -> void:
	_clear_motion()
	_accent = accent
	_art.texture = texture
	_art.modulate = tint
	_fallback.visible = texture == null
	_fallback.queue_redraw()
	_pedestal.visible = not _reduced
	_light.set_shader_parameter(&"accent", accent)
	_surface.set_shader_parameter(&"accent", accent)
	if animate and not _reduced:
		_set_reveal(0.0)
		_reveal_motion = create_tween().set_ignore_time_scale(true)
		_reveal_motion.tween_method(_set_reveal, 0.0, 1.0, 0.67).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)

## 播放已入账的暖金回响，重拍时沿用同一台面和现有货品。
func celebrate() -> void:
	if _reduced:
		return
	if _receipt_motion != null and _receipt_motion.is_valid():
		_receipt_motion.kill()
	_set_receipt(0.0)
	_receipt_motion = create_tween().set_ignore_time_scale(true)
	_receipt_motion.tween_method(_set_receipt, 0.0, 1.0, 0.76).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)

## [param reduced] 只切换可选材质；开关变更时直接交付当前货品的完整画面。
func set_reduced(reduced: bool) -> void:
	_reduced = reduced
	_clear_motion()
	_pedestal.visible = not reduced and (_art.texture != null or _fallback.visible)
	_art.material = null if reduced else _surface

## 快速换货和显示设置切换都先清除上一轮局部过渡。
func _clear_motion() -> void:
	for motion: Tween in [_reveal_motion, _receipt_motion]: # 两个补间都属于展台本身。
		if motion != null and motion.is_valid():
			motion.kill()
	_set_reveal(1.0)
	_set_receipt(1.0)

## [param progress] 从零到一同步展品显影与台面冷光涟漪。
func _set_reveal(progress: float) -> void:
	_surface.set_shader_parameter(&"reveal", progress)
	_light.set_shader_parameter(&"reveal", progress)
	if _fallback.visible:
		_fallback.modulate.a = smoothstep(0.06, 0.82, progress)

## [param progress] 从零到一同步成交时的原画暖光与台面回响。
func _set_receipt(progress: float) -> void:
	_surface.set_shader_parameter(&"receipt", progress)
	_light.set_shader_parameter(&"receipt", progress)

## 缺图占位使用晶石图形，与积分塔徽区分。
func _draw_fallback() -> void:
	Chrome.icon(_fallback, &"crystal", _fallback.size * 0.5 - Vector2(42, 42), 84, _accent)
