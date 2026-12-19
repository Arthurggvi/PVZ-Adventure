## 大力士僵尸。巨人的行动树和碰撞仍然负责举锤、碾压、投掷和死亡。舞台只加邻行余震、铅球和独立原画。
extends Zombie024Gargantuar

## 角色的原画层。
const PlayerCels := preload("res://scripts/character/zombie/carnival/performer.gd")
## 同一名演员先作肩上的道具，再在原生出手帧交给真正的小鬼。
const Penny := preload("res://scripts/character/zombie/carnival/penny.gd")
## 命中碎屑和地面警告。
const Footfall := preload("res://scripts/character/zombie/carnival/footfall.gd")
## 走、举、砸、推、倒五行，每格 448。
var _ink := load("res://assets/adventure/carnival/rush/atlas.webp") as Texture2D
## 举重前皮带和铸铁的响动。
const LIFT := preload("res://assets/adventure/carnival/rush/benchpress.ogg")
## 相邻两行震动低频。
const QUAKE := preload("res://assets/adventure/carnival/rush/grandstand.ogg")
## 小鬼飞出后头盔两翼的哨音。
const WHISTLE := preload("res://assets/adventure/carnival/rush/shotput.ogg")
## 对应原生巨人的命中时刻。
const IMPACT := 1.75
## 稳住重心才换脚，俯身帧比迈步更短。
const CYCLE := [0,0,0,0,1,1,2,2,2,2,3,3]
## 肩上小鬼在不同关键姿势的臀部位置；举过头时滑到腰后。投掷前移到空手掌心。
const SATCHEL := [
	Vector2(44,-132),Vector2(27,-119),Vector2(47,-134),Vector2(26,-129),
	Vector2(42,-114),Vector2(46,-115),Vector2(46,-93),Vector2(40,-85),
	Vector2(66,-82),Vector2(57,-106),Vector2(28,-124),Vector2(26,-113),
	Vector2(-35,-137),Vector2(-55,-121),Vector2(0,-148),Vector2(-128,-90)]
## 三格共用的预警层。
@onready var _marks := Node2D.new()
## 只有抓住敌人的格才有实际落点。
var _hammer: PlantCell
## 处在起手与落锤间，控制预告和蓄力声的复位。
var _raised := false
## 预警在最后一拍收口。
var _weight := 0.0
## 手中小鬼的贴图，真身出手时隐去。
@onready var _ball := Sprite2D.new()
## 避免已经死亡时由原生方法轨重新播放特技。
var _down := 0.0

## 挂上独立原画，由身体层统一隐藏原有小鬼。
func _ready() -> void:
	super()
	var cels := PlayerCels.new() # 使用真实的巨人动画状态机进度。
	_ball.texture = load(Penny.INK_PATH) as Texture2D
	_ball.hframes = 4
	_ball.vframes = 3
	_ball.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_ball.offset = Vector2(0,-88)
	_ball.scale = Vector2.ONE*(Penny.SIZE/192.0)
	_ball.position = SATCHEL[0]
	body.add_child(_ball)
	cels.dress(self,_ink,246,-1)
	_marks.z_as_relative = false
	_marks.z_index = 273
	add_child(_marks)
	_marks.draw.connect(_warning)

## 主格打击仍由原生方法轨结算，侧击只听取有效完成的那一拍。
func ready_norm() -> void:
	super()
	(attack_component as AttackComponentZombieGargantuar).signal_smash_completed.connect(_shock)

## 从举重开始时的 [param target] 锁定格。对敌方僵尸时按实际行取点。
func _point(target: Character000Base) -> PlantCell:
	if not is_instance_valid(target):
		return null
	if target is Plant000Base and is_instance_valid(target.plant_cell):
		return target.plant_cell
	return Global.main_game.board.cell_at_ground_point(target.global_position,lane)

## [param row] 为攻击行。空挥时保留此前亮灯的列，边界没有相邻行则不补打本行。
func _across(row: int) -> PlantCell:
	if not is_instance_valid(_hammer) or not Global.main_game.zombie_manager.is_lane_open(row):
		return null
	return Global.main_game.board.cell_at(Vector2i(row,_hammer.row_col.y))

## [param hit] 是当前攻击完成后的原始目标，碾压后可能已经消失。主格不再受第二次伤害。
func _shock(hit: Character000Base) -> void:
	_marks.hide()
	if is_death or retiring_from_battle or is_queued_for_deletion():
		return
	var fresh := _point(hit) # 允许目标在起手后沿平台移动。
	if fresh!=null:
		_hammer = fresh
	if not is_instance_valid(_hammer):
		return
	var sites := PackedVector2Array([_hammer.get_spawn_global_position()]) # 主格只播放落地星形。
	var seen: Dictionary[int,bool] = {} # 两翼合并重复占格。
	if is_instance_valid(hit):
		seen[hit.get_instance_id()] = true
	for row: int in [lane-1,lane+1]: # 始终以列号找邻格，斜台的格心不共用横坐标。
		var square := _across(row) # 边行只留一侧。
		if square!=null:
			sites.append(square.get_spawn_global_position())
			var x := square.get_global_rect().get_center().x # 复用正式战斗对地面和被魅惑演员的判定。
			AdventureZombieLaneImpact.hit_plants(row,x,x,1800,false,seen,self)
	SoundManager.play_world_sfx(QUAKE,self,sites[0],-6.0,.94,&"carnival_weight",true,2)
	Footfall.land(sites,78)
	($Body/Footlights as PlayerCels).thump.emit(sites[0],1.0)
	_hammer = null

## [param imp] 仍是同一只正式小鬼。[param plan] 已检查阵营方向、基地距离与坡面。[param chill_seconds] 是原生寒冷继承。
func _initialize_thrown_imp(imp: Zombie025Imp, plan: ImpThrowPlan, chill_seconds: float) -> void:
	Penny.prepare(imp,plan,chill_seconds,true)

## 整局只推一次。只有原生工厂接纳小鬼才让手腾空。
func throw_out_imp() -> void:
	var carried := not is_throw_once # 死亡、击飞或名额已满时继续携带。
	super()
	if carried and is_throw_once:
		_ball.hide()
		SoundManager.play_world_sfx(WHISTLE,self,global_position,-6.0,1.0,&"carnival_put",true,2)

## [param time] 是原生下砸轴的秒数。最高点停留四分之一秒，再以两个短曝光打进地面。
func _lift(time: float) -> int:
	if time<.30:
		return 4
	if time<.77:
		return 5
	if time<1.03:
		return 6
	if time<1.39:
		return 7
	if time<1.65:
		return 8
	if time<IMPACT:
		return 9
	if time<2.0:
		return 10
	return 11 if time<2.43 else 4

## [param paper] 投掷轴已由原生动画树压成 1.375 秒，离手在第 1.0175 秒。[param dt] 沿用演员时间。
func carnival_pose(paper: PlayerCels, dt: float) -> void:
	var state := paper.track.get_current_node() # 头顶冰冻和速度变化由原生时间轴决定。
	var t := paper.track.get_current_play_position() # 不在脚下再启动另一套定时器。
	if is_death:
		_marks.hide()
		_ball.hide()
		_down += get_process_delta_time()
		var knocked := 16 if _down<.25 else (17 if _down<.56 else (18 if _down<.87 else 19)) # 空中翻身后先头着地。
		var u := clampf((_down-.25)/.31,0.0,1.0) # 翻倒向后移少许。
		paper.pose(knocked,Vector2(u*16,-86*u*(1-u)),.20*sin(PI*u))
		return
	var i: int = CYCLE[paper.exposure(1.66,CYCLE.size())] # 两个重步。
	var shift := Vector2.ZERO # 由腰转带动整个肩膀。
	var tilt := 0.0 # 翻肩时斜向落点。
	var stretch := Vector2.ONE # 触地停顿时的短压缩。
	var lifting := state==&"Zombie_gargantuar_smash" and not is_show # 一个循环一次预警。
	if lifting:
		i = _lift(t)
		if t<IMPACT:
			if not _raised:
				_raised = true
				_hammer = null
				SoundManager.play_world_sfx(LIFT,self,global_position,-7.0,1.0,&"carnival_lift",true,2)
			if not is_instance_valid(_hammer):
				var hand := attack_component as AttackComponentZombieGargantuar # 等方法轨取得敌人。
				if is_instance_valid(hand.enemy):
					_hammer = _point(hand.enemy)
			_weight = t/IMPACT
			_marks.visible = is_instance_valid(_hammer)
			_marks.queue_redraw()
		if i==8:
			tilt = .044*sin(31*t)
		if i==9:
			shift.x = -18.0
			tilt = -.17
		if i in [10,11]:
			shift.x = -24.0
			if t<IMPACT+.11:
				stretch = Vector2(1.09,.84)
	elif state==THROW_ANIMATION:
		i = 12 if t<.30 else (13 if t<.64 else (14 if t<1.0175 and not is_throw_once else 15))
		if i==15:
			shift.x = -19.0
			tilt = -.076
	elif is_show or state==&"Zombie_gargantuar_idle":
		i = 0
		stretch.y += .024*sin(paper.clock*4.2)
	if not lifting or t>=IMPACT:
		_marks.hide()
		_raised = false
	paper.pose(i,shift,tilt,stretch)
	_ball.visible = not is_throw_once
	if _ball.visible:
		_ball.z_index = 1 if i in [12,13,14,15] else 0
		_ball.frame = 0 if i in [1,4,5,7,8,9,10,14] else 1
		_ball.position = shift+(SATCHEL[i]*stretch).rotated(tilt)
		if i==14 and t>.89:
			_ball.position = _ball.position.lerp(SATCHEL[15],smoothstep(.89,1.0175,t))
		if dt>0.0:
			_ball.rotation = .085*sin(paper.clock*7.0) if i<12 else .42

## 四角各占一小截，不在被瞄准的植物上方堆数字。
func _warning() -> void:
	if not is_instance_valid(_hammer):
		return
	for row: int in [lane-1,lane,lane+1]: # 主格和两边等宽。
		var cell := _across(row) # 舞台外没有补偿落点。
		if cell!=null:
			Footfall.warn(_marks,_marks.to_local(cell.get_spawn_global_position())-Vector2(0,22),_weight)
