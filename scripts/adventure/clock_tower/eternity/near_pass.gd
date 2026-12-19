## 临镜扑击的遮挡。复用投梭机构与机台的三维空间，不复制任何机械或角色。
extends Sprite2D

## 三维遮挡的活跃层和入场行程。
const Spider := preload("res://scripts/adventure/clock_tower/eternity/spider.gd")
## 只在扑击的数拍里更新一次合成。
var view: SubViewport
## 与机台共用同一焦距和观察位置。
var eye: Camera3D
## 活动机台，画面只读取其可见部分。
var source: SubViewport
## 同一组投影在两台织布机同时扑下时仍只更新一次。
var exposure := ShaderMaterial.new()

## 镜前动作只暂时收起左下角的小铭牌，保留输入。
var cover := .0
## 足尖碰到玻璃时留下贴合的接触晕，抬足时消失。
var marks := PackedVector4Array()
## 六翼在独立可见层，只有从相机和棋盘之间越过时才出现在战斗实体上方。
const CELESTIAL := 1<<18
## 飞羽的相对速度（像素）、近景覆盖率和瞳心的反照度。
var plunge := Vector4.ZERO
## 掠过镜头期间只有近景视口绘制六翼。退回天井或中断时再把可见位还给甲板。
var separated := false

## [param platform] 为校时台，调用时机是首次扑向玩家的那一拍。
func focus(platform: Node3D) -> void:
	z_index = 2100
	centered = false
	source = platform.get_viewport() as SubViewport
	view = SubViewport.new()
	view.transparent_bg = true
	view.size = source.size
	view.msaa_3d = source.msaa_3d
	marks.resize(8)
	view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	view.world_3d = source.find_world_3d()
	# 子视口先于甲板绘制，同一帧的羽缘才可以投影到正在交错的实际机件上。
	source.add_child(view)
	eye = Camera3D.new()
	eye.cull_mask = Spider.FORE
	eye.keep_aspect = Camera3D.KEEP_HEIGHT
	eye.fov = source.get_camera_3d().fov
	eye.near = .3
	eye.far = 310.
	view.add_child(eye)
	texture = view.get_texture()
	exposure.shader = preload("res://shaders/adventure/clock_tower/near_pass.gdshader")
	material = exposure
	scale = Vector2(1422.,800.)/Vector2(view.size)
	hide()

## 当井门扩大到 [param gate] 时，前景沿用甲板的偏轴取景，保留突入画框的轮廓。
func reframe(gate: Rect2) -> void:
	var back := source.get_camera_3d() # 本关甲板相机的近裁面。
	eye.set_frustum(back.size,back.frustum_offset,back.near,back.far)
	position = gate.position
	scale = gate.size/Vector2(view.size)
	exposure.set_shader_parameter("film",Vector4(gate.position.x,gate.position.y,gate.size.x,gate.size.y))

## [param machines] 的后排入镜量稍弱，落桥前收回景深，为夹住的两行留出炮路。
func expose(machines: Array[Spider]) -> void:
	var pane := .0 # 只有贴近玻璃时可以遮住完整画幅。
	cover = .0
	var center := Vector2.ZERO # 镜前轮廓与落足的投影中心。
	for machine: Spider in machines: # 下落的残骸留给真正的机台深度。
		if not machine.falling and machine.entry.route==Spider.Passage.Route.GLASS:
			if machine.entry.close>pane:
				pane = machine.entry.close
				center = machine.entry.focus
				cover = smoothstep(.15,.62,pane)*(1.-smoothstep(637.,1053.,center.x))
				for i: int in range(8): # 只有落爪的前端留下点状接触影，腹甲上方只出现软影。
					var point := machine.carriage.to_global(machine.feet[i]) # 景深与透镜平面共用世界坐标。
					var uv := Spider.Deck.project(point) # 全幅像素。
					var gap := absf(machine.feet[i].y) # 贴镜时局部高度即到玻璃的距离。
					marks[i] = Vector4(uv.x,uv.y,1.-smoothstep(.0,.641,gap),float(i))
	var passing := plunge.z>.001 and pane<=.001 # 同刻从玻璃爬过的织布机离相机更近。
	_separate(passing)
	visible = passing or pane>.001
	if visible:
		eye.global_transform = source.get_camera_3d().global_transform
		eye.cull_mask = CELESTIAL if passing else Spider.GLASS
		exposure.set_shader_parameter("flight",plunge if passing else Vector4.ZERO)
		if pane>.0:
			exposure.set_shader_parameter("marks",marks)
		exposure.set_shader_parameter("glass",Vector3(center.x,center.y,pane))
		view.render_target_update_mode = SubViewport.UPDATE_ONCE

## [param active] 只在飞过棋盘的短区间独占翼层。其他遮挡层和入场镜头保留各自的可见位。
func _separate(active: bool) -> void:
	if separated==active or not is_instance_valid(source):
		return
	var back := source.get_camera_3d() # 只切换本层，保留压力表、人物图集与关卡自身的遮挡。
	if not is_instance_valid(back):
		return
	if active:
		if (back.cull_mask&CELESTIAL)==0:
			return
		back.cull_mask &= ~CELESTIAL
	else:
		back.cull_mask |= CELESTIAL
	separated = active

## 投影视口依附在机台的渲染树上。中途离场也一并释放。
func _exit_tree() -> void:
	_separate(false)
	if is_instance_valid(view) and not view.is_queued_for_deletion() and view.is_inside_tree():
		view.queue_free()
