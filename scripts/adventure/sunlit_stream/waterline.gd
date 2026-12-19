## 溪面与真实战斗之间的事件桥。只观察既有种植、引信与水域信号，伤害、死亡和阵营仍由各自组件裁定。
extends Node2D

## 本关的取景和水面导演。
const Stream := preload("res://scripts/adventure/sunlit_stream/stream.gd")
## 持续漂流的种植格。
const Channel := preload("res://scripts/adventure/sunlit_stream/channel.gd")
## 合批绘制手持水线。
const Landing := preload("res://scripts/adventure/sunlit_stream/landing.gd")
## 实时角色倒影。
const Mirror := preload("res://scripts/adventure/sunlit_stream/mirror.gd")
## 离开泳圈后按其原有抛物线落入水中的零件。位置与生命周期由原生战场控制。
const SINK := preload("res://shaders/adventure/sunlit_stream/sink.gdshader")
## 只记录飞行中的独立零件，碰水一次后继续向下消光。
class Fall:
	## 已经转交给本行的视觉物件，死亡宿主可以先行释放。
	var piece: ZombieDropBase
	## 本行的水面纵坐标，逻辑像素。
	var line: float
	## 初速和外接尺寸较大的物件激起更宽的水晕。
	var radius: float
	## 遮挡层与原来的造型同时消失。
	var mask: ShaderMaterial
	## 当前物件第一次破水的开关。
	var landed := false

## 水线以下不再跨行显示原本会落到地面的部件。
var falling: Array[Fall] = []
## 暂以三维火焰呈现的普通整行主火，仍由原生火浪决定生命周期。
var flames: Array[JalapenoFireVisual] = []
## 装备动作与浮力反馈只在当前溪面生效。
var wakes := preload("res://scripts/adventure/sunlit_stream/wake_actors.gd").new()
## 本局倒影相机。
var glass := Mirror.new()
## 正身与水下反射共用的植物分件。回收交给本局原生图集调度器。
var leaves := preload("res://scripts/adventure/sunlit_stream/leaf_atlas.gd").new()
## 当前战场。
var game: MainGameManager
## 当前溪流。
var stream: Stream
## 种植点运动。
var channel := Channel.new()
## 真实格子的稳定引用，避免逐帧复制索引。
var cells: Array[PlantCell]
## 正在水里的单位和各自上一次尾迹位置。
var swimming: Dictionary[int,Vector2] = {}
## 实际涉水者，离开场景后即解除引用。
var visitors: Dictionary[int,WeakRef] = {}
## 只记录实际在水面下的潜泳者及下一次换气时刻，单位秒。
var submerged: Dictionary[int,float] = {}
## 玩家拿起卡片时才显示的种植提示。
var landing_marks := Landing.new()
## 当前水面指示的相位。
var clock := 0.
## 最近一次弹着水花时刻，密集射手合并相邻的小飞溅。
var last_hit := -1.
## 落水后尚未被拾取的阳光，记住真实物件与上一帧位置。
var resting: Dictionary[int,Vector2] = {}
## 睡莲实例到领取一次碎光所需的总行程。按实例清理，不能借移栽或换列重置。
var sunlight_at: Dictionary[int,float] = {}
## 当前被豆娘选中的真实空睡莲，失效后不去另一片叶子上瞬移。
var perch: Plant017LilyPad
## 只跟随原生奖杯的升降和收取按钮状态。
var cup: Trophy
## 原生奖杯距触水的游戏秒数。
var arrival := 0.
## 奖杯落定的位置，收起之前保持原生点击区不动。
var landing := Vector2.ZERO
## 接水后只能触发一次落水和一次回弹。
var received := false

## 在 [param battle] 的子管理器创建实体之前监听 [param creek]；预览和正式战斗使用同一套连接。
func install(battle: MainGameManager, creek: Stream) -> void:
	game = battle
	stream = creek
	process_mode = Node.PROCESS_MODE_PAUSABLE
	z_index = -2
	add_child(glass)
	glass.install(creek.optics)
	stream.dragon.watch(self,_perch)
	channel.install(game.board)
	wakes.name = "Swimmers"
	add_child(wakes)
	wakes.install(stream)
	cells = game.board.cells()
	landing_marks.name = "Mooring"
	add_child(landing_marks)
	landing_marks.install(cells,battle.hand_manager)
	for cell: PlantCell in cells: # 不修改共享的格子场景。
		cell.child_entered_tree.connect(_kindle)
		for container: Node in cell.plant_container_node.values(): # 入树时子播放器尚未启动，避免中途切换动画库。
			container.child_entered_tree.connect(_enter_plant)
		cell.signal_plant_create.connect(_planted)
		cell.signal_plant_free.connect(_removed)
		var button := cell.get_node_or_null("Button") as Button # 去掉原生方块悬停，只保留真实的命中区域。
		if button!=null:
			button.button_down.connect(_tap.bind(cell))
			for state: StringName in [&"normal",&"hover",&"pressed",&"focus",&"hover_pressed"]: # 原有按钮逻辑不动。
				button.add_theme_stylebox_override(state,StyleBoxEmpty.new())
	game.zombie_manager.signal_zombie_created.connect(_spawned)
	stream.collecting.connect(_collect)
	stream.leaving_board.connect(glass.hide_image)

## [param child] 随格子进入战场时登记可合批的植物原画。
func _enter_plant(child: Node) -> void:
	leaves.bind(child,game.zombie_manager.periodic_updates)

## [param child] 只有确实是原色普通主火时才交给两台溪面相机；转职色、持续地火沿用既有视觉标识。
func _kindle(child: Node) -> void:
	if child is JalapenoFireVisual and not child.is_ground and child.material==null:
		child.hide()
		flames.append(child)

## 读取真实火浪位置，沿该格的战场横轴测量格宽。平台、震屏和非等距透视都会反映到水上。
func _combust() -> void:
	for i: int in range(flames.size()-1,-1,-1): # 正常熄灭和随地块回收都不保留记录。
		var fire := flames[i] # 在原有地块自行估时并释放的火。
		if not is_instance_valid(fire) or not fire.is_inside_tree():
			flames.remove_at(i)
			continue
		var foot := fire.global_position-Vector2(0.,19.) # 水中底座比地面贴图的基线高一截。
		var center := _project(foot) # 接水位置。
		var span := _project(foot+Vector2(fire.cell_width,0.)).x-center.x # 对应的实际格宽。
		stream.surface.burn(fire,center,span)

## 空手按到 [param cell] 时点一下水面。不拦截按钮，也不向格子补发点击、选卡或占用。
func _tap(cell: PlantCell) -> void:
	if game.main_game_progress!=MainGameManager.E_MainGameProgress.MAIN_GAME or stream.shot!=Stream.Shot.LIVE:
		return
	if game.hand_manager.curr_hm_status!=HandManager.E_HandManagerStatus.Null or get_tree().paused:
		return
	var p := BattleEnvironmentLens.mouse_position(self) # 触屏沿用原生命中透镜的坐标。
	var center := _pad_position(cell) # 键盘激活或触摸没有停留光标时回到格心。
	var point := _project(p if p.distance_squared_to(center)<5280. else center) # 最终接水位置。
	stream.surface.splash(point,.359,.826,4,.032)

## [param delta] 是已包含战斗倍速的固定物理步长，演出和暂停不移动真实占用。
func _physics_process(delta: float) -> void:
	if is_instance_valid(game) and game.main_game_progress==MainGameManager.E_MainGameProgress.MAIN_GAME:
		channel.advance(delta)

## 将 [param world] 由原生战场空间转到当前水面，保留相机偏移与投影缩短。
func _project(world: Vector2) -> Vector2:
	return stream.optics.footprint(game.get_canvas_transform()*world)

## [param cell] 的脚点取自实际承托层，不能用固定屏幕格距反推。
func _pad_position(cell: PlantCell) -> Vector2:
	return cell.get_slot_anchor_global_position(CharacterRegistry.PlacePlantInCell.Down)+Vector2(0.,-7.)

## 只有 [param cell] 真实接纳 [param species] 后才入水。引信绑定原实例，手套移动不会改变归属。
func _planted(cell: PlantCell, species: CharacterRegistry.PlantType) -> void:
	landing_marks.invalidate()
	var point := _project(_pad_position(cell)) # 入水中心。
	var lily := species==CharacterRegistry.PlantType.P017LilyPad # 新睡莲直接压水，栽在叶面上的植物只压低一侧。
	if lily:
		stream.surface.splash(point,.91,1.29,13,.298)
	elif cell.get_support_plant()!=null:
		stream.surface.splash(point,.43,.83,5,.312)
	else:
		stream.surface.splash(point,.68,1.12,7,.163)
	for actor: Plant000Base in cell.living_plants(true): # 只安装当前刚接纳的物种。
		if actor.plant_type!=species:
			continue
		for child: Node in actor.body.get_children(): # 由真实水珠替代蓝色种植粒子，保留原生水声和清理。
			if child is PlantStartEffect and child.is_pool:
				child.hide()
		glass.capture(actor)
		if actor is Plant017LilyPad:
			var identity := actor.get_instance_id() # 同一片叶子反复入格也只登记一次。
			if not sunlight_at.has(identity):
				sunlight_at[identity] = channel.distance+channel.layout.pitch.x*2.
				actor.tree_exited.connect(_leaf_gone.bind(identity,weakref(actor)),CONNECT_DEFERRED|CONNECT_ONE_SHOT)
			# 原生睡莲已经有竖向漂浮；只给承托整体加一段入水倾斜，不接管其待机时钟。
			var tilt := actor.create_tween() # 随宿主退出。
			tilt.set_trans(Tween.TRANS_SINE)
			tilt.tween_property(actor,"rotation",.062,.14)
			tilt.tween_property(actor,"rotation",-.027,.26)
			tilt.tween_property(actor,"rotation",.0,.38)
		if "bomb_component" in actor:
			var fuse := actor.get("bomb_component") as BombComponentBase # 只接触已有真实爆炸的引信。
			var callback := _detonated.bind(actor) # 绑定的是植物而非初始格子。
			if is_instance_valid(fuse) and not fuse.blast_resolution_started.is_connected(callback):
				fuse.blast_resolution_started.connect(callback)

## [param cell] 上 [param species] 离开水面，补一圈回填的水纹。已出画的格子无需发射。
func _removed(cell: PlantCell, species: CharacterRegistry.PlantType) -> void:
	if not is_inside_tree() or stream.shot!=Stream.Shot.LIVE or cell.global_position.x>911.:
		return
	landing_marks.invalidate()
	var point := _project(_pad_position(cell)) # 原水线。
	if species==CharacterRegistry.PlantType.P017LilyPad:
		stream.surface.splash(point,.63,1.04,7,.27)
	else:
		stream.surface.ripple(point,.17,.48,.154)

## [param plant] 在本帧实际引爆，按物种区分膨胀波、局部热光、整行沸腾和冷凝。
func _detonated(plant: Plant000Base) -> void:
	if not is_instance_valid(plant) or not is_instance_valid(plant.plant_cell):
		return
	var world := _pad_position(plant.plant_cell) # 移动后的引爆位置。
	var point := _project(world) # 水面坐标。
	match plant.plant_type:
		CharacterRegistry.PlantType.P021Jalapeno:
			stream.surface.ignite(point,1.25,true)
			for i: int in 11: # 沿原生整行散出蒸腾的水柱。
				var p := _project(Vector2(-67.+i*94.,world.y)) # 每束火焰独立跟随透视。
				stream.surface.splash(p,.81,.91,6,.08)
				stream.surface.boil(p,1.28,3 if stream.compact else 5)
		CharacterRegistry.PlantType.P015IceShroom:
			stream.surface.freeze(point)
			stream.surface.ripple(point,1.8,4.23,.18)
		CharacterRegistry.PlantType.P016DoomShroom:
			stream.surface.ignite(point,2.5)
			stream.surface.splash(point,2.76,4.35,59,.39)
			stream.surface.ripple(point,1.44,3.3,.12)
		CharacterRegistry.PlantType.P003CherryBomb:
			stream.surface.ignite(point,1.7)
			stream.surface.splash(point,1.98,2.47,38,.24)
		_:
			stream.surface.splash(point,1.01,1.69,18,.14)

## [param zombie] 只在实际出怪后订阅水域，选卡用的展示角色不进入水面列表。
func _spawned(zombie: Zombie000Base) -> void:
	if not is_instance_valid(zombie.swim_box_component):
		return
	wakes.register(zombie,channel.rows)
	glass.capture(zombie)
	var row := zombie.get_parent() # 原有入水声和释放时机继续归泳姿组件所有。
	if not row.child_entered_tree.is_connected(_foam):
		row.child_entered_tree.connect(_foam)
	var contact := zombie.swim_box_component.water_contact_area # 同一物理接触，跳水物种也保留其特殊姿态。
	if not is_instance_valid(contact):
		return
	contact.water_contact_changed.connect(_contact.bind(zombie))
	zombie.signal_character_death.connect(_lost.bind(zombie),CONNECT_ONE_SHOT)
	zombie.signal_zombie_hp_loss.connect(_hit.bind(zombie))
	if contact.touching_water:
		_contact(true,zombie)
	if "bomb_component_jackbox" in zombie:
		var jack := zombie.get("bomb_component_jackbox") as BombComponentJackbox # 玩偶匣的原生引爆通知。
		if is_instance_valid(jack):
			jack.signal_trigger_bomb.connect(_jack.bind(zombie))

## [param child] 为本行新接收的水花或脱落物。原生运动、声音和回收时机仍由各自组件持有。
func _foam(child: Node) -> void:
	if child is Splash:
		child.hide()
		var p := _project(child.global_position) # 海豚的第二次触水和其他特别入水有独立落点。
		stream.surface.splash(p,.73,.88,11,.109)
	elif child is ZombieDropBase and child.is_swimming:
		_falling(child)

## 以 [param piece] 原所属角色的阴影确定水位。重挂接当前帧尚未恢复位置，下一次收集时再读取飞行高度。
func _falling(piece: ZombieDropBase) -> void:
	var zombie := piece.zombie # 初次记下水位后不再依赖角色。
	if not is_instance_valid(zombie) or not is_instance_valid(piece.drop_body) or not is_instance_valid(zombie.shadow):
		return
	var item := Fall.new() # 仅在真实脱落时挂入。
	item.piece = piece
	item.line = zombie.shadow.to_global(Vector2(.0,zombie.swim_box_component.waterline_offset)).y
	if wakes.props.armor(piece,item.line):
		return
	item.radius = 16. if piece.velocity.y< -66. else 6.4
	item.mask = ShaderMaterial.new()
	item.mask.shader = SINK
	item.mask.set_shader_parameter(&"line",item.line)
	for part: Node in piece.drop_body.get_children(): # 未使用独立特效的原生图层共用这一条水线。
		if part is Sprite2D and part.material==null and not part.use_parent_material:
			part.material = item.mask
	falling.append(item)

## 逐个核对原生零件的实际过水位置，在同一落点产生水晕、零星飞沫和气泡。场外清退不补发事件。
func _immerse() -> void:
	for i: int in range(falling.size()-1,-1,-1): # 已清退或完全消失时直接摘除追踪。
		var item := falling[i] # 仍在下落的视觉物件。
		if not is_instance_valid(item.piece) or not is_instance_valid(item.piece.drop_body) or not item.piece.is_inside_tree():
			falling.remove_at(i)
			continue
		var core := item.piece.drop_body.global_position # 由原生重力与当前朝向决定。
		var depth := core.y-item.line # 逻辑像素。
		item.mask.set_shader_parameter(&"seconds",clock)
		item.mask.set_shader_parameter(&"evening",stream.optics.sky.y)
		if not item.landed and depth>= -item.radius and item.piece.velocity.y>=0.:
			item.landed = true
			var p := _project(Vector2(core.x,item.line)) # 与所在行一致。
			var force := item.radius/16. # 较大物体抬起第二层水冠。
			stream.surface.splash(p,.27+.31*force,.41+.32*force,3+roundi(5.*force),item.radius*.006)
			stream.surface.exhale(p,1+roundi(3.*force),.71)
		if depth>item.radius:
			item.piece.modulate.a = minf(item.piece.modulate.a,1.-smoothstep(item.radius,item.radius+29.,depth))
		if depth>item.radius+29. or item.piece.landed:
			falling.remove_at(i)

## [param zombie] 的脚下水线，和原生游泳组件定位一致。
func _foot(zombie: Zombie000Base) -> Vector2:
	return _project(_water_pixel(zombie))

## 取得 [param zombie] 当前泳姿或影子尚未出现时的世界脚点，供水面和倒影共用。
func _water_pixel(zombie: Zombie000Base) -> Vector2:
	return zombie.shadow.to_global(Vector2(0.,zombie.swim_box_component.waterline_offset)) if is_instance_valid(zombie.shadow) else zombie.global_position

## 真实水域的 [param touching] 边沿，按 [param zombie] 的入水速度和物种区分小波、重跳和出水。
func _contact(touching: bool, zombie: Zombie000Base) -> void:
	if not is_instance_valid(zombie) or not zombie.is_inside_tree() or zombie.is_death:
		return
	var identity := zombie.get_instance_id() # 退出和死亡可能先后到达。
	var point := _foot(zombie) # 当时脚点。
	if touching:
		if visitors.has(identity):
			return
		swimming[identity] = point
		visitors[identity] = weakref(zombie)
		wakes.arrive(zombie)
		var heavy := zombie.zombie_type in [CharacterRegistry.ZombieType.Z012Snorkle,CharacterRegistry.ZombieType.Z015Dolphinrider] # 跳水的抛散更高。
		stream.surface.splash(point,1.38 if heavy else .89,1.52,22 if heavy else 11,.184)
		stream.surface.exhale(point+Vector2(.21,.147),5 if heavy else 3,1.18 if heavy else .86)
	elif visitors.has(identity):
		_forget(identity)
		stream.surface.splash(point,.62,.93,7,.13)

## [param value] 是实际扣血，[param wave] 留在战斗记账里。[param zombie] 被击中时掀起小的水线。
func _hit(value: int, wave: int, zombie: Zombie000Base) -> void:
	if value<=0 or clock-last_hit<.125 or not is_instance_valid(zombie) or not visitors.has(zombie.get_instance_id()):
		return
	last_hit = clock
	wakes.bump(zombie.get_instance_id())
	stream.surface.ripple(_foot(zombie),.15,.48,.07)

## [param zombie] 在水中消失时只产生一次回流，随后退出尾迹列表。
func _lost(zombie: Zombie000Base) -> void:
	if not is_instance_valid(zombie) or not visitors.has(zombie.get_instance_id()):
		return
	_forget(zombie.get_instance_id())
	var p := _foot(zombie) # 最后一次有效水线。
	stream.surface.splash(p,.92,1.23,11,.16)
	stream.surface.exhale(p,6,1.18)

## [param zombie] 引爆玩偶匣时的热反光仍由溪面对其响应。
func _jack(zombie: Zombie000Base) -> void:
	var p := _foot(zombie) # 真实爆心。
	stream.surface.ignite(p,1.2)
	stream.surface.splash(p,1.54,2.15,22,.18)

## 在 [param visitor] 的真实潜泳姿态下，从 [param p] 后方冒出一小串气泡。每个 [param identity] 各有呼吸节奏。
func _dive(visitor: Zombie000Base, p: Vector2, identity: int) -> void:
	if visitor.curr_be_attack_status!=Zombie000Base.E_BeAttackStatusZombie.IsDownPool:
		if submerged.erase(identity):
			stream.surface.splash(p,.457,.827,4,.193)
		return
	if not submerged.has(identity):
		stream.surface.exhale(p+Vector2(.223,.092),6,1.08)
		stream.surface.ripple(p,.52,.981,.13)
	elif clock<submerged[identity]:
		return
	else:
		stream.surface.exhale(p+Vector2(.262,-.019),3,.87)
	submerged[identity] = clock+1.617+.826*(.5+.5*sin(p.y*12.+clock))

## 同步退出 [param identity] 对应的局部索引。
func _forget(identity: int) -> void:
	wakes.leave(identity)
	visitors.erase(identity)
	swimming.erase(identity)
	submerged.erase(identity)

## [param trophy] 已由战场发出，抛物线时长为 [param duration] 个游戏秒。
func catch_trophy(trophy: Trophy, duration: float) -> void:
	cup = trophy
	received = false
	arrival = duration

## 在原生奖杯动画的最后一拍落入睡莲。按 [param delta] 真实秒数和游戏倍速估算落定时间。
func _trophy(delta: float) -> void:
	if not is_instance_valid(cup) or cup.trophy_button.disabled:
		if received:
			stream.drift.release()
			stream.surface.ripple(landing,.62,1.846,.25)
			received = false
		cup = null
		return
	arrival -= delta*Engine.time_scale
	if arrival>0.:
		return
	if not received:
		received = true
		landing = stream.optics.footprint(cup.get_global_transform_with_canvas().origin+Vector2(0.,28.))
		stream.drift.receive(landing)
		stream.surface.splash(landing,.98,1.67,24,.362)
	stream.surface.trace(landing,.94+.142*sin(clock*3.1),false)

## 阳光落稳后照亮水面，收取时留下一道短暂的余波。消失的阳光由原生节点自行回收。
func _sunlight() -> void:
	for child: Node in game.suns.get_children(): # 头顶掉落和向日葵产物走相同路径。
		var sun := child as Sun # 不处理其他特效。
		if not is_instance_valid(sun):
			continue
		var id := sun.get_instance_id() # 只在稳定后记录。
		if sun.collected:
			if resting.has(id):
				stream.surface.ripple(resting[id],.255,.678,.079)
				resting.erase(id)
			continue
		if is_instance_valid(sun.spawn_sun_tween) and sun.spawn_sun_tween.is_running():
			continue
		var point := _project(sun.global_position+Vector2(0.,11.)) # 稍低于阳光核心的触水点。
		if not resting.has(id):
			stream.surface.ripple(point,.33,.84,.057)
			sun.tree_exiting.connect(_dim.bind(id),CONNECT_ONE_SHOT)
		resting[id] = point
		var power := sun.modulate.a*(.83+.087*sin(clock*3.1+point.x)) # 与原生淡出动画同步。
		stream.surface.trace(point,power,false)

## [param identity] 对应的 [param leaf] 真正退场才回收记录。移动格子时会短暂离树，次帧再检查。
func _leaf_gone(identity: int, leaf: WeakRef) -> void:
	var plant := leaf.get_ref() as Plant017LilyPad # 物理换格后仍存活的实例保留原行程。
	if is_instance_valid(plant) and plant.is_inside_tree() and not plant.is_queued_for_deletion():
		plant.tree_exited.connect(_leaf_gone.bind(identity,leaf),CONNECT_DEFERRED|CONNECT_ONE_SHOT)
	else:
		sunlight_at.erase(identity)

## [param pad] 漂过两格后在 [param p] 凝出一粒普通阳光，提前一小段点亮叶缘。只走原有拾取和自动收集规则。
func _glint(pad: Plant017LilyPad, p: Vector2) -> void:
	var identity := pad.get_instance_id() # 已领过的叶子用无穷大标记，直到退场。
	var left: float = sunlight_at.get(identity,INF) # 剩余里程，单位为像素。
	left -= channel.distance
	if left>12. or pad.is_death or game.main_game_progress!=MainGameManager.E_MainGameProgress.MAIN_GAME:
		return
	if left>.0:
		stream.surface.trace(p,.71*(1.-smoothstep(.0,12.,left)),false)
		return
	if get_tree().paused or stream.passage>=.0 or game._round_end_claimed:
		return
	sunlight_at[identity] = INF
	if pad.global_position.x>Channel.CLEAR_WATER.y+33.:
		return
	var pearl := SceneRegistry.SUN.instantiate() as Sun # 一次一颗，不直接加阳光，不产生局外收益。
	pearl.init_sun(25,game.suns.to_local(pad.global_position+Vector2(6.,-15.)))
	game.suns.add_child(pearl)
	var arc := pearl.create_tween() # 从叶缘弹起后落到下游。
	arc.tween_property(pearl,"position:y",-37.,.37).as_relative().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	arc.tween_property(pearl,"position:y",35.,.48).as_relative().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	pearl.spawn_sun_tween = pearl.create_tween().set_parallel()
	pearl.spawn_sun_tween.tween_subtween(arc)
	pearl.spawn_sun_tween.tween_property(pearl,"position:x",35.,.85).as_relative()
	pearl.spawn_sun_tween.finished.connect(pearl.on_sun_tween_finished)
	stream.surface.ripple(p,.299,.711,.241)

## 超时消失的 [param id] 不产生收取水波。
func _dim(id: int) -> void:
	resting.erase(id)

## 保留 [param cell] 上原生禁种逻辑、阶段和计时器。用旋流代替停留在固定水位的旧坑洞图。
func _maelstrom(cell: PlantCell) -> void:
	var crater := cell.crater # 格子漂出画面时由移动网格统一回收。
	if not is_instance_valid(crater.curr_crater_0):
		return
	crater.hide()
	var p := _project(_pad_position(cell)) # 旋流中心随地块位移。
	stream.surface.trace(p,1. if crater.curr_crater_0.visible else .64,true)
	stream.drift.anchor(p,.432)

## 仅在开始降落的 [param choose] 帧挑选一片空睡莲，之后始终跟着原来这一片。
## [param direction] 是飞来的朝向，选在眼睛后面靠近叶脉的半边。无落脚点时返回无穷。
func _perch(choose: bool, direction: float) -> Vector2:
	if stream.visiting:
		perch = null
		return Vector2.INF
	if choose:
		perch = null
		var best := INF # 取景中央略偏上游，留出停歇和下漂的时间。
		for cell: PlantCell in cells: # 每趟只在选落点时找一次。
			var leaf := cell.get_support_plant() as Plant017LilyPad # 只选本场景真实种下的睡莲。
			if leaf==null or cell.living_plants(true).size()!=1:
				continue
			var pin := leaf.get_global_transform_with_canvas().origin # 逻辑画面的当前叶心。
			if not Rect2(83.,133.,796.,441.).has_point(pin):
				continue
			var d := pin.distance_squared_to(Vector2(474.,324.)) # 偏好焦线附近的叶面。
			if d<best:
				best = d
				perch = leaf
	if not is_instance_valid(perch) or not perch.is_inside_tree() or perch.is_death or not is_instance_valid(perch.plant_cell):
		return Vector2.INF
	var seat := perch.plant_cell # 植株移走、被铲掉或叶面已有人时立即离去。
	if seat.get_support_plant()!=perch or seat.living_plants(true).size()!=1:
		return Vector2.INF
	var blade := perch.get_node_or_null(^"Body/BodyCorrect/Anim_idle") as Sprite2D # 跟随承托动画中叶面自己的挤压和旋转。
	if blade==null or not blade.is_visible_in_tree():
		return Vector2.INF
	var local := blade.get_rect() # 对不同宽高的转职外观也保留相对停栖位置。
	var foot := local.position+local.size*Vector2(.51-.129*direction,.438) # 位置略偏向飞来的那一侧。
	return _project(blade.to_global(foot))

## 用 [param delta] 更新视觉时间。只对已种睡莲和仍在水里的单位收集接触，尾流按距离触发。
func _collect(delta: float) -> void:
	clock += delta
	glass.begin(delta)
	var canvas := game.get_canvas_transform() # 这一组脚点共用同一个相机变换。
	wakes.begin(delta)
	if not flames.is_empty():
		_combust()
	if not falling.is_empty():
		_immerse()
	_sunlight()
	if cup!=null or received:
		_trophy(delta)
	for cell: PlantCell in cells: # 空水面不做昂贵投影。
		if is_instance_valid(cell.crater):
			_maelstrom(cell)
		var pad := cell.get_support_plant() # 移动时始终信任原生格子。
		if not is_instance_valid(pad):
			continue
		var pin := canvas*(pad.global_position-Vector2(0.,9.)) # 原画水线。
		var p := stream.optics.footprint(pin) # 含待机浮动的叶面。
		stream.surface.shade(p,Vector2(.371,.321),.91)
		stream.drift.anchor(p,.382)
		if pad is Plant017LilyPad:
			_glint(pad,p)
		glass.cast(pin,p,false)
	for identity: int in visitors.keys(): # 允许角色换行、替换及预览直接结束。
		var visitor := visitors[identity].get_ref() as Zombie000Base # 不持有死亡实体。
		if not is_instance_valid(visitor) or not visitor.is_inside_tree() or visitor.is_death:
			_forget(identity)
			continue
		var pin := canvas*_water_pixel(visitor) # 角色游动后的实际画布脚点。
		var p := stream.optics.footprint(pin) # 溪面点供所有水花、阴影与漂浮物共用。
		wakes.swim(visitor,p,delta) # 当前脚点。
		stream.surface.shade(p,Vector2(.294,.226),.77)
		stream.drift.anchor(p,.301)
		glass.cast(pin,p,true)
		if visitor is Zombie012Snorkle:
			_dive(visitor,p,identity)
		if p.distance_squared_to(swimming[identity])>.026:
			swimming[identity] = p
			stream.surface.ripple(p,.227,.685,.135)
	glass.expose(stream.surface)
	landing_marks.advance(clock)
