## 把同一局的种植点画到一张透明画布，按七行七列送至实际的三维托盘。
## 只重定向绘制命令，不重挂游戏节点、不复制植物，也不要求任何物种提供额外美术。
extends SubViewport

## 托盘所在坐标系。
const Motion := preload("res://scripts/adventure/clock_tower/kinematics.gd")
## 固定摄影机与世界尺寸。
const Deck := preload("res://scripts/adventure/clock_tower/deck.gd")
## 每格保留足够空间容纳高个植物和叠层。
const WIDTH := 192
## 脚点以下留出 48 像素，防止阴影切进相邻格。
const FOOT := Vector2(96.,144.)
## 实战视距接近一个逻辑像素覆盖一个半屏幕像素，斜视图集预留这部分余量。
var density := 1. if OS.has_feature("mobile") else 1.5
## 植物与托盘之间共享实际深度。整株与承托、挂件、阴影在同一批次。
var riders := MultiMeshInstance3D.new()
## 是否已借用原生画布。
var crossing := false
## 对稳定种植点的借用持续到落地并离开机体遮挡范围。
var borrowed: Array[PlantCell] = []
## 植物图集的上一组落座位置。只缓存承台网格，内部动画、裁剪和画布父级仍独立更新。
var _resting_pose := -1
## 噩梦切换使用移动镜头，相同盘面也需重新面向玩家。
var _last_camera: Transform3D

## 安装到 [param parent] 的三维空间；平时不更新这张画布。
func setup(parent: Node3D) -> void:
	size = Vector2i.ONE*roundi(WIDTH*Deck.SIDE*density)
	transparent_bg = true
	disable_3d = true
	world_2d = World2D.new()
	render_target_update_mode = SubViewport.UPDATE_DISABLED
	var live := ShaderMaterial.new() # 平移中的原色角色。
	live.shader = preload("res://shaders/adventure/clock_tower/aboard.gdshader")
	live.set_shader_parameter("portraits",get_texture())
	var portrait := QuadMesh.new() # 透视校准后的世界尺寸。
	portrait.size = Vector2.ONE*float(WIDTH)*Deck.DISTANCE/Deck.FOCAL
	var pile := MultiMesh.new() # 一个批次画完所有身体。
	pile.transform_format = MultiMesh.TRANSFORM_3D
	pile.use_custom_data = true
	pile.mesh = portrait
	pile.instance_count = Deck.COUNT
	riders.multimesh = pile
	riders.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	riders.material_override = live
	riders.visible = false
	parent.add_child(riders)
	for id: int in range(Deck.COUNT): # 包括可在滑桥途中种植的空格。
		riders.multimesh.set_instance_custom_data(id,Color((id%7+.5)/7.,(id/7+.5)/7.,0.,1.))
	riders.multimesh.visible_instance_count = Deck.COUNT

## 借用 [param cells] 的绘图句柄。真实节点、脚点与攻击通道始终由战斗管理器更新。
func take(cells: Array[PlantCell]) -> void:
	borrowed.assign(cells)
	crossing = true
	for i: int in range(borrowed.size()): # 以稳定编号排列身份，战斗坐标和图集坐标相互独立。
		var cell := borrowed[i] # 角色、影子与承托物在同一个分支。
		RenderingServer.canvas_item_set_parent(cell.get_canvas_item(),world_2d.canvas)
	_align()
	riders.visible = true
	RenderingServer.frame_pre_draw.connect(_align)
	render_target_update_mode = SubViewport.UPDATE_ALWAYS

## 运行中原生地块会更新逻辑位置。仅在提交绘图前把脚点映射回图集。
func _align() -> void:
	for i: int in range(borrowed.size()): # 场景离场时随时可能失去对应的角色。
		var cell := borrowed[i] # 同一个种植点持有的各层一起移动。
		if is_instance_valid(cell) and cell.is_inside_tree():
			var pos := Vector2(i%7,i/7)*WIDTH+FOOT-cell.get_ground_anchor_local_position() # 脚点对齐透明方格内的基线。
			RenderingServer.canvas_item_set_transform(cell.get_canvas_item(),Transform2D(0.,pos).scaled(Vector2.ONE*density))

## [param motion] 决定本帧哪些身体在上桥，[param cells] 保留鼠标投影和实时攻击。
## [param overlap] 在大机体爬行、首领悬停与碎块坠落时也保持真实的前后关系。
func cross_bridge(motion: Motion, cells: Array[PlantCell], overlap := false) -> void:
	var pressing := motion.beat>13.554 and motion.beat<14.981 # 压臂翻入时也需要遮住背后的叶片。
	if not overlap and not motion.sliding and not pressing:
		if crossing:
			release()
		return
	if not crossing:
		take(cells)
	project(motion,Deck.camera())

## 只重投影，不搬动二次画布。[param motion] 给出踏面位置，[param camera] 允许续战时从侧面看整座校时台。
func project(motion: Motion, camera: Transform3D) -> void:
	if motion.resting_pose >= 0 and motion.resting_pose == _resting_pose and camera == _last_camera:
		return
	_resting_pose = motion.resting_pose
	_last_camera = camera
	for i: int in range(Deck.COUNT): # 真实深度在轨面之间完成遮挡。
		var foot := motion.frames[i] * Motion.FOOT # 与原生攻击脚点相同的物理位置。
		riders.multimesh.set_instance_transform(i,_standing(camera,foot))

## 按 [param camera] 的逆投影和 [param foot] 的深度保持角色当前像素尺寸。
func _standing(camera: Transform3D, foot: Vector3) -> Transform3D:
	var size_factor := (camera.origin-foot).dot(camera.basis.z)/Deck.DISTANCE # 长焦逆投影。
	return Transform3D(camera.basis.scaled(Vector3.ONE*size_factor),foot+camera.basis.y*1.127*size_factor+camera.basis.z*.145)

## 恢复真实父画布和当前种植点的控件变换。多次调用或离场中调用均安全。
func release() -> void:
	if RenderingServer.frame_pre_draw.is_connected(_align):
		RenderingServer.frame_pre_draw.disconnect(_align)
	crossing = false
	_resting_pose = -1
	if is_instance_valid(riders):
		riders.visible = false
	for cell: PlantCell in borrowed: # 离场中的节点可能已经失效。
		if is_instance_valid(cell) and cell.is_inside_tree() and cell.get_parent() is CanvasItem:
			RenderingServer.canvas_item_set_parent(cell.get_canvas_item(),cell.get_parent().get_canvas_item())
			RenderingServer.canvas_item_set_transform(cell.get_canvas_item(),cell.get_transform())
	borrowed.clear()
	render_target_update_mode = SubViewport.UPDATE_DISABLED

## 重开或快速退出滑桥时，确保没有任何场外的画布链接。
func _exit_tree() -> void:
	release()
