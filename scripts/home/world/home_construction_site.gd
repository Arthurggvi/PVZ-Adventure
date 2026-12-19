## 按扩建模块真实位置绘制测绘与施工，独立于房间模型和交互。
extends Node3D
class_name HomeConstructionSite

## 地坪测绘、布旗及完工光纹共用的 GL 材质。
const SITE_SHADER = preload("res://shaders/home/construction_site.gdshader")
## 横梁和工作台支撑使用有旧蜡光泽的木料色。
const TIMBER := Color("#c58e53")
## 刚切开的浅木用于立柱、板面和测绘桩头。
const CUT_WOOD := Color("#e6ba7d")
## 暗绿压带、灯架、托脚和连接件。
const IRON := Color("#455452")
## 未开工时淡灰绿的规划标杆。
const STAKE := Color("#9ba99a")
## 单面四边形的两组三角形，按 Godot 顺时针绕序排列。
const QUAD := [Vector2(-1,-1), Vector2(-1,1), Vector2(1,1),
		Vector2(-1,-1), Vector2(1,1), Vector2(1,-1)]

## 当前地块身份。相同地块和阶段的刷新沿用已有网格。
var _room: StringName
## 当前地块是否进入实际施工。
var _running := false
## 进场、收场与图层显隐所共享的实际透明度。
var _opacity := 0.0
## 上一次显隐请求的目标值，重复请求沿用已有动画。
var _fade_goal := 0.0
## 当前工地进场或收场的短缓动。
var _fade: Tween
## 实际 24 小时进度仅驱动画面中框架的施工高度。
var _progress_motion: Tween
## 用于整组显隐与搬移的预览、施工根节点。
var _site: Node3D
## 以米制网格显示测绘图和施工粉线的平面。
var _survey: MeshInstance3D
## 框架以外的固定材料，在每个地块只提交一个表面。
var _props: MeshInstance3D
## 随进度提升的立柱和脚手架。
var _framing: MeshInstance3D
## 施工中由材质顶点变形的布旗。
var _flag: MeshInstance3D
## 同批所有实体木石使用顶点色和同一材质。
var _finish: StandardMaterial3D
## 完工光纹独立于工地显隐，方便房间同帧交接实体模型。
var _ripple: MeshInstance3D
## 控制光纹展开速度与寿命的短缓动。
var _celebration: Tween

## 初始化绘制槽位。各地块的实际网格在首次展示时生成。
func _ready() -> void:
	_site = Node3D.new()
	_site.name = &"Worksite"
	add_child(_site)
	var sheet := PlaneMesh.new() # 以单位正方形复用于所有房间。
	sheet.size = Vector2.ONE
	_survey = _instance(_site, &"Survey", _ink(0))
	_survey.mesh = sheet
	_finish = StandardMaterial3D.new()
	_finish.vertex_color_use_as_albedo = true
	_finish.vertex_color_is_srgb = true
	_finish.roughness = .86
	_finish.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	_props = _instance(_site, &"Materials", _finish)
	_framing = _instance(_site, &"Framing", _finish)
	_flag = _instance(_site, &"Pennant", _ink(1))
	_flag.mesh = _cloth()
	_flag.extra_cull_margin = .09
	_ripple = _instance(self, &"Completion", _ink(2))
	_ripple.mesh = sheet
	_ripple.hide()
	_set_opacity(0.0)

## 在 [param room] 的实际占地展示测绘或 [param running] 施工。
## [param progress] 是 0 至 1 的实时时长比例；[param immediate] 用于首帧或同帧交接。
func present(room: StringName, running: bool, progress: float = 0.0, immediate := false) -> void:
	var bounds := HomeStarterLayout.footprint(room) # 不能把预览面积偏移至独立展台。
	if room == HomeStarterLayout.LIVING_ID or not bounds.has_area():
		hide_site(immediate)
		return
	if room != _room or running != _running:
		if _fade != null:
			_fade.kill()
		_set_opacity(0.0)
		_room = room
		_running = running
		_build_site(bounds)
		_set_progress(progress, true)
	else:
		_set_progress(progress, immediate)
	_fade_to(1.0, immediate)

## 收起地块预览或施工。[param immediate] 为真时当帧收起。
func hide_site(immediate := false) -> void:
	_fade_to(0.0, immediate)

## 将实体框架平缓更新到 [param value] 对应的施工时长比例。
## 进度仅影响展示，不决定房间完成状态。
func set_progress(value: float) -> void:
	_set_progress(value, false)

## 在 [param room] 的已完工地坪短暂展开金色光纹。
func celebrate(room: StringName) -> void:
	var bounds := HomeStarterLayout.footprint(room) # 完工光纹采用和测绘相同的米制面积。
	if not bounds.has_area():
		return
	if _celebration != null:
		_celebration.kill()
	_ripple.position = _floor_center(room, bounds) + Vector3.UP * .027
	_ripple.scale = Vector3(bounds.size.x, 1.0, bounds.size.y)
	(_ripple.material_override as ShaderMaterial).set_shader_parameter("area", bounds.size)
	_set_ripple(0.0)
	_ripple.show()
	_celebration = create_tween()
	_celebration.tween_method(_set_ripple, 0.0, 1.0, 1.02)
	_celebration.tween_callback(_ripple.hide)

## 按 [param bounds] 的局部尺寸重建当前阶段，音效、灯光与碰撞均由其他系统管理。
func _build_site(bounds: Rect2) -> void:
	var dimensions := bounds.size # 在地块中心生成模型后一次定位。
	var upper := _room == &"attic" # 阁楼用二层地坪及转台标高。
	_site.position = _floor_center(_room, bounds)
	_survey.position.y = -.003 if _running else .019
	_survey.scale = Vector3(dimensions.x, 1.0, dimensions.y)
	var finish := _survey.material_override as ShaderMaterial # 施工墨线和测绘图纸的线位一致。
	finish.set_shader_parameter("area", dimensions)
	finish.set_shader_parameter("running", _running)
	var opening := HomeStarterLayout.ATTIC_STAIR_CLEARANCE # 阁楼标出楼梯出口所占的净空。
	var center := opening.get_center() # 阁楼平面原点和局部地坪中心重合。
	finish.set_shader_parameter("landing", Vector4(center.x, center.y, opening.size.x, opening.size.y)
			if upper else Vector4.ZERO)
	_flag.visible = _running
	_framing.visible = _running
	if _running:
		_build_worksite(dimensions, upper)
	else:
		_framing.mesh = null
		_build_preview(dimensions)

## [param bounds] 的平面中心位于 [param room] 对应的完成面上。
static func _floor_center(room: StringName, bounds: Rect2) -> Vector3:
	var center := bounds.get_center() # 权威平面坐标的 XY 对应世界 XZ。
	var floor_y := HomeStarterLayout.ATTIC_LANDING.y if room == &"attic" else 0.0 # 完成地坪标高，单位米。
	return Vector3(center.x, floor_y, center.y)

## 将施工框架更新到 [param value]，在 [param immediate] 或未显示时直接更新。
func _set_progress(value: float, immediate: bool) -> void:
	if not _running or not is_finite(value):
		return
	var height_scale := lerpf(.68, 1.0, clampf(value, 0.0, 1.0)) # 已立的框架从板边原点渐进增高。
	if not immediate and absf(height_scale - _framing.scale.y) < .0004:
		return
	if _progress_motion != null:
		_progress_motion.kill()
	if immediate or not _site.visible:
		_framing.scale.y = height_scale
		return
	_progress_motion = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_progress_motion.tween_property(_framing, "scale:y", height_scale, .45)

## 以短缓动趋向 [param destination]。只有 [param immediate] 要求同步改变。
func _fade_to(destination: float, immediate: bool) -> void:
	if not immediate and _fade_goal == destination and _fade != null and _fade.is_running():
		return
	if _fade != null:
		_fade.kill()
	_fade_goal = destination
	if immediate or is_equal_approx(_opacity, destination):
		_set_opacity(destination)
		return
	_fade = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_fade.tween_method(_set_opacity, _opacity, destination, .28 if destination > 0.0 else .20)

## 将 [param value] 同步到地面和物件，稳定后恢复实体材质的深度写入。
func _set_opacity(value: float) -> void:
	_opacity = value
	_site.visible = value > .001
	(_survey.material_override as ShaderMaterial).set_shader_parameter("strength", value)
	(_flag.material_override as ShaderMaterial).set_shader_parameter("strength", value)
	_finish.transparency = (BaseMaterial3D.TRANSPARENCY_DISABLED if value >= 1.0
			else BaseMaterial3D.TRANSPARENCY_ALPHA)
	_finish.albedo_color = Color(1.0, 1.0, 1.0, value)
	if not _site.visible and _progress_motion != null:
		_progress_motion.kill()

## 在 [param phase] 从 0 走到 1 的过程中释放并淡去地坪光纹。
func _set_ripple(phase: float) -> void:
	var finish := _ripple.material_override as ShaderMaterial # 独立于施工面的透明度。
	finish.set_shader_parameter("ring_phase", 1.0 - pow(1.0 - phase, 2.0))
	finish.set_shader_parameter("strength", smoothstep(0.0, .14, phase) * (1.0 - smoothstep(.19, 1.0, phase)))

## 为 [param dimensions] 的地块绘制定位桩与接缝门洞的样线。
func _build_preview(dimensions: Vector2) -> void:
	var model := _surface() # 把所有静态标杆合并成单一表面。
	for x: float in [-dimensions.x*.5 + .10, dimensions.x*.5 - .10]: # 两侧的标杆均在真实边界内。
		for z: float in [-dimensions.y*.5 + .10, dimensions.y*.5 - .10]: # 保留视觉上的前后层次。
			_box(model, Vector3(x, .125, z), Vector3(.039, .25, .039), STAKE)
			_box(model, Vector3(x, .238, z), Vector3(.044, .041, .044), CUT_WOOD)
	if HomeStarterLayout.EXTENSIONS.has(_room):
		var slot: Dictionary = HomeStarterLayout.EXTENSIONS[_room] # 与客厅相接的规划门洞。
		var outward: Vector3 = slot.outward # 指向扩建地块内侧。
		var doorway: Vector3 = slot.point - _site.position + outward * .095 # 略退入地块内，避免与客厅填墙重合。
		var tangent := Vector3(-outward.z, 0.0, outward.x) # 门洞宽度轴。
		var side := tangent * .53 # 接近实际通行宽度。
		for endpoint: Vector3 in [doorway - side, doorway + side]: # 稀疏竖杆只描出规划门框。
			_box(model, endpoint + Vector3.UP*.52, Vector3(.041, 1.04, .041), STAKE)
			_box(model, endpoint + Vector3.UP*.065, Vector3(.13, .080, .13), IRON)
		_beam(model, doorway - side + Vector3.UP*1.06, doorway + side + Vector3.UP*1.06, .044, .040, STAKE)
	_props.mesh = model.commit()

## 用 [param dimensions] 生成灰泥基础和未闭合的木骨架，[param upper] 加深阁楼临时楼板。
func _build_worksite(dimensions: Vector2, upper: bool) -> void:
	var props := _surface() # 独立于木骨架高度的底板、设备与材料。
	var structure := _surface() # 格栅整体留在一张木材表面上。
	var left := -dimensions.x*.5 + .14 # 梁的中心距占地左边，单位米。
	var right := -left # 右侧设置短回折支架。
	var back := -dimensions.y*.5 + .14 # 主要结构集中到背向入口的一侧。
	var base_depth := .36 if upper else .043 # 高层展示底板接近较低的背景承台。
	var base_y := -.268 if upper else -.151 # 深木色外露的楼板侧面中心。
	_box(props, Vector3(0, base_y, 0), Vector3(dimensions.x-.07, base_depth, dimensions.y-.07),
			Color("#625f52"))
	_box(props, Vector3(0, -.072, 0), Vector3(dimensions.x-.14, .128, dimensions.y-.14),
			Color("#b3a087"))
	_box(props, Vector3(0, .027, back), Vector3(right-left+.09, .075, .13), TIMBER)
	var return_length := minf(1.28, dimensions.y * .33) # 浴室也可在地块内保留施工进出空间。
	_box(props, Vector3(right, .027, back + return_length*.5),
			Vector3(.13, .075, return_length), TIMBER)
	var studs := clampi(roundi(dimensions.x / .78), 3, 8) # 按尺幅增加间隔匀称的立柱。
	for index in range(studs): # 木骨架沿后沿开放，朝室内的方向保持通透。
		var x := lerpf(left, right, float(index) / float(studs - 1)) # 立柱沿后沿均布。
		_box(structure, Vector3(x, .705, back), Vector3(.095, 1.38, .088), CUT_WOOD)
		_box(props, Vector3(x, .085, back + .047), Vector3(.111, .14, .029), IRON)
	_box(structure, Vector3(0, 1.40, back), Vector3(right-left+.10, .09, .12), TIMBER)
	var end := back + return_length # 折返处的顶梁用一根斜撑稳定。
	_box(structure, Vector3(right, .705, end), Vector3(.095, 1.38, .088), CUT_WOOD)
	_box(structure, Vector3(right, 1.40, (back+end)*.5), Vector3(.10, .09, return_length+.095), TIMBER)
	_beam(structure, Vector3(right-.061, .19, end), Vector3(right-.061, 1.31, back), .043, .105, TIMBER)
	_beam(structure, Vector3(left, .24, back+.067), Vector3(lerpf(left,right,.38), 1.28, back+.067),
			.045, .089, TIMBER)
	var lumber := Vector3(left*.60, 0.0, dimensions.y*.21) # 垛料靠近旗杆的一侧供取用。
	var bench := Vector3(right*.48, 0.0, dimensions.y*.045) # 工作台与材料出入口保持空隙。
	_stack(props, lumber)
	_sawhorse(props, bench)
	(_survey.material_override as ShaderMaterial).set_shader_parameter("contact_points",
			Vector4(lumber.x, lumber.z, bench.x, bench.z))
	var pennant := Vector3(left + .085, 0.0, dimensions.y*.5-.28) # 旗杆独立于框架，在近侧标记开工地块。
	_box(props, pennant + Vector3.UP*.083, Vector3(.18, .18, .18), IRON)
	_box(props, pennant + Vector3.UP*.76, Vector3(.040, 1.48, .040), TIMBER)
	_box(props, pennant + Vector3.UP*1.49, Vector3(.055, .054, .055), CUT_WOOD)
	_flag.position = pennant + Vector3(.016, 1.45, .022)
	_props.mesh = props.commit()
	_framing.mesh = structure.commit()

## 在 [param at] 用 [param surface] 批绘放在矮木托上的待装木料。
static func _stack(surface: SurfaceTool, at: Vector3) -> void:
	for x: float in [-.28, .28]: # 两根垫木让厚木板靠近地面但保留切向缝隙。
		_box(surface, at + Vector3(x, .029, 0), Vector3(.074, .066, .49), TIMBER)
	for row in range(3): # 每排板都露出木材断面。
		var z := float(row - 1) * .145 # 板间 0.015 米的窄缝。
		_box(surface, at + Vector3(0, .087, z), Vector3(.83, .062, .13), CUT_WOOD)
		_box(surface, at + Vector3(.015, .149, z-.012), Vector3(.89, .062, .13), TIMBER.lerp(CUT_WOOD, .56))
	for x: float in [-.28, .29]: # 橄榄色捆扎带紧贴木料顶面。
		_box(surface, at + Vector3(x, .184, -.012), Vector3(.037, .011, .424), IRON)

## 在 [param at] 用 [param surface] 批绘 A 形工作台和一盏方形工地灯。
static func _sawhorse(surface: SurfaceTool, at: Vector3) -> void:
	for x: float in [-.32, .32]: # 两个 A 形架分别支撑长板的两端。
		for z: float in [-.24, .24]: # 支腿在地面外张。
			_beam(surface, at + Vector3(x, .037, z), at + Vector3(x, .50, z*.33), .073, .079, TIMBER)
		_box(surface, at + Vector3(x, .257, 0), Vector3(.056, .047, .39), TIMBER)
	_box(surface, at + Vector3(0, .508, 0), Vector3(.88, .081, .43), CUT_WOOD)
	_box(surface, at + Vector3(-.13, .564, .024), Vector3(.38, .028, .21), Color("#d3d1ab"))
	var lamp := at + Vector3(.25, .55, -.073) # 暖玻璃与深绿的灯架分开着色。
	_box(surface, lamp + Vector3.UP*.037, Vector3(.15, .072, .15), IRON)
	_box(surface, lamp + Vector3.UP*.128, Vector3(.112, .125, .112), Color("#e4a64c"))
	_box(surface, lamp + Vector3.UP*.209, Vector3(.155, .041, .155), IRON)
	_beam(surface, lamp + Vector3(-.044,.224,0), lamp + Vector3(-.037,.277,0), .025, .026, IRON)
	_beam(surface, lamp + Vector3(.044,.224,0), lamp + Vector3(.037,.277,0), .025, .026, IRON)
	_box(surface, lamp + Vector3.UP*.278, Vector3(.091, .022, .024), IRON)

## 返回用于同一类实体的三角形表面。
static func _surface() -> SurfaceTool:
	var surface := SurfaceTool.new() # 每类配件只提交一次表面。
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	return surface

## 向 [param surface] 写入 [param center]、[param size] 和 [param orientation] 定义的方料。
## [param tint] 是参考材质色，端面和阴面稍暗以便观察结构。
static func _box(surface: SurfaceTool, center: Vector3, size: Vector3, tint: Color,
		orientation := Basis.IDENTITY) -> void:
	var half := size * .5 # 棱面到方料中心的各轴距离。
	for normal: Vector3 in [Vector3.UP, Vector3.DOWN, Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]: # 逐一写入六面。
		var axis_u := Vector3.BACK if absf(normal.x) > .5 else Vector3.RIGHT # 每面的切向轴与法线垂直。
		var axis_v := normal.cross(axis_u) # 顺时针绕序以这两根轴为基。
		var face := center + orientation * (normal * half) # 局部面中心转换到地块坐标。
		var u := orientation * (axis_u * half) # 横向半边。
		var v := orientation * (axis_v * half) # 纵向半边。
		var world_normal := orientation * normal # 用于场景主光。
		var shade := .10 - .08 * world_normal.y + .04 * world_normal.x # 辅助区分木料的顶边和切面。
		for corner: Vector2 in QUAD: # 两个不共享属性的平面三角形。
			surface.set_normal(world_normal)
			surface.set_color(tint.darkened(shade))
			surface.add_vertex(face + u*corner.x + v*corner.y)

## 把 [param start] 到 [param end] 之间的连接料加入 [param surface]。
## [param width] 与 [param height] 为截面的两边，[param tint] 为材质色。
static func _beam(surface: SurfaceTool, start: Vector3, end: Vector3, width: float,
		height: float, tint: Color) -> void:
	var span := end - start # 沿方料长度的世界向量。
	var upwards := Vector3.RIGHT if absf(span.normalized().y) > .98 else Vector3.UP # 直料避免与参考轴共线。
	_box(surface, (start + end)*.5, Vector3(width, height, span.length()), tint, Basis.looking_at(span, upwards))

## 创建 [param layer] 对应的测绘、旗帜或完工光纹材质。
static func _ink(layer: int) -> ShaderMaterial:
	var finish := ShaderMaterial.new() # 不同图层共用着色器，分别保存透明度和局部尺幅。
	finish.shader = SITE_SHADER
	finish.render_priority = 1
	finish.set_shader_parameter("layer", layer)
	return finish

## 在 [param host] 下创建 [param label] 的纯绘制实例并应用 [param finish]。
static func _instance(host: Node3D, label: StringName, finish: Material) -> MeshInstance3D:
	var instance := MeshInstance3D.new() # 所有施工件仅响应现有场景照明，不加入选取和碰撞。
	instance.name = label
	instance.material_override = finish
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	host.add_child(instance)
	return instance

## 布旗以分段平面满足顶点风动，靠旗杆的左边保持固定。
static func _cloth() -> ArrayMesh:
	var surface := _surface() # 每小段的横向 UV 保持连续。
	for section in range(12): # 布纹用十二个分段表现平顺的折面。
		for corner: Vector2 in QUAD: # 四角继承整个旗面的连续 UV。
			var uv := Vector2((float(section) + (corner.x+1.0)*.5)/12.0, (corner.y+1.0)*.5) # 左端为系边，Y 向下。
			surface.set_uv(uv)
			surface.add_vertex(Vector3(uv.x*.55, -uv.y*.28, 0.0))
	return surface.commit()
