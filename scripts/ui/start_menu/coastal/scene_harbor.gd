## 水面、船旗、固定前景的原绘制和参数所有权。可与不相交的陆地风共用合成视口。
extends RefCounted

## 同一母图坐标下的视口和绘制工厂。
const Layout := preload("res://scripts/ui/start_menu/coastal/render_layout.gd")

## 船、旗的最大允许位移与采样边缘在内。
const BOAT_DRAW_RECT := Rect2(1416.0, 150.0, 256.0, 315.0)
## 固定前景的 alpha 包络及双线性边缘。
const DOCK_DRAW_RECT := Rect2(1408.0, 350.0, 210.0, 130.0)

## 海面补图、亮纹、接触波纹的材质。
var material: ShaderMaterial
## 船和码头的材质；三层独立消费港口引导。
var _boat_material: ShaderMaterial
## 固定前景总在船体之后。
var _dock_material: ShaderMaterial
## 三项绘制分别保有自己的混合模式。
var _base: Sprite2D
## 船与码头节点，停用港口动效时由静态画面取代。
var _boat: TextureRect
## 固定码头节点。
var _dock: TextureRect
## 港口动画与三项静态引导分别启停。
var motion_enabled := false
## 当前三项材质共享的引导权重。
var guide_strength := 0.0

## [param host] 为资源宿主，[param folder] 为贴图根，[param view] 负责最终绘制。
## [param source] 是取光输入，[param bounds] 是海面包络，[param harbor_mask] 为公共引导蒙版。
func configure(host: Node, folder: String, view: SubViewport, source: Texture2D,
		bounds: Rect2, harbor_mask: Texture2D) -> void:
	material = _make_material(host, folder, view.size, "harbor", ["clean_light_uv", "boat_premult"], harbor_mask)
	host.assets.bind_region(material,"clean_color",folder.path_join("assets/clean_plate.png"))
	host.assets.bind_region(material,"masks",folder.path_join("assets/harbor_masks.png"))
	_base = Layout.region(view, source, bounds, material)
	_boat = Layout.artwork(view, source, BOAT_DRAW_RECT)
	_boat_material = _make_material(host, folder, view.size, "harbor_boat",
		["boat_premult", "boat_light_uv"], harbor_mask, BOAT_DRAW_RECT)
	_boat.material = _boat_material
	host.wind_controller.bind_flag(host, folder, _boat_material)
	_dock = Layout.artwork(view, source, DOCK_DRAW_RECT)
	_dock_material = _make_material(host, folder, view.size, "harbor_dock",
		["fixed_premult", "fixed_light_uv"], harbor_mask, DOCK_DRAW_RECT)
	_dock.material = _dock_material

## [param host] 提供贴图，[param folder] 为数据根，[param size] 是原画尺寸。
## [param shader_name] 和 [param fields] 指定本层输入，[param mask] 为引导，[param bounds] 把局部 UV 映回原画。
func _make_material(host: Node, folder: String, size: Vector2i, shader_name: String,
		fields: Array[String], mask: Texture2D, bounds := Rect2()) -> ShaderMaterial:
	var result := ShaderMaterial.new() # 各材质独占其相位/引导参数。
	result.shader = load("res://shaders/ui/main_menu/" + shader_name + ".gdshader")
	result.set_shader_parameter("canvas_pixels", Vector2(size))
	result.set_shader_parameter("master_color", host.texture_file(folder.path_join("master_original.png")))
	if mask != null:
		result.set_shader_parameter("entry_guide_mask", mask)
	for field: String in fields: # 和 shader 声明一致的浮点技术场。
		host.assets.bind_region(result,field,folder.path_join("assets/" + field + ".rgba32f"))
	if bounds.has_area():
		var origin_uv := bounds.position / Vector2(size) # 局部四边形起点。
		var size_uv := bounds.size / Vector2(size) # 局部四边形跨度。
		result.set_shader_parameter("region_uv", Vector4(origin_uv.x, origin_uv.y, size_uv.x, size_uv.y))
	return result

## [param source] 是三项共享的受光参考；仅在上游路由切换时换绑定。
func set_source(source: Texture2D) -> void:
	_base.texture = source
	_boat.texture = source
	_dock.texture = source

## 将水面、船和固定码头一并平移 [param offset] 个输出纹素，保留母图 UV、覆盖关系与混合次序。
func set_output_offset(offset: Vector2i) -> void:
	_base.position = _base.region_rect.position + Vector2(offset)
	_boat.position = BOAT_DRAW_RECT.position + Vector2(offset)
	_dock.position = DOCK_DRAW_RECT.position + Vector2(offset)

## [param motion] 是原有港口配置，所有输入共用船体变换。
func apply_motion(motion: Dictionary) -> void:
	var boat_values := { # 海面接触亮边与船体相位一致。
		"boat_enabled": motion.boat.enabled, "pivot": Vector2(motion.boat.pivot[0], motion.boat.pivot[1]),
		"heave_px": motion.boat.heave_px, "sway_px": motion.boat.sway_px,
		"roll_radians": deg_to_rad(motion.boat.roll_degrees), "phase_offset": motion.boat.phase_offset,
	}
	for key: String in boat_values: # 按已验证的最大位移提交两张材质。
		material.set_shader_parameter(key, boat_values[key])
		_boat_material.set_shader_parameter(key, boat_values[key])
	var water_values := { # 海面专用，独立于船和水的相位。
		"water_enabled": motion.water.enabled, "contact_enabled": motion.contact.enabled,
		"water_displacement_px": motion.water.displacement_px, "water_glint": motion.water.glint_strength,
		"wave_lengths": Vector2(motion.water.wave_lengths[0], motion.water.wave_lengths[1]),
		"contact_width": motion.contact.width_px, "contact_strength": motion.contact.strength,
	}
	for key: String in water_values: # 湿岸补图与接触亮边共用水域蒙版。
		material.set_shader_parameter(key, water_values[key])

## [param enabled] 控制港口动画和补底；保留静态轮廓的引导。
func set_motion_enabled(enabled: bool) -> void:
	motion_enabled = enabled
	material.set_shader_parameter("motion_enabled", enabled)
	_boat.visible = enabled
	_dock.visible = enabled

## [param phase] 为船体周期进度，独立于水波与旗帜频率。
func set_phase(phase: float) -> void:
	material.set_shader_parameter("phase", phase)
	_boat_material.set_shader_parameter("phase", phase)

## [param strength] 为原画及活动部件共用的引导权重。
func set_guide(strength: float) -> void:
	guide_strength = strength
	for part: ShaderMaterial in [material, _boat_material, _dock_material]: # 海面、船、码头均响应。
		part.set_shader_parameter("entry_guide_strength", strength)
