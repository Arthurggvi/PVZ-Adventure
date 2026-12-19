## 摄影师僵尸。取景框锁定同一行的三个实格。落地的相机只对自己拍最后一张，不再施加停火。
extends Zombie001Norm

## 动作图集的分格取样。
const PlayerCels := preload("res://scripts/character/zombie/carnival/performer.gd")
## 镁光灯下的短暂停火，宿主可独立死亡和换位。
const Dazzle := preload("res://scripts/character/zombie/carnival/dazzle.gd")
## 最后一张照片的独立快门与人物倒地。
const Photograph := preload("res://scripts/character/zombie/carnival/photofinish.gd")
## 快门半按时的测距和亮灯。
const FOCUS := preload("res://assets/adventure/carnival/rush/viewfinder.ogg")
## 站定、跟拍、冲印、收工。
var _ink := load("res://assets/adventure/carnival/rush/paparazzo.webp") as Texture2D
## 两次曝光之间的游戏秒数。
const PERIOD := 12.0
## 从举起相机到实际命中的预警时间。
const LEAD := 1.2
## 拍完被闪光晃到的反应时长。
const TAIL := .55
## 走一步顺便给镜头做表情，主要停留在走位关键姿势。
const WALK := [0,0,0,1,1,3,3,2,2,2,3,3,1]
## 从伸头、张嘴到咬合和嚼动。
const MUNCH := [8,8,9,9,9,10,10,11,11]
## 上一轮开始时的三格。击中时重读植物，以便临时转移或调换。
var _cells: Array[PlantCell] = []
## 当前装填倒数，按快门那一帧立即重置。
var _until := PERIOD
## 负数表示行进或进食，非负时为持续端机的秒数。
var _held := -1.0
## 原画与演员回报接口。
var _paper: PlayerCels
## 把真实取景区、闪光和测距提示画到植物上方。
@onready var _visor := Node2D.new()

## 在图鉴中抱着相机，入场才走动和计时。
func _ready() -> void:
	super()
	_paper = PlayerCels.new()
	_paper.dress(self,_ink,140,-1)
	_visor.z_as_relative = false
	_visor.z_index = 276
	_visor.draw.connect(_frame)
	add_child(_visor)
	_visor.hide()
	set_physics_process(not is_show)
	carnival_pose(_paper,0)

## 用 [param delta] 游戏秒更新快门。暂停、击飞和硬控不越过曝光点，拍摄时自己不走也不咬。
func _physics_process(delta: float) -> void:
	if is_death or is_queued_for_deletion() or retiring_from_battle:
		set_physics_process(false)
		_visor.hide()
		return
	if is_action_suspended() or speed_factor_product()<=0 or move_component.has_lane_shift():
		return
	var dt := delta*action_rate() # 不给行进加速重复乘一次摄影速度。
	_until -= dt
	if _held<0.0:
		if _until>LEAD:
			return
		_held = 0.0
		_take_frame()
		_lock(true)
		SoundManager.play_world_sfx(FOCUS,self,global_position,-6.5,1.0,&"measure_focus",true,2)
	else:
		_held += dt
	if _until<=0:
		_until += PERIOD
		_held = LEAD
		_fire()
	if _held>=LEAD+TAIL:
		_held = -1.0
		_lock(false)
		_cells.clear()
	_visor.visible = _held>=0 and _held<LEAD+.14
	if _visor.visible:
		_visor.queue_redraw()

## [param locked] 只持有当前演员的取景锁，保留冰冻、恐惧和换行门控。
func _lock(locked: bool) -> void:
	move_component.update_move_factor(locked,MoveComponent.E_MoveFactor.IsCharacter)
	attack_component.change_is_enabling(not locked,ComponentNormBase.E_IsEnableFactor.Character)

## 取迎面的三个实际格心。后排没站满也不会延伸到第四格。
func _take_frame() -> void:
	_cells.clear()
	var row: Array[PlantCell] = Global.main_game.board.row_cells(lane) # 行内从右向左，换边后反转。
	for i: int in row.size(): # 阻挡者所在格即第一格。
		var cell := row[row.size()-1-i if direction_x_root>0 else i] # 使用列序，投影和舞台纵深不改变选取。
		if (global_position.x-cell.get_spawn_global_position().x)*direction_x_root<=0:
			continue
		_cells.append(cell)
		if _cells.size()==3:
			break

## 闪光只命中框内实际存在的目标。魅惑后改拍对方演员，遵守各自的硬控抗性。
func _fire() -> void:
	SoundManager.play_world_sfx(Photograph.SNAP,self,global_position,-4.6,1.0,&"silver_snap",true,2)
	_paper.thump.emit(global_position,.28)
	var seen := {} # 同一株有多格占位时只产生一对残像。
	var scope := CombatHitScope.for_plant_attack(self) # 镜头朝向与施放方一致。
	if is_hypno:
		var board: BoardRuntime = Global.main_game.board # 只命中仍在三格之内的敌人。
		for actor: Zombie000Base in Global.main_game.zombie_manager.all_zombies_2d[lane]: # 退场与已死亡不再选中。
			if is_instance_valid(actor) and actor.combat_target_active() and scope.permits_target(actor) \
					and _cells.has(board.cell_at_ground_point(actor.global_position,lane)):
				AdventurePlantNegativeEffects.stun(actor, 2.0)
		return
	for cell: PlantCell in _cells: # 同一格有承托时也处理独立作战的上层植物。
		for plant: Plant000Base in cell.living_plants(true): # 曝光前一刻铲走的植物没有残留效果。
			if seen.has(plant) or plant.battle_hidden_from_zombies or plant.is_being_relocated or not scope.permits_target(plant):
				continue
			seen[plant] = true
			Dazzle.expose(plant,2.0)

## 临时换边取消尚未完成的一次对焦。保留已经射出的曝光。
func _on_hypnotized() -> void:
	super()
	if _held>=0.0 and _held<LEAD:
		_until = LEAD
		_held = -1.0
		_cells.clear()
		_visor.hide()
		_lock(false)

## [param paper] 为演员本体。[param _dt] 已由原画取样器用于累积走位与咀嚼时钟。
func carnival_pose(paper: PlayerCels, _dt: float) -> void:
	if is_death:
		return
	if _held>=0.0:
		var i := 4 if _held<.34 else (5 if _held<LEAD else (6 if _held<LEAD+.14 else 7)) # 先抬手，再蹲稳。
		var bump := sin(PI*minf(1.0,maxf(0,_held-LEAD)/.28)) # 闪亮时整个人向后坐。
		paper.pose(i,Vector2(8*bump,0),.14*bump)
	elif is_attack:
		var i: int = MUNCH[paper.exposure(.67,MUNCH.size())] # 伸长脖子的两张图把重心前移。
		paper.pose(i,Vector2(-8 if i==8 or i==10 else 0,0))
	elif is_show:
		paper.pose(0)
	else:
		paper.pose(WALK[paper.exposure(1.17,WALK.size())])

## 取景不盖住植物脸。四个角向内对焦，曝光时只在这三格展开一束奶油色闪光。
func _frame() -> void:
	if _held<0.0:
		return
	var t := clampf(_held/LEAD,0.0,1.0) # 硬控时停止收紧。
	var fire := _held>=LEAD # 只有真实曝光才亮整个狭窄的视锥。
	var glow := (1.0-smoothstep(LEAD,LEAD+.18,_held)) if fire else (.26+.63*t+.11*sin(_held*17)) # 灯泡忽暗忽明。
	var filament := Vector2(-61,-195) if _held<.34 else Vector2(-75,-178) # 原画里的灯丝相对脚底。
	if fire:
		filament = Vector2(-55,-205)
	var bulb := _visor.to_local(_paper.to_global(filament)) # 包括闪亮时向后的倾斜和原生缩放。
	var light := Color("fff5bd") if fire else Color("92fff6") # 冷色对焦，暖白曝光。
	for n: int in 3: # 光晕约束在灯泡周围。
		_visor.draw_circle(bulb,(8+7*n)*glow,Color(light,glow*(.48-.154*n)))
	_visor.draw_circle(bulb,2.0+5.0*glow,Color("fffde8"))
	if _cells.is_empty():
		return
	var a := _visor.to_local(_cells[0].get_spawn_global_position()) # 近端格右侧角。
	var b := _visor.to_local(_cells[-1].get_spawn_global_position()) # 远端格左侧角。
	var half := _cells[0].size.x*.46 # 每格真实宽度。
	var space := 6.0*(1-t) # 接近快门时缩到角落。
	var far := b-Vector2(half+space,34) # 远端高度覆盖整株，实判依旧依格。
	var near := a+Vector2(half+space,-34) # 同一行因坡度可能有高度差。
	if fire:
		var cone := PackedVector2Array([bulb-Vector2(0,6),far-Vector2(0,46),far+Vector2(0,42),bulb+Vector2(0,6)]) # 两侧边光略减。
		_visor.draw_polygon(cone,PackedColorArray([Color(light,.82*glow),Color(light,.46*glow),Color(light,.21*glow),Color(light,.82*glow)]))
	for side: int in [-1,1]: # 左右各两个取景器角标。
		for up: int in [-1,1]: # 角标只在边缘勾角。
			var c := (far if side<0 else near)+Vector2(0,up*(34+space)) # 格边。
			var elbow := PackedVector2Array([c-Vector2(side*16,0),c,c-Vector2(0,up*11)]) # 角标留空。
			_visor.draw_polyline(elbow,Color(Color("240c26"),glow),6.0,true)
			_visor.draw_polyline(elbow,Color(light,glow),2.8,true)
	for cell: PlantCell in _cells: # 三个格脚的对焦刻度，入镜才会受影响。
		var p := _visor.to_local(cell.get_spawn_global_position())+Vector2(0,1.5) # 取脚点避免血条。
		_visor.draw_line(p-Vector2(7,0),p+Vector2(7,0),Color(light,glow),3.0,true)

## 只把真实死亡交给末场道具，换装、主动撤场和图鉴销毁不出片。
func character_death() -> void:
	if not is_death and not is_show and not retiring_from_battle and not is_queued_for_deletion() and is_instance_valid(_paper):
		var last := Photograph.new() # 即使本体骨架提前回收，快门仍会响。
		last.clicked.connect(_paper.stumble.bind(&"obituary",Vector2(-12,-61)),CONNECT_ONE_SHOT)
		last.drop(self,_held>=0.0)
		_paper.hide()
		_visor.hide()
		set_physics_process(false)
	super()
