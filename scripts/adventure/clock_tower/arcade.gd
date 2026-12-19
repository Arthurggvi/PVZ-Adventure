## 七条行进轨道各有一张实时画布。把原行本身的绘制命令放入同一图集，让每个像素和机体、桥面使用同一个深度缓冲。
## 不移动场景节点，不克隆角色。碰撞、关节动画、切行及投射物仍由原生战斗更新。
extends SubViewport

## 坐标和实战相机。
const Deck := preload("res://scripts/adventure/clock_tower/deck.gd")
## 接驳轨与托盘共用一个脚点。
const Motion := preload("res://scripts/adventure/clock_tower/kinematics.gd")
## 每行单独留出高帽与上抛碎片的空间，下沿容纳贴地阴影。
const HEIGHT := 264
## 从原始行脚点到画框顶端的像素数。
const HEAD := 206.
## 覆盖出生桥，以及拉远镜头后刚出场的位置。
const WIDTH := 1616
## 画幅两边预留一段出入场宽度。
const LEFT := -60.
## 每行以真实深度接入机台。
var screens := MultiMeshInstance3D.new()
## 原行拥有的画布控制权。仅在发生遮挡的时间窗内接管绘制。
var borrowed: Array[ZombieRow] = []
## 每条轨道独立裁切，不能让巨人的悬臂越过图集边沿进入另一行。
var ribbons: Array[Control] = []
## 七条射线沿用飞行物容器的坐标，借用期不改变其实际父子层次。
var channels: Array[Node2D] = []
## 发射器仍然只写自己的容器，按入树、退场和新分路更新绘制层。
var volley: Node2D
## 持有绘制句柄的水平弹与上次提交的实际通道。负值表示上一帧留在原画布。
var traces: Dictionary[Bullet000NormBase,int] = {}
## 原幅面像素到图集像素的比例。
var density := 1. if OS.has_feature("mobile") else 1.25

## [param room] 是机台的三维世界，[param projectiles] 是原生弹体层。未发生立体交越时不提交屏幕空间绘制。
func mount(room: Node3D,projectiles: Node2D) -> void:
	volley = projectiles
	size = Vector2i.ONE
	world_2d = World2D.new()
	transparent_bg = true
	disable_3d = true
	gui_disable_input = true
	render_target_update_mode = SubViewport.UPDATE_DISABLED
	var live := ShaderMaterial.new() # 与植株同一透明边沿算法。
	live.shader = preload("res://shaders/adventure/clock_tower/aboard.gdshader")
	live.set_shader_parameter("portraits",get_texture())
	live.set_shader_parameter("division",Vector2(1.,Deck.SIDE))
	var paper := QuadMesh.new() # 正面与实战镜头平行。
	paper.size = Vector2(WIDTH,HEIGHT)
	var stack := MultiMesh.new() # 七片透明画面共用一个材质和图集。
	stack.transform_format = MultiMesh.TRANSFORM_3D
	stack.use_custom_data = true
	stack.mesh = paper
	stack.instance_count = Deck.SIDE
	screens.multimesh = stack
	screens.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	screens.material_override = live
	screens.visible = false
	room.add_child(screens)
	for i: int in range(Deck.SIDE): # 每片只收自己的一个纵向区间。
		var strip := Control.new() # 画布裁口，根节点在别处的行仍可挂到此控件的画布句柄下。
		strip.position = Vector2(.0,i*HEIGHT*density)
		strip.size = paper.size
		strip.scale = Vector2.ONE*density
		strip.clip_contents = true
		strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(strip)
		ribbons.append(strip)
		var passage := Node2D.new() # 仅转移绘制，原左上角、发射角和行索引都不变。
		strip.add_child(passage)
		channels.append(passage)
		stack.set_instance_custom_data(i,Color(.5,(float(i)+.5)/Deck.SIDE,.0,1.))

## [param rows] 中的行会在换行、复活和退场时自动更新各自的子节点。[param engaged] 结束时立即还原。
func align(rows: Array[ZombieRow],engaged: bool) -> void:
	if not engaged or rows.size()!=Deck.SIDE:
		if not borrowed.is_empty():
			release()
		return
	if not borrowed.is_empty():
		return
	size = Vector2i(roundi(WIDTH*density),roundi(HEIGHT*density)*Deck.SIDE)
	borrowed.assign(rows)
	var camera := Deck.camera() # 近景变焦仅调整视锥，机位和世界深度保持不变。
	for i: int in range(borrowed.size()): # 行间距来自出生锚点，不以固定二维行距代替。
		var row := borrowed[i] # 角色的逻辑父节点从未改变。
		var foot := row.zombie_create_position.global_position.y # 水平接驳线的屏幕高度。
		var base := Deck.rest(Vector2i(0,i-3))+Motion.BERTH # 与原生出生点相同的地板位置。
		var range_m := (camera.origin-base).dot(camera.basis.z)-.476 # 同行僵尸应当站在当前植物之前，鞋跟留少量余隙。
		var scale_m := range_m/Deck.FOCAL # 每个屏幕像素在该行的实际米数。
		var center := Vector2(LEFT+WIDTH*.5,foot-HEAD+HEIGHT*.5) # 还原未经拉远的画框中心。
		var ray := Vector3(center.x-Deck.VIEW.x*.5,Deck.VIEW.y*.5-center.y,-Deck.FOCAL) # 先作逆投影再把平面放入共同场景。
		var frame := Transform3D(camera.basis.scaled(Vector3.ONE*scale_m),camera*(ray*scale_m)) # 本行独立的深度。
		screens.multimesh.set_instance_transform(i,frame)
		RenderingServer.canvas_item_set_parent(row.get_canvas_item(),ribbons[i].get_canvas_item())
		var shift := Transform2D(.0,Vector2(-LEFT,HEAD-foot)) # 把该行的真实脚点映射到裁切条的基线。
		RenderingServer.canvas_item_set_transform(row.get_canvas_item(),shift*row.get_global_transform())
		channels[i].transform = shift*volley.global_transform
	ProjectileRuntime.watch_entries(volley,_follow)
	volley.child_exiting_tree.connect(_remove)
	RenderingServer.frame_pre_draw.connect(_cast)
	screens.visible = true
	render_target_update_mode = SubViewport.UPDATE_ALWAYS

## 只接管 [param child] 中遵循地面水平通道的原生弹。投掷物、技能特效和跨行飞行仍用原来的完整视口。
func _follow(child: Node) -> void:
	var shot := child as Bullet000NormBase # 只观察原生飞行体，不改写生命周期。
	if shot!=null and shot.linear_flight:
		traces[shot] = -1

## [param child] 可能已击中或即将回池。先在原画布归还关系，复用时由新的入场位置决定目标行。
func _remove(child: Node) -> void:
	var shot := child as Bullet000NormBase # 需要排除同一容器里的其他战场特效。
	if shot!=null and traces.has(shot):
		if traces[shot]>=0 and is_instance_valid(volley):
			RenderingServer.canvas_item_set_parent(shot.get_canvas_item(),volley.get_canvas_item())
		traces.erase(shot)

## 所有移动完成后才读取行，远行弹不再穿过近处八足。转向离开本行后仍允许原画布接续。
func _cast() -> void:
	if not is_instance_valid(volley):
		return
	for shot: Bullet000NormBase in traces: # 在册期间只读，帧提交不改动弹体集合。
		var lane := shot.lane if shot.is_activate_lane and absf(shot.direction.y)<.001 and not shot.top_level else -1 # 追踪弹与抛射弹不沿水平走廊飞行。
		if lane<0 or lane>=Deck.SIDE:
			lane = -1
		elif absf(shot.global_position.y-borrowed[lane].zombie_create_position.global_position.y+53.)>96.:
			lane = -1
		if lane==traces[shot]:
			continue
		var layer := channels[lane] if lane>=0 else volley # 只改绘图的目标画布。
		RenderingServer.canvas_item_set_parent(shot.get_canvas_item(),layer.get_canvas_item())
		traces[shot] = lane

## 恢复之前的画布和行的局部矩阵。提前离场时允许父节点已经销毁。
func release() -> void:
	if RenderingServer.frame_pre_draw.is_connected(_cast):
		RenderingServer.frame_pre_draw.disconnect(_cast)
	if is_instance_valid(volley):
		ProjectileRuntime.unwatch_entries(volley,_follow)
		if volley.child_exiting_tree.is_connected(_remove):
			volley.child_exiting_tree.disconnect(_remove)
		for shot: Bullet000NormBase in traces: # 临时画布关闭时把仍在场的原生子弹送回去。
			if is_instance_valid(shot) and traces[shot]>=0 and shot.get_parent()==volley:
				RenderingServer.canvas_item_set_parent(shot.get_canvas_item(),volley.get_canvas_item())
	traces.clear()
	if is_instance_valid(screens):
		screens.visible = false
	for row: ZombieRow in borrowed: # 退出战斗时行可能先于陈列画布被释放。
		if not is_instance_valid(row) or not row.is_inside_tree():
			continue
		var anchor := row.get_parent() as CanvasItem # 只在原生父项仍存在时交回句柄。
		if is_instance_valid(anchor):
			RenderingServer.canvas_item_set_parent(row.get_canvas_item(),anchor.get_canvas_item())
			RenderingServer.canvas_item_set_transform(row.get_canvas_item(),row.get_transform())
	borrowed.clear()
	render_target_update_mode = SubViewport.UPDATE_DISABLED

## 图集先行退场时也必须交还绘图父项。
func _exit_tree() -> void:
	release()
