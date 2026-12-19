## 云海与天窗。用一次性噪声体切片和小视口计算真实的三维透射；仅在时间领主到场后运行。
extends RefCounted

## 井壁和舞台的共用时钟。
const Tower := preload("res://scripts/adventure/clock_tower/tower.gd")
## 当前战斗实例。
var tower: Tower
## 弱透视云体可以低于主画面分辨率计算。
var buffer := SubViewport.new()
## 体密度随井筒运动变化。
var vapour := ShaderMaterial.new()
## 月食的中心，恢复读档时仍有初始光心。
var source := Vector2(.47,.216)
## 上一帧所取的光路时间，变速时也不会改变滤波速度。
var at := .0

## [param hall] 自己持有体积视口；云海只能出现于该座塔。
func _init(hall: Tower) -> void:
	tower = hall
	buffer.name = "Incense"
	buffer.size = Vector2i(672,378)
	buffer.disable_3d = true
	buffer.transparent_bg = true
	buffer.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	tower.add_child(buffer)
	var portal := ColorRect.new() # 一次曝光覆盖天井，游戏输入仍交给原有画布。
	portal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	portal.size = Vector2(buffer.size)
	buffer.add_child(portal)
	vapour.shader = preload("res://shaders/adventure/clock_tower/incense.gdshader")
	var wax := preload("res://scripts/adventure/clock_tower/eternity/rig.gd").BANK # 只读三维场切片。
	var cloud := Image.create_from_data(256,256,false,Image.FORMAT_RG8,wax.get_meta(&"density")) # 交织的两层体素。
	vapour.set_shader_parameter("slice",ImageTexture.create_from_image(cloud))
	portal.material = vapour
	tower.output.set_shader_parameter("mist",buffer.get_texture())

## [param time] 是降临后的秒数，[param lift] 蓄积的能量，[param vent] 为飞离承台的比率，
## [param fade] 在终幕收回多余辉光。
func light(time: float,lift: float,vent: float,fade := .0) -> void:
	var body := tower.cathedral # 取得月食实体而非假设其位于窗口正中。
	var camera := tower.far_camera # 保持和钟楼井壁同一镜头的漂移。
	var fall := body.weather.z # 坠落时前景保留几缕白灰，露出井壁急速上升。
	var axis := body.rose if fall<.66 else body.eye # 两次食相的过渡留有余光。
	if not camera.is_position_behind(axis.global_position):
		var place := camera.unproject_position(axis.global_position)/camera.get_viewport().get_visible_rect().size # 前后两台视口取同一比例。
		if place.is_finite():
			source = source.lerp(place.clamp(Vector2(.29,.043),Vector2(.7,.618)),1.-exp(-10.26*maxf(.0,time-at)))
	at = time
	var amount := smoothstep(.0,1.05,time)*(1.-fade) # 一拍即升起，之后将远处机房推入云后。
	var optic := Vector4(source.x,source.y,amount,fall) # 云层和机台响应同一束光。
	vapour.set_shader_parameter("optic",optic)
	vapour.set_shader_parameter("motion",Vector4(time,lift,body.weather.w,vent))
	tower.output.set_shader_parameter("heavens",optic)
	tower.output.set_shader_parameter("summons",Vector4(time,lift,body.weather.w,vent))

## 解除视口纹理引用，防止跨场景保留。
func clear() -> void:
	if is_instance_valid(tower):
		tower.output.set_shader_parameter("heavens",Vector4(source.x,source.y,.0,.0))
		tower.output.set_shader_parameter("mist",null)
	if is_instance_valid(buffer):
		buffer.queue_free()
