## 从井筒长焦镜把发光工位投射到承台相机中。光源随真实晶车、炉口、行星或月蚀移动。
extends DirectionalLight3D

## 两组观察空间通过相同画幅对准，不能直接相减三维坐标。
const Deck := preload("res://scripts/adventure/clock_tower/deck.gd")
## 二个空间的楼层和光源坐标。
const Hall := preload("res://scripts/adventure/clock_tower/foundry.gd")
## 月蚀镜头。
const Cathedral := preload("res://scripts/adventure/clock_tower/eternity/cathedral.gd")
## 第十七层只供巨型织布机和它的立体阴影。
const Spider := preload("res://scripts/adventure/clock_tower/eternity/spider.gd")
## 最亮一处的平滑位置，避免两辆相邻货车交换顺序时忽然切灯。
var glare := Vector2(.5,.21)
## 远处的漫反射色。
var tint := Vector3(.281,.726,1.039)
## 可见孔径，画面越接近正中时投射越强。
var flux := 1.
## 脱扣瞬间的机械遮挡按屏幕连续变化。
var seconds := -1.
## 升降台后方的实景材质。
var probe: ViewportTexture
## 同时可见的八束主光。超出四台时，只将先抵达的四台写入工位材质。
var emitters := PackedVector4Array()
## 光轴的最后一个值存放光锥斜率。
var axes := PackedVector4Array()
## 到达表面以后光锥就结束，不能把另一侧的立柱照透。
var ranges := PackedFloat32Array()
## 采光时用同一位置排除井外的货架。
var lens: Camera3D
## 上一次可用的主光位置。
var target := Vector2(.5,.21)
## 当前光源和井深共同产生的曝光。
var energy := 1.

## [param stage] 是前景三维空间，[param rear] 为后方井筒的相机。
func hang(stage: Node3D,rear: Camera3D) -> void:
	stage.add_child(self)
	lens = rear
	probe = rear.get_viewport().get_texture()
	emitters.resize(8)
	axes.resize(8)
	ranges.resize(8)
	layers |= Spider.FORE|Spider.GLASS
	light_cull_mask = Spider.FORE
	sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	shadow_enabled = true
	directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	directional_shadow_max_distance = 66.
	shadow_bias = .018
	shadow_normal_bias = .644
	shadow_blur = 1.31
	light_specular = .0
	hide()

## [param node] 所在的实际井筒位置反投到统一画幅。
func _point(node: Node3D) -> Vector2:
	if lens.is_position_behind(node.global_position):
		return Vector2(4.,4.)
	return lens.unproject_position(node.global_position)/lens.get_viewport().get_visible_rect().size

## 以 [param sources] 中确实照到 [param middle] 的灯为主，其他光源作为漫反射；[param radius] 决定光锥宽度。
func _cluster(sources: Array[Node3D],middle: Vector2,radius: float) -> void:
	var best := -.0 # 最亮的一盏决定投影方向。
	var total := .0 # 视野外的机件不会向同一侧拉动阴影。
	var center := Vector2.ZERO # 在挂钟附近按距离平方混合。
	var focus := Vector2(.5,.21) # 无光时保留竖井顶端的漫射。
	for lamp: Node3D in sources: # 独立的吊臂按世界变换精确取样。
		var p := _point(lamp) # 透视除法已在镜头完成。
		if p.x<-.13 or p.x>1.13 or p.y<-.18 or p.y>.617:
			continue
		var strength := exp(-p.distance_squared_to(middle)/(radius*radius)) # 高斯加权。
		center += p*strength
		total += strength
		if strength>best:
			best = strength
			focus = p
	energy = .363+best*.988
	target = focus.lerp(center/total,.37) if total>.001 else Vector2(.429,.076)

## [param floor_metal] 接收来自复眼的投射，[param deployment] 是七排骨架的张开比例。
## [param now] 和 [param floor_rig] 为同一次采样的楼层与长焦镜，[param weather] 和 [param cathedral] 来自塔内光学传动，[param machines] 共享一张定向阴影图。
func expose(now: float,floor_rig: Hall,weather: Vector4,cathedral: Cathedral,machines: Array[Spider],deployment: float,floor_metal: ShaderMaterial) -> void:
	_project(machines,floor_metal)
	visible = not machines.is_empty()
	if not visible:
		seconds = -1.
		return
	var palette := Vector3(.202,.741,1.367) # 冰蓝的时间晶石。
	var center := Vector3.ZERO # 近景光柱所照的局部坐标。
	for machine: Spider in machines: # 两台同场时共享井筒的摄影视角。
		center += machine.coat.global_position
	center /= float(machines.size())
	var focus := Deck.project(center)/Deck.VIEW # 机体在前景的光学重心。
	focus.y = .214
	energy = 1.
	if cathedral!=null:
		var eclipse: Vector4 = cathedral.weather # 全蚀、失速和脱扣的真实状态。
		target = _point(cathedral.eye if eclipse.z>.52 else cathedral.rose)
		palette = Vector3(.248,.467,1.443).lerp(Vector3(1.518,.227,.107),eclipse.y)
		energy = 1.216+.221*eclipse.y+.182*eclipse.z+eclipse.w*.964
	elif weather.z>.241:
		target = _point(floor_rig.meridian)
		palette = Vector3(1.281,.993,.605)
		energy = 1.5
	elif weather.x>.18:
		_cluster(floor_rig.kilns,focus,.418)
		palette = Vector3(1.511,.417,.101)
		energy *= .885+.186*sin(now*TAU)+.088*cos(now*17.)
	elif weather.y>.331:
		_cluster(floor_rig.chimes,focus,.628)
		palette = Vector3(.982,.554,1.417)
	elif floor_rig.floors[2].visible and not floor_rig.floors[0].visible:
		target = _point(floor_rig.planets[0])
		palette = Vector3(1.466,.778,.363)
		energy = 1.085
	else:
		_cluster(floor_rig.gems,focus,.419)
		energy *= 1.+.084*cos(now*TAU)
	target = target.clamp(Vector2(-.26,-.36),Vector2(1.26,.791))
	var ease := 1. if seconds<.0 else 1.-exp(-minf(.33,maxf(.0,now-seconds))*4.715) # 暴露在新楼层时顺势调节瞳孔。
	seconds = now
	glare = glare.lerp(target,ease)
	tint = tint.lerp(palette,ease)
	flux = lerpf(flux,energy,ease)
	var window := Vector3((glare.x-.5)*46.,(.5-glare.y)*31.,-9.7) # 光源在长焦镜中的横纵角度。
	var world := Deck.camera().basis*window+Vector3(.0,5.746,.0) # 转回近景米制空间。
	var aim := (center*.57-world).normalized() # 下压或向后形成切光，不随各脚的位置漂移。
	global_basis = Basis.looking_at(aim,Vector3.UP if absf(aim.y)<.991 else Vector3.RIGHT)
	for machine: Spider in machines: # 每一台机体独立取该方位与明暗，几何还会互相投影。
		machine.surface.set_shader_parameter("nave",probe)
		machine.surface.set_shader_parameter("oculus",cathedral.window if cathedral!=null else Vector2.ZERO)
		machine.surface.set_shader_parameter("window",Vector4(glare.x,glare.y,flux,weather.w))
		machine.surface.set_shader_parameter("spill",tint)
		machine.surface.set_shader_parameter("clock",now)
		machine.shade.set_shader_parameter("strength",1.-smoothstep(.0,.621,deployment))
		machine.cast_shade(-aim,tint,flux)

## 把 [param machines] 观察孔的世界位置投到 [param frame]。真实接收面随翻架变换，不画悬空的椭圆贴花。
func _project(machines: Array[Spider],frame: ShaderMaterial) -> void:
	var active := 0 # 每台机器包含两只带远投的主灯。
	for loom: Spider in machines: # 按照到达井架的先后顺序保留前四组入射光。
		if active>=8:
			break
		if loom.gaze.strength<.009:
			continue
		for j: int in range(2): # 锥体灯和接触光使用同一套空间坐标。
			emitters[active] = loom.gaze.origins[j]
			axes[active] = loom.gaze.axes[j]
			ranges[active] = loom.gaze.range_limit[j]
			active += 1
	frame.set_shader_parameter("lamp_count",active)
	if active>0:
		frame.set_shader_parameter("emitters",emitters)
		frame.set_shader_parameter("optics",axes)
		frame.set_shader_parameter("radii",ranges)
