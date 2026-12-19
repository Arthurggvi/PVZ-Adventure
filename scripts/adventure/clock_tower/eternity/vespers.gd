## 第十三刻。升降台沿钟井经过一扇只在续战时翻印的闸门，镜头两侧的阵型和时钟都留在实景里。
extends AdventurePhasePresentation

## 控制器等闸门放行才会发出第一波。跳过与完整观看共用末帧。
signal finished
## 机台从正上方转向低视角时结束旧排的战斗投影。
signal entering
## 仅请战场重绘外观，不推进攻击、折叠、冷却或植物的局部时间。
signal drive(delta: float)
## 机械层与背景层的两个真实相机。
const Tower := preload("res://scripts/adventure/clock_tower/tower.gd")
## 承托在甲板上的活体画像。
const Cameos := preload("res://scripts/adventure/clock_tower/cameos.gd")
## 只读当前承台与地块的对应关系。
const Machine := preload("res://scripts/adventure/clock_tower/turntable.gd")
## 与井口终钟共用齿形和铭文的五组门体。
const Rig := preload("res://scripts/adventure/clock_tower/eternity/rig.gd")
## 从松开第一根悬索到相机复位的墙钟秒数。
const DURATION := 6.67
## 接管过场时禁用悬停，离开时由战斗统一接管。
var game: MainGameManager
## 正在运行的台架与天幕。
var tower: Tower
## 保留玩家的真实植物帧。
var riders: Cameos
## 读取正在翻动的模块。
var machine: Machine
## 在 HUD 上方复用战斗现有的三维合成结果。
var plate := ColorRect.new()
## 闸门近处的六次咬合与实际齿根对应。跳过时短淡出，避免切断声波。
var latch := AudioStreamPlayer.new()
## 过梁和齿轮所属的统一坐标系。
var gate: Rig
## 走过一个 1/13 周期的主动盘。
var drive_wheel: MeshInstance3D
## 左右从动轮的相位相差半齿。
var pair: Array[MeshInstance3D] = []
## 固定的旧时标。
var number: MeshInstance3D
## 由棘爪翻到正面的新刻线。
var mark: MeshInstance3D
## 上一位音乐持有者的处理方式。退出和跳过都要归还。
var bus_mode: Node.ProcessMode
## 保证最后一具断轴残骸的井壁回声在换室时结束。
var acoustics: Node
## 归还战斗声部的暂停方式。
var effects_mode: Node.ProcessMode
## 负值表示没有接管画面。
var age := -1.
## 记住梁后方的环境是否已经完成交接。
var passed := false

## 绑定 [param host] 的续战阶段、[param scene] 的实际镜头、[param people] 的临时画布和 [param assembly] 的当前阵型。
## [param ambience] 仅持有设备声部，不接管世界音频。
func mount(host: MainGameManager, scene: Tower, people: Cameos, assembly: Machine, ambience: Node) -> void:
	acoustics = ambience
	game = host
	tower = scene
	riders = people
	machine = assembly
	layer = 59
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process_input(false)
	set_process(false)
	add_child(latch)
	latch.stream = preload("res://assets/adventure/clock_tower/audio/thirteenth.ogg")
	plate.material = tower.output
	add_child(plate)
	plate.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	plate.hide()

## 确认 [param phase] 为噩梦时，原场景仍保有完整的七阶承台。其他阶段直通。
func prepare_phase(phase: StagePhaseDefinition) -> bool:
	return age<.0 and (phase.kind!=StagePhaseDefinition.Kind.NIGHTMARE or (
		is_instance_valid(tower.lens) and machine.cells.size()==Tower.Deck.COUNT))

## 只在会话已经提交 [param phase] 后运转。外层续战控制器持有暂停令牌。
func play_phase(phase: StagePhaseDefinition) -> void:
	if phase.kind!=StagePhaseDefinition.Kind.NIGHTMARE or DisplayServer.get_name()=="headless":
		return
	game.hand_manager.curr_hm_status = HandManager.E_HandManagerStatus.Null
	game.hand_manager.curr_plant_cell = null
	gate = Rig.new(tower.lift.pivot)
	gate.surface.shader = preload("res://shaders/adventure/clock_tower/bellmetal.gdshader")
	gate.surface.set_shader_parameter("outer",true)
	gate.surface.set_shader_parameter("lintel",true)
	gate.put(gate.root,"night_lintel")
	drive_wheel = gate.put(gate.root,"night_drive")
	for side: float in [-1.,1.]: # 从轮节圆贴合主轮，轴心距不随动作改变。
		pair.append(gate.put(gate.root,"night_follower",Vector3(4.86*side,.0,.0)))
	number = gate.put(gate.root,"night_twelve",Vector3(.0,.0,.891),Basis.IDENTITY,1.111)
	mark = gate.put(gate.root,"night_extra",Vector3(1.159,.0,.717),Basis.IDENTITY,1.111)
	entering.emit()
	effects_mode = acoustics.process_mode
	acoustics.process_mode = Node.PROCESS_MODE_ALWAYS
	bus_mode = SoundManager.bgm_play.process_mode
	SoundManager.bgm_play.process_mode = Node.PROCESS_MODE_ALWAYS
	riders.cross_bridge(tower.lift.motion,machine.cells,true)
	passed = false
	age = .0
	latch.bus = tower.resonator.works_bus if tower.resonator.works_bus!=&"" else SoundManager.spatial_sfx_bus(SoundManager.SFXSpace.DISTANT)
	latch.volume_db = -6.82
	latch.play()
	plate.show()
	set_process_input(true)
	set_process(true)
	_focus()
	await finished

## 暂停中以 [param delta] 去掉加速档，钟门的重音与画面保持在同一秒格。
func _process(delta: float) -> void:
	age += delta/maxf(.001,Engine.time_scale)
	if age>=DURATION:
		_finish()
		return
	if age>=2.68:
		_pass()
	drive.emit(delta)
	_focus()

## 梁体盖满前景以后才换室。穿过内侧时使用下一曲的首拍。
func _pass() -> void:
	if passed:
		return
	passed = true
	game.refresh_battle_bgm()

## 过梁从头顶压下，棘轮完成一次进位再向脚下退出。推轨跟随台架，远室在放行后先向上露出穹顶。
func _focus() -> void:
	var enter := smoothstep(.0,1.848,age) # 从战斗俯角推到门闸正前。
	var leave := smoothstep(4.012,DURATION,age) # 背景与近景精确交回同一组战斗机位。
	var near_gate := enter*(1.-leave) # 只有贴近闸面时视线才接近水平。
	var orbit := -.126*sin(PI*enter)+.071*sin(PI*leave) # 进出主轴的惯性弧线。
	var view := Tower.Deck.camera(lerpf(Tower.Deck.PITCH,.142,near_gate),orbit,lerpf(Tower.Deck.DISTANCE,47.253,near_gate)) # 升降台相机。
	view.origin.y += 2.924*near_gate
	tower.lens.transform = view
	riders.project(tower.lift.motion,view)
	if passed:
		tower.far_camera.rotation.x += .137*(1.-leave)
		tower.far_camera.position.y -= 3.86*(1.-leave)
	else:
		tower.far_camera.rotation.x += .171*enter
		tower.far_camera.rotation.y += orbit*.628
	var first := smoothstep(.172,1.977,age) # 上端止挡。
	var last := smoothstep(3.136,4.779,age) # 下端止挡。
	var stop := maxf(.0,age-1.889) # 传动链吸收制动力后的短尾振。
	var shake := .083*sin(stop*21.)*exp(-9.3*stop) # 只作用在吊装的梁体上。
	gate.root.position = Vector3(.0,7.236+30.*(1.-first)-29.*last-shake,30.162)
	var release := smoothstep(1.822,3.134,age) # 六齿前进一格，走完 78 齿的十三分之一。
	var turn := TAU/13.*release # 主轴角度。
	drive_wheel.rotation.z = turn
	pair[0].rotation.z = -turn*2.
	pair[1].rotation.z = -turn*2.+PI/39.
	number.position.x = -.308*smoothstep(2.006,2.438,age)
	mark.rotation.y = PI*(1.-smoothstep(2.322,2.704,age))
	var hit := exp(-absf(age-2.707)*8.62) # 末齿翻正时反射一线天光。
	gate.surface.set_shader_parameter("revelation",Vector3(age,.274+.562*release,.251*hit))

## 忽略上一层确认操作的尾部。按下 [param event] 后跳至放行状态并吞掉本次输入。
func _input(event: InputEvent) -> void:
	if age<.304 or not event.is_pressed() or event.is_echo():
		return
	if event is InputEventMouseButton or event is InputEventKey or event is InputEventScreenTouch or event is InputEventJoypadButton:
		get_viewport().set_input_as_handled()
		_finish()

## 还原相机后才交还输入。如果承台正在折叠，植物继续留在真实深度中。
func _finish() -> void:
	set_process_input(false)
	set_process(false)
	_pass()
	drive.emit(.0)
	if latch.playing:
		var fade := create_tween().set_ignore_time_scale(true) # 快进后保留齿轮在井内的短尾音。
		fade.tween_property(latch,"volume_db",-63.,.164)
		fade.tween_callback(latch.stop)
	gate.root.hide()
	gate.root.queue_free()
	gate = null
	pair.clear()
	riders.cross_bridge(tower.lift.motion,machine.cells)
	plate.hide()
	SoundManager.bgm_play.process_mode = bus_mode
	acoustics.process_mode = effects_mode
	age = -1.
	finished.emit()

## 过场中直接退关也要归还音乐的暂停语义。
func _exit_tree() -> void:
	if age>=.0 and is_instance_valid(acoustics):
		acoustics.process_mode = effects_mode
	if age>=.0 and is_instance_valid(SoundManager.bgm_play):
		SoundManager.bgm_play.process_mode = bus_mode
