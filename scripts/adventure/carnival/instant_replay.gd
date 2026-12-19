## 场边录影。只复用这局的角色画布和主持台的脸部机位。每格都留在显卡上，不存盘、回读或复制演员。
## 下层战斗和主持人共用一卷短带，节目打断就擦去片号，旧画面不能跨事件串台。
extends Node

## 镜内的地板复用实战棋盘和舞台色温。
const Deck := preload("res://scripts/adventure/carnival/deck.gd")
## 广播用光斑。
const Art := preload("res://scripts/adventure/carnival/scenery.gd")
## 奖杯和花的实时投影。台口收回时转播画布随之收回。
const Machine := preload("res://scripts/adventure/carnival/machinery.gd")
## 只框台板，不取操作界面、鼠标和字幕。
const FLOOR := Rect2(144,338,1312,472)
## 横排三格、六行，最长边 1968，长短边均为整像素。
const FRAME := Vector2i(656,236)
## 环形带长，一秒十幅，留出反应与落地的余地。颁奖时最后一格独立留作登记快照。
const LIMIT := 18
## 录影时钟按演出实秒计。加速游玩也不会在一帧拍多次。
const SHUTTER := 0.1
## 离屏连续曝光的整卷底片，不做逐帧清屏。
var stock := SubViewport.new()
## 现场相机只挂战斗角色的共享画布。另配自己的台板，剪掉 UI 和上层导播。
var _camera := SubViewport.new()
## 另一个现成片源。上层演员的脸部机位在中间一格，和最终投影没有反馈回路。
var _studio: SubViewport
## 台板色温仅在换景时重画一次。
var _stage := Deck.new()
## 飞人冲出木台时换成专用放射底毡，保持人物画布与主战场的接触点。
var _burst := Node2D.new()
## 飞人失手时的放射线中心，或末波追拍时上一次的脚下标记。换机时归零。
var _pin := Vector2.ZERO
## 把落杯和投花画到战斗画布上方的专用台口。画面里没有界面、手持物或额外的种植判定。
var _prop: Node2D
## 提名、送花或全场等最后一人谢幕时的实时机位，和回放共用底片。
var _tracking := false
## 婚纱照、空中失手或临近清场时让摄影机本身推近。结束时还原三层画布再拍全景。
var _close := false
## 只补拍失手后的短卷。倍率按实战动作计算，与解说时长分离。
var _rapid := 0.0
## 在整卷底片上移动的曝光窗。
var _window := Sprite2D.new()
## 专用画布与战斗画布的桥接句柄。
var _battle := RID()
## 下一格在底片内的顺序位置。
var _head := 0
## 上一次擦卷后的有效格数。
var _count := 0
## 下一次曝光前剩余的秒数。
var _timer := 0.0
## 录制对象为台上主持人时，停止更新场下比赛的机位。
var _host := false
## 锁住中心点后，会等到后果也已上镜才切出回放。
var _cued := false
## 补拍出事后几格的时长。
var _tail := 0.0
## 本卷的标记点，在单幅画面中以零到一定位。
var _point := Vector2(0.5,0.5)
## 特技飞行时的面部定位。角色根不保留任何底片引用。
var _subject: Node2D
## 本卷短带每格原有的面部位置。空格用定点回退，在入镜与落座时才锁定。
var _trail := PackedVector2Array()
## 只有实际选中了对应回放才按时间倒着追人。
var _pan := false
## 左右两台能倒放同一卷，或用相反走速互相拆台。
var _sample := [Vector3.ZERO,Vector3.ZERO]
## 借用主幕原画，压暗到足以看清小鬼的头盔。
var _cloth := load("res://assets/adventure/carnival/house/curtain.webp") as Texture2D

## [param game] 是实际作战场景，[param deck] 提供相同的网格，[param studio] 提供主持人机位。
func load_film(game: MainGameManager, deck: Deck, studio: SubViewport) -> void:
	_studio = studio
	stock.size = FRAME*Vector2i(3,6)
	stock.name = &"Film"
	_camera.size = FRAME
	_camera.name = &"FrontRow"
	for view: SubViewport in [stock,_camera]: # 两台摄影机都无三维、拾取、物理及界面输入。
		view.gui_disable_input = true
		view.disable_3d = true
		view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	stock.render_target_clear_mode = SubViewport.CLEAR_MODE_ONCE
	add_child(stock)
	stock.add_child(_camera)
	_stage.rake = deck.rake
	_stage.draw.connect(_skirt)
	_camera.add_child(_stage)
	_camera.add_child(_stage.footlights)
	_camera.add_child(_burst)
	_burst.draw.connect(_rays)
	_camera.canvas_transform = _wide()
	_battle = game.get_viewport().world_2d.canvas
	var camera := _camera.get_viewport_rid() # 跨画布的变换单独设置，移动主相机不会拍歪场地。
	if _battle!=_camera.world_2d.canvas:
		RenderingServer.viewport_attach_canvas(camera,_battle)
		RenderingServer.viewport_set_canvas_stacking(camera,_battle,1,0)
		RenderingServer.viewport_set_canvas_transform(camera,_battle,_camera.canvas_transform)
	else:
		_battle = RID()
	_window.centered = false
	_window.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	stock.add_child(_window)
	reset()

## 顶排的镜头会越过台板。用同一幅绒布接上台唇，避免拍到空视口的灰底或套拍上层银幕。
func _skirt() -> void:
	var area := Rect2(-76,-117,1752,480) # 两翼留到张幕之外，下沿正接脚灯。
	_stage.draw_rect(area,Color("180816"))
	_stage.draw_texture_rect(_cloth,area,false,Color("795471") if _stage.late else Color("974e52"))

## 从战斗全景到短带单格的标准片门。
func _wide() -> Transform2D:
	return Transform2D(0,Vector2(FRAME)/FLOOR.size,0,-FLOOR.position*Vector2(FRAME)/FLOOR.size)

## 前后两层和原生角色层要同时变焦。[param lens] 只供离屏摄影机使用。
func _set_lens(lens: Transform2D) -> void:
	_camera.canvas_transform = lens
	if _battle.is_valid():
		RenderingServer.viewport_set_canvas_transform(_camera.get_viewport_rid(),_battle,lens)
	if _prop!=null:
		(_prop.get_parent() as CanvasLayer).transform = lens

## 更换节目、打断或收台时，立刻让所有指向旧镜头的下标失效。
func reset() -> void:
	_head = 0
	_pin = Vector2.ZERO
	_pan = false
	_subject = null
	_trail.clear()
	_tracking = false
	_rapid = 0.0
	_burst.hide()
	if _close:
		_set_lens(_wide())
		_close = false
	if _prop!=null:
		_prop.hide()
	_count = 0
	_timer = 0.0
	_tail = 0.0
	_cued = false
	_host = false
	_window.region_enabled = false
	_window.texture = _camera.get_texture()
	_window.scale = Vector2.ONE

## 指定 [param gear] 的落杯表演为获奖镜头。在该场的底片里单独补画同一个道具，绝不接入原生前景画布。
func nominate(gear: Machine) -> void:
	_frame(gear,gear.focus-Vector2(0,14))

## 只对准 [param point] 这一株，直接以四倍像素密度拍摄。投花仍来自 [param gear]。
func court(gear: Machine, point: Vector2) -> void:
	_frame(gear,point)
	_close = true
	var scale_up := Vector2(FRAME)/FLOOR.size*4.0 # 不放大冲洗过的全景底片。
	_set_lens(Transform2D(0,scale_up,0,Vector2(FRAME)*0.5-point*scale_up))
	_point = Vector2(0.5,0.5)

## 在 [param point] 对焦，同一份 [param gear] 只绘制与这段有关的道具。送花不会重设提名结果。
func _frame(gear: Machine, point: Vector2) -> void:
	reset()
	_tracking = true
	_head = LIMIT-1
	_point = ((point-FLOOR.position)/FLOOR.size).clamp(Vector2(0.04,0.07),Vector2(0.96,0.93))
	if _prop==null:
		var layer := CanvasLayer.new() # 同一个摄影机下，木板为零，人物为一，实物为二。
		layer.layer = 2
		layer.transform = _camera.canvas_transform
		_camera.add_child(layer)
		_prop = Node2D.new()
		_prop.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		layer.add_child(_prop)
		_prop.draw.connect(gear.telecast.bind(_prop))
	_prop.show()

## [param spot] 是提名时的台板位置。证件照取自最后一格，永不回读显存。
func souvenir(spot: Vector2) -> Rect2:
	var lens := Vector2(FRAME)/FLOOR.size # 摄影机与台板固定成比例。
	var size := Vector2(88,86)*lens # 单格的胸像，不取附近的获奖者。
	var point := ((spot-FLOOR.position)*lens-size*0.5).clamp(Vector2.ONE,Vector2(FRAME)-size-Vector2.ONE) # 边路避开接缝。
	return Rect2(Vector2(FRAME)*Vector2(2,5)+point,size)

## 颁奖时不再覆写第一张快照，其他场次可以循环使用整卷。
func _capacity() -> int:
	return LIMIT-int(_tracking)

## 至少冲出一格才可直播，抢先一帧会看到上届的名单。
func transmitting() -> bool:
	return _tracking and _count>=2

## 导播背叛主持人。只截中间的脸部镜头，保留她原先的口型和停格。
func betray() -> void:
	reset()
	_host = true
	_window.texture = _studio.get_texture()
	_window.region_rect = Rect2(0,440,1080,440)
	_window.region_enabled = true
	_window.scale = Vector2(FRAME)/_window.region_rect.size

## 让高速经过的 [param mark] 与影像使用同一个底片格号。两台机子可以反向追同一张脸。
func follow(mark: Node2D) -> void:
	if _cued or _close or _tracking or _host:
		return
	_subject = mark
	_trail.resize(LIMIT)
	_trail.fill(Vector2.ZERO)

## 按 [param point] 确认最后一格确实是当前落座演员，避免车队连发时把圈画到同事头上。
func track_landing(point: Vector2) -> void:
	pin(point,.36)
	_pan = is_instance_valid(_subject) and _subject.global_position.distance_to(point)<134

## [param point] 是当事人的位置。主持人片门对准中线，[param follow] 为事发后继续曝光的时长。
func pin(point: Vector2, follow := 0.36) -> void:
	_cued = true
	_tail = follow
	_point = (point-FLOOR.position)/FLOOR.size if not _host and not point.is_zero_approx() else Vector2(0.5,0.5)
	_point = _point.clamp(Vector2(0.04,0.07),Vector2(0.96,0.93))

## 左屏跟住还没退场的 [param actor]，按演员身高留足净空。倒下后仍对着原位拍。
func linger(actor: Zombie000Base) -> void:
	if actor.is_death or actor.is_queued_for_deletion() or actor.is_hypno:
		return
	if not _tracking:
		reset()
		_tracking = true
		_close = true
		_head = LIMIT-1
		_point = Vector2(0.5,0.5)
		wind(0,1.0,1.0,0.0)
	var feet := actor.global_position # 两次点名之间的脚步也跟着实际演员走。
	if _pin.distance_squared_to(feet)<0.75:
		return
	_pin = feet
	var tall := 212.0 if actor is Zombie024Gargantuar else (83.0 if actor is Zombie025Imp else 136.0) # 大力士肩上还有一位演员。
	var focus := (feet-Vector2(0,tall*0.5)).clamp(Vector2(316,333),Vector2(1312,748)) # 兼顾顶排与台唇。
	var reach := Vector2.ONE*(FRAME.y/(tall+43.0)) # 靴底、帽尖各留一小段动作余地。
	_set_lens(Transform2D(0,reach,0,Vector2(FRAME)*0.5-focus*reach))

## 斜飞时当事人可能高于木台。按真实杆端 [param point] 重新开机，借用婚照近景的镜头，回放只取这一拍的弹起。
func rebound(point: Vector2) -> void:
	reset()
	_cued = true
	_close = true
	_rapid = clampf(Engine.time_scale,1.0,3.0)
	_tail = .39/_rapid
	_pin = point
	_burst.show()
	_burst.queue_redraw()
	var scale_up := Vector2(FRAME)/FLOOR.size*2.1 # 240 像素左右的垂直拍摄范围，容得下扫过画面的双手。
	_set_lens(Transform2D(0,scale_up,0,Vector2(FRAME)*0.5-point*scale_up))
	_point = Vector2(0.5,0.5)

## 只画在转播系统后景。演员和伞叶之间留出一圈亮底，银幕倒放时依然是一出默片。
func _rays() -> void:
	_burst.draw_rect(Rect2(_pin-Vector2(340,140),Vector2(680,280)),Color("4e0725"))
	for i: int in 16: # 放射纹从圆弧后面一直铺到片框四角。
		var d := Vector2.from_angle(.06+i*PI*.125) # 留半道黑边和台口呼应。
		_burst.draw_colored_polygon(PackedVector2Array([_pin+29*d,_pin+d.rotated(-.08)*386,_pin+d.rotated(.08)*386]),Color("ad1e3c"))
	Art.halo(_burst,_pin,260,Color("ffb448f3"))
	_burst.draw_circle(_pin,85,Color("ffe6b7"))
	_burst.draw_arc(_pin,91,0,TAU,64,Color("ffdca1"),2.0,true)

## 缓存有足够上下文才让导播切回去，缺席时维持正常转播。
func ready_to_air() -> bool:
	return _cued and _tail<=0 and _count>=(2 if _rapid>0.0 else 5)

## [param dt] 仅在未暂停时传入。[param watch] 由解说窗口提供，[param late] 沿用本局色温。
func advance(dt: float, watch: bool, late: bool) -> void:
	if _cued:
		if _tail<=0:
			return
		_tail = maxf(0.0,_tail-dt)
	elif not _host and not watch and not _tracking:
		return
	_timer -= dt
	if _timer>0:
		return
	_timer = maxf(0.0,_timer+SHUTTER*(.45/_rapid if _rapid>0.0 else (.5 if _close else 1.0)))
	if is_instance_valid(_subject):
		_trail[_head] = ((_subject.global_position-FLOOR.position)/FLOOR.size).clamp(Vector2(.026,.04),Vector2(.974,.96))
	_window.position = Vector2(_head%3,floori(_head/3.0))*Vector2(FRAME)
	if not _host:
		if _stage.late!=late:
			_stage.late = late
			_stage.queue_redraw()
		if _tracking and _prop!=null and _prop.visible:
			_prop.queue_redraw()
		_camera.render_target_update_mode = SubViewport.UPDATE_ONCE
	stock.render_target_update_mode = SubViewport.UPDATE_ONCE
	if _tracking and _head==LIMIT-1:
		_head = 0
		return
	_head = (_head+1)%_capacity()
	_count = mini(_capacity(),_count+1)

## 按 [param side] 选左右片门，[param time] 为整卷位置，[param magnification] 控制推近，[param chalk] 控制圈注笔顺。
func wind(side: int, time: float, magnification: float, chalk: float) -> void:
	_sample[side] = Vector3(clampf(time,0,1),maxf(1.0,magnification),clampf(chalk,0,1))

## 取 [param side] 这一侧指定的过去时刻，把画幅和圆圈传给 [param lens]。写头所在位置的下一次曝光不参与。
func project(side: int, lens: ShaderMaterial) -> void:
	var shot: Vector3 = _sample[side] # 卷内时间、镜头倍率、记号笔进度。
	var age := roundi(shot.x*(_count-1)) # 零是最旧一格，一是停止曝光前的最后一格。
	var index := posmod(_head-_count+age,_capacity()) # 环头回卷后仍按发生顺序看片。
	lens.set_shader_parameter(&"cell",Vector2(index%3,floori(index/3.0)))
	var focus := _trail[index] if _pan and not _trail[index].is_zero_approx() else _point # 该画面当时的定位，而非当下根节点。
	lens.set_shader_parameter(&"evidence",Vector4(focus.x,focus.y,shot.y,shot.z))
	lens.set_shader_parameter(&"rerun",_host)

## 先于原生战斗画布销毁时解绑。子视口退出树后仍持有自己的渲染句柄。
func _exit_tree() -> void:
	if _battle.is_valid() and is_instance_valid(_camera):
		RenderingServer.viewport_remove_canvas(_camera.get_viewport_rid(),_battle)
		_battle = RID()
