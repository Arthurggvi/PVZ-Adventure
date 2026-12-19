## 空中飞人僵尸。复用蹦极的追格、雨伞、落地、受击和撤场接口，下降轴改为倒挂秋千。
extends Zombie021Bungi

## 为同一原株选择合法新格并抛投。
const Toss := preload("res://scripts/character/zombie/carnival/plant_toss.gd")
## 分格原画层。
const PlayerCels := preload("res://scripts/character/zombie/carnival/performer.gd")
## 倒挂、抓握、回抛、扑空及被顶飞的十二格原画。
var _ink := load("res://assets/adventure/carnival/rush/flyer.webp") as Texture2D
## 开闸时的铜铃和绳索受力。
const DESCEND := preload("res://assets/adventure/carnival/rush/rigging.ogg")
## 白手套合拢的响指和甩出声。
const CATCH := preload("res://assets/adventure/carnival/rush/snatch.ogg")
## 每格的横杆中心相对脚底、两侧挂点半间距。以原画像素计量，不反推精灵边界。
const PINS := [
	Vector3(9,-161,67),Vector3(3,-141,67),Vector3(1,-214,58),Vector3(12,-216,58),
	Vector3(0,-215,58),Vector3(0,-178,58),Vector3(-1,-188,58),Vector3(10,-187,64),
	Vector3(0,-196,59),Vector3(4,-148,63),Vector3(0,-209,57),Vector3(72,-159,65),
]
## 正常尺寸的图集像素到场景坐标换算。
const UNIT := 0.54
## 目标正上方最低的座杆位置。
const REST := Vector2(0,-137)
## 相对于原目标格的挂点。每次入场选择同侧台梁，绳子不横贯整块棋盘。
var _hanger := Vector2.ZERO
## 横杆动画取样点。
var _bar := REST
## 横杆实际的两个绳端。
var _left := Vector2.ZERO
## 横杆右绳端。
var _right := Vector2.ZERO
## 下降轴当前游戏秒，末端为两秒。
var _in := 0.0
## 离场和挥臂经过的游戏秒。
var _out := 0.0
## 从哪个侧台入画。
var _wing := 1.0
## 抛出方向，正值为右。
var _pitch := -1.0
## 本轮是否成功搬动原株。
var _flung := false
## 已经没有落点时，手里只挂原生偷取的视觉副本。
var _bundle: Node2D
## 将伞弹回去时要保持拦截发生处的初始高度。
var _exit_bar := REST
## 原画节点。
var _paper: PlayerCels
## 脚下圆影原始比例。
var _disc := Vector2.ONE

## 展示和战斗用同一身体。隐藏原垂直绳索，禁用只有直落才适用的旧夹取方法轨。
func _ready() -> void:
	super()
	$AnimationTree.active = false
	_paper = PlayerCels.new()
	_paper.dress(self,_ink,320.0*UNIT,-1)
	if is_show:
		_paper.pose(0)
	else:
		set_process(true)
		_paper.hide()

## 有既定目标时遵循导演的分配。自然刷新优先本行植物，空行取其他有植物的行，空场也按时谢幕。
func ready_norm() -> void:
	if not _has_target_cell():
		plant_cell = _choose()
	skip_spawn_warning = true
	linger_seconds = .96
	if _has_target_cell():
		global_position = plant_cell.get_spawn_global_position()
		var camera := get_canvas_transform() # 用当前局可视宽度选择从哪侧架入场。
		var center := camera.affine_inverse()*get_viewport_rect().get_center() # 镜头中心的世界横坐标。
		_wing = -1.0 if global_position.x < center.x else 1.0
		_hanger = to_local(Vector2(global_position.x,camera.affine_inverse().origin.y - 26.0))
	super()
	_disc = shadow.scale
	shadow.hide()
	z_as_relative = false
	z_index = 275
	SoundManager.play_world_sfx(DESCEND,self,global_position,-6,1.0,&"carnival_cord",true,2)

## 找一格可实际落手的目标，避免多个飞人重复报名。只读取本场实例。
func _choose() -> PlantCell:
	var game: MainGameManager = Global.main_game # 此时已入树，尚未计入行容器。
	var taken := {} # 未离场的蹦极演员已认领的格。
	for actor: Zombie000Base in game.zombie_manager.all_zombies_1d: # 同一帧连续生成也依次登记。
		if actor is Zombie021Bungi and is_instance_valid(actor) and not actor.is_death and not actor._is_raising:
			taken[actor.plant_cell] = true
	var choices: Array[PlantCell] = [] # 同一行优先，保持自然刷怪分布。
	var other: Array[PlantCell] = [] # 行上没有合格目标时再跨行。
	for cell: PlantCell in game.board.cells(): # 以植株主格为唯一地址。
		if taken.has(cell) or not game.zombie_manager.is_lane_open(cell.combat_lane):
			continue
		var plant := cell.get_bungi_target() # 与正式蹦极相同的层级与隐藏判定。
		if plant == null or plant.plant_cell != cell or not plant.phase_allows_hit():
			continue
		if cell.combat_lane == lane:
			choices.append(cell)
		else:
			other.append(cell)
	if not choices.is_empty():
		return choices.pick_random()
	if not other.is_empty():
		return other.pick_random()
	return game.board.nearest_cell(global_position,lane)

## [param _height_sample] 为蹦极给出的垂直位置，改按同一条轴的时码算出摆角；近地时复用雨伞的拦截判定。
func _apply_descent_height(_height_sample: float) -> void:
	if not _can_continue_descent() or not is_instance_valid(_drop_tween):
		return
	_in = _drop_tween.get_total_elapsed_time()
	var t := clampf((_in-.33)/1.12,0.0,1.0) # 先预告再斜切进入，落地前迅速收绳。
	var angle := -_wing*1.48*(1.0-smoothstep(0.0,1.0,t)) # 两点间用定长摆臂。
	_bar = _hanger+(REST-_hanger).rotated(angle)
	if _in > 1.45:
		_bar += Vector2(-_wing*17.0,-5.0)*sin(PI*(_in-1.45)/.55)
	super(_descent_ground_y-minf(600.0,maxf(REST.y-_bar.y,absf(_bar.x)*.4)))

## 原生到地和等候计时结束才合拢手套。[param delta] 是游戏秒，离场不再领取植物。
func _process(delta: float) -> void:
	if is_show or is_death or is_queued_for_deletion():
		return
	if is_grab and not _is_raising:
		body.z_index = 0
		raise_start()
	if _is_raising:
		_out += delta*action_rate()
		var u := clampf((_out-Toss.WIND)/.86,0.0,1.0) # 挥臂结束后摆离棋盘。
		var a := -_wing*1.83*smoothstep(0.0,1.0,u) # 收回同侧吊点。
		_bar = _hanger + (_exit_bar-_hanger).rotated(a)
		if is_umbrella_raise:
			_bar.y -= 90.0*minf(1.0,_out/.18)
		if u >= 1.0:
			retire_from_battle()
			return
		if is_instance_valid(_bundle):
			_bundle.position = _bar-REST + Toss.grip(minf(_out,.25),_pitch)
	shadow.visible = _in>.25 and _out<.64
	shadow.scale = _disc*clampf(1.0-absf(_bar.y-REST.y)/310.0,.34,1.0)
	queue_redraw()

## 伞叶在最后贴近时仍可拦截。拒绝按垂直动画直接消失，腾出整拍让观众看清落空的表情。
func be_umbrella_leaf() -> void:
	if is_umbrella_raise or _is_raising or is_death:
		return
	super()
	raise_start()

## 先终止入场所有权，避免换行或受击回调重复触发。强行撤场和倒向玩家时不拿植物。
func raise_start() -> void:
	if _is_raising or is_death or is_queued_for_deletion():
		return
	var catch_allowed := is_grab and not is_hypno and not is_umbrella_raise and _sync_target_cell() # 手套落在实际目标上。
	_is_raising = true
	_exit_bar = _bar
	set_physics_process(false)
	_stop_drop_tween()
	hurt_box_component.disable_component(ComponentNormBase.E_IsEnableFactor.Character)
	if catch_allowed:
		bungi_plant_cell(plant_cell)
	if not _flung and not is_instance_valid(_bundle) and (catch_allowed or is_umbrella_raise):
		_paper.stumble(&"canopy" if is_umbrella_raise else &"fumble",_exit_bar+Vector2(0,4 if is_umbrella_raise else 49))
	_finish_steal()

## 对 [param target_cell] 的当前住户只尝试一次。如具备合法空格，沿用原株整个战斗状态；否则调用正式掳走接口。
func bungi_plant_cell(target_cell: PlantCell) -> void:
	if not is_instance_valid(target_cell) or is_hypno or is_death:
		return
	var plant := target_cell.get_bungi_target() # 不能取走已经铲掉、隐匿或免伤的对象。
	if not is_instance_valid(plant) or not plant.phase_allows_hit() or plant.is_being_relocated:
		return
	var destination := Toss.vacancy(target_cell,plant) # 以合手时的合法性为准。
	if destination != null:
		_pitch = 1.0 if destination.get_spawn_global_position().x >= global_position.x else -1.0
		_flung = Toss.fling(target_cell,plant,destination)
	else:
		_bundle = target_cell.be_bungi()
		if is_instance_valid(_bundle):
			_bundle.reparent(self)
			_bundle.position = Vector2.ZERO
			signal_plant_stolen.emit(target_cell)
	if _flung or is_instance_valid(_bundle):
		SoundManager.play_world_sfx(CATCH,self,global_position,-5,1.0,&"carnival_throw",true,2)

## 受击被击落也要注销悬吊，不给目标留一个悬空领取者。
func character_death() -> void:
	_finish_steal()
	super()

## [param paper] 的画格绑定横杆中心，两颗红球是真正的绳端。[param _dt] 已在入场轴或离场轴计入。
func carnival_pose(paper: PlayerCels, _dt: float) -> void:
	if is_show:
		return
	if _in < .25 and not _is_raising:
		return
	paper.show()
	var frame_no := _drawing(paper.clock) # 表演进度只取独立原画。
	var pin: Vector3 = PINS[frame_no] # 以身体底边为参考的红球中心。
	var tilt := (_bar-_hanger).angle()-PI*.5 # 横杆垂直于绳索，下方挂着重心。
	var facing := 1.0 # 预备投向右时将惯用的抛出姿势翻面。
	if _flung and (frame_no==6 or frame_no==7):
		facing = -_pitch
	elif not _is_raising and frame_no<2:
		facing = _wing
	var offset := Vector2(pin.x*facing,pin.y).rotated(tilt)*UNIT # 横杆跨帧位置连续。
	paper.pose(frame_no,_bar - offset,tilt,Vector2(facing,1.0))
	_left = _bar-Vector2.RIGHT.rotated(tilt)*pin.z*UNIT
	_right = _bar+Vector2.RIGHT.rotated(tilt)*pin.z*UNIT

## 根据 [param clock] 在抓住、扑空、被伞弹开三种回摆中取帧；落点轮换两拍伸手。
func _drawing(clock: float) -> int:
	if not _is_raising:
		if _in < .91:
			return 0
		if _in < 1.32:
			return 1
		if _in < 1.68:
			return 3
		if _in < 1.98 or int(clock*4.0)%3 == 0:
			return 2
		return 4
	if is_umbrella_raise:
		return 9 if _out < .22 else (10 if _out < .55 else 11)
	if _flung:
		if _out < .13:
			return 5
		if _out < .30:
			return 6
		return 7 if _out < .53 else 1
	if is_instance_valid(_bundle):
		return 5 if _out < .15 else 6
	return 8 if _out < .46 else 11

## 两根绳的长度与膝弯位置相符。脚下收拢的两弧表示拇指与食指，消失时正好落手。
func _draw() -> void:
	if is_show or not is_instance_valid(_paper):
		return
	if not _is_raising:
		var d := 43.0 - minf(_in/2.0,1.0)*11.0 # 抓取范围始终只占一格。
		draw_set_transform(Vector2(0,-24),0,Vector2(1,.62))
		for sign_x: int in [-1,1]: # 手指从左右向中心夹紧，留空格心。
			var a := 0.0 if sign_x>0 else PI # 开口方向。
			draw_arc(Vector2.ZERO,d,a-1.07,a+1.07,20,Color("490934"),8.0,true)
			draw_arc(Vector2.ZERO,d,a-1.06,a+1.06,20,Color("ffb2cf"),4.5,true)
		draw_set_transform(Vector2.ZERO)
	if not _paper.visible:
		return
	for side: int in [-1,1]: # 明暗两道色线构成绳芯。
		var hook := _hanger + Vector2.RIGHT*29.0*side # 上端挂点。
		var end := _left if side<0 else _right # 下端跟随本格金杆。
		draw_line(hook,end,Color("301330e3"),4.5,true)
		draw_line(hook,end,Color("edc498cf"),1.5,true)
