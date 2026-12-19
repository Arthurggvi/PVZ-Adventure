## 只在苍穹公爵临终传送完全消隐时出现的一次裂光。画层随战场退出，余尘在角色回收后继续沉降。
extends CanvasLayer

## 合成裂缝、扩散光与甲板余尘的单次材质。
const DEPARTURE_LIGHT := preload("res://shaders/adventure/wonderland/sky_duke_finale_departure_light.gdshader")
## 与临终磁暴共用的烟纹来源。
const CLOUDS := preload("res://scripts/bullet/a11/a11_explosion_v2_plume_material.tres")
## 从闪光到余尘透明的总秒数。
const LIFETIME := 1.08

## 原画消隐时的裂缝世界锚点，入树前由临终演出提交。
var seam_world: Vector2
## 只供当次离场使用的曝光与光心参数。
var _light: ShaderMaterial
## 结束时仍可自行走完的离场时钟，单位为秒。
var _age := 0.0


## 覆盖战场近景与末轮爆点，留在 HUD 和奖杯图层下面。
func _ready() -> void:
	name = &"SkyDukeFinaleDepartureFlash"
	layer = 3
	process_mode = Node.PROCESS_MODE_ALWAYS
	_light = ShaderMaterial.new()
	_light.shader = DEPARTURE_LIGHT
	_light.set_shader_parameter(&"cloud_grain", CLOUDS.get_shader_parameter(&"noise_field"))
	var overlay := ColorRect.new() # 一张光幕处理全场，点击穿过它交给关卡。
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.material = _light
	add_child(overlay)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_present()


## [param delta] 推进裂光和余尘。奖杯接管战斗时仍能自然收尾。
func _process(delta: float) -> void:
	_age += delta
	if _age >= LIFETIME:
		queue_free()
		return
	_present()


## 每帧重新投影原画裂缝，让残光在末轮震屏期间仍和甲板对齐。
func _present() -> void:
	var viewport: Viewport = get_viewport() # 战场主视口，包含末轮镜头偏移。
	var view: Rect2 = viewport.get_visible_rect() # 换算到光幕的实际画幅。
	var to_screen: Transform2D = viewport.get_global_canvas_transform() * viewport.get_canvas_transform() # 世界原点随镜头变化。
	var seam_uv: Vector2 = (to_screen * seam_world - view.position) / view.size.max(Vector2.ONE) # 裂光在光幕上的归一化落点。
	_light.set_shader_parameter(&"seam_uv", seam_uv)
	_light.set_shader_parameter(&"age", _age)
