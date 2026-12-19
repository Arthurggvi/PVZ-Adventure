## 马戏团的小鬼。铅球、炮弹和舞台步行登场共用这套服装。原生飞行负责行、地形和伞。
extends "res://scripts/character/zombie/carnival/performer.gd"

## 受击的格判定和阵营。
const Parade := preload("res://scripts/character/zombie/carnival/parade.gd")
## 预警和击中时的纸屑震波。
const Footfall := preload("res://scripts/character/zombie/carnival/footfall.gd")
## 抱膝、坠地、跑、咬和翻滚。
const INK_PATH := "res://assets/adventure/carnival/rush/penny.webp"
## 头盔磕在台板上的余音。
const CLUNK := preload("res://assets/adventure/carnival/rush/crashhat.ogg")
## 游戏里每格的显示尺寸。
const SIZE := 81.0
## 只有铅球落地结算九格伤害，炮弹主要投送小鬼。
var _heavy := false
## 伞反弹时原生计划也会原地更新。
var _path: ImpThrowPlan
## 预警跟随真实计划的落点。
var _mark: Node2D
## 旋转比例和落地动作计时的依据。
var _imp: Zombie025Imp

## 在 [param imp] 就绪前登记投掷轨迹 [param plan]，保留原生 [param chill] 秒的减速继承。只有 [param heavy] 开启才是铅球。
static func prepare(imp: Zombie025Imp, plan: ImpThrowPlan, chill: float, heavy: bool) -> void:
	imp.initialize_throw(plan,chill)
	imp.ready.connect(_suit.bind(imp,plan,heavy),CONNECT_ONE_SHOT)

## [param imp] 从地上出场，换上同一顶星星头盔。没有抛物线或落地伤害。
static func walk_on(imp: Zombie025Imp) -> void:
	imp.ready.connect(_suit.bind(imp,null,false),CONNECT_ONE_SHOT)

## [param imp] 的行和身体已经初始化。绑定可空的 [param plan] 和 [param heavy]，不保留投掷者实例。
static func _suit(imp: Zombie025Imp, plan: ImpThrowPlan, heavy: bool) -> void:
	var art := new() # 真身已在战斗画布内，尚未通知生成管理器。
	art._path = plan
	art._heavy = heavy
	art._imp = imp
	art.dress(imp,load(INK_PATH) as Texture2D,SIZE,8)
	art._sample = art._acrobat
	art.pose(4 if plan==null else 0)
	if plan==null:
		return
	art._mark = Node2D.new()
	imp.throw_landed.connect(art._land,CONNECT_ONE_SHOT)
	art._mark.z_as_relative = false
	art._mark.z_index = 274
	imp.add_child(art._mark)
	art._mark.draw.connect(art._warning)
	imp.signal_character_death.connect(art._mark.hide,CONNECT_ONE_SHOT)
	art._mark.global_position = plan.landing_position

## [param _paper] 与大力士手中的球等大。从 [param dt] 和真实起落阶段选择原画，不再次施加抬高。
func _acrobat(_paper: Sprite2D, dt: float) -> void:
	if _imp.is_thrown:
		var u := clampf(_imp._flight_elapsed/_path.duration,0,1) # 连续位移由原生抛物线负责。
		var tilt := -TAU*smoothstep(.08,.75,u) # 转体一次，伸手时头朝向落点。
		var radius := Vector2(0,29) # 抱膝围绕球心翻滚，脚点只作偏移基准。
		pose(0 if u<.27 else (1 if u<.76 else 2),radius.rotated(tilt)-radius,tilt)
		_mark.global_position = _path.landing_position
		_mark.queue_redraw()
		return
	if is_instance_valid(_mark):
		_mark.hide()
	if _imp._is_landing:
		var t := track.get_current_play_position() # 落座后压扁两帧再弹起。
		pose(3,Vector2.ZERO,0,Vector2(1.12,.78) if t<.09 else Vector2.ONE)
	elif _imp.is_attack:
		pose(6+exposure(.45,2))
	else:
		var u := fposmod(clock,.42)/.42 # 迈步落地后再抬起一条腿。
		pose(4+int(u>.52),Vector2(0,-4.0*sin(PI*u)),.07*sin(u*TAU) if dt>0 else rotation)

## 单格投送只亮靶心，铅球在九格外再描一圈角。反弹时跟随计划移动到新落点。
func _warning() -> void:
	if not _imp.is_thrown or _imp.is_death or not is_instance_valid(_mark):
		return
	var u := _imp._flight_elapsed/_path.duration # 按实际飞行时间收紧。
	Footfall.warn(_mark,Vector2(0,-16),.54+.46*u if not _heavy else u,true)
	if not _heavy:
		return
	var game: MainGameManager = Global.main_game # 用真实棋盘行列取四角，边界处向内收。
	var center := game.board.cell_at_ground_point(_path.landing_position,_imp.lane) # 目标格与落地查询使用同一坐标。
	if center==null:
		return
	for dr: int in [-1,1]: # 上沿和下沿。
		for dc: int in [-1,1]: # 左端和右端。
			var rc := (center.row_col+Vector2i(dr,dc)).clamp(Vector2i.ZERO,game.board.extent-Vector2i.ONE) # 截断越界格。
			var cell := game.board.cell_at(rc) # 原生棋盘有效格。
			if cell==null:
				continue
			var p := _mark.to_local(cell.get_spawn_global_position())+Vector2(38*dc,-23+24*dr) # 留出植物中心。
			var corner := PackedVector2Array([p-Vector2(17*dc,0),p,p-Vector2(0,13*dr)]) # 九格的外角。
			_mark.draw_polyline(corner,Color("320e23"),6.0,true)
			_mark.draw_polyline(corner,Color("ffcb77") if u<.8 else Color("fffbd1"),3.0,true)

## 只在原生触地信号发生时响应。铅球滚落空格也照常波及，飞行被取消或死亡则绝不引爆。
func _land() -> void:
	_mark.hide()
	var center := Parade.under(_imp) # 实际落点，伞可能已将原目标送回场外。
	if center==null or Global.main_game._round_end_claimed:
		return
	SoundManager.play_world_sfx(CLUNK,_imp,_imp.global_position,-7.0,1.0,&"carnival_cap",true,2)
	var sites := PackedVector2Array([center.get_spawn_global_position()]) # 主星落点优先。
	if _heavy:
		var ticket := Parade.ticket(_imp) # 在触地时依据小鬼自己的阵营。
		var seen := {} # 同一株在多个格子上也只能被砸一次。
		Parade.burst(center,1200,ticket,false,seen)
		for other: PlantCell in center.get_plant_cell_surrounding(): # 先命中格心，再向八方扩散。
			if other==null or other==center:
				continue
			Parade.burst(other,420,ticket,false,seen)
			if center.row_col.x==other.row_col.x or center.row_col.y==other.row_col.y:
				sites.append(other.get_spawn_global_position())
	Footfall.land(sites,59 if _heavy else 30)
	thump.emit(sites[0],.62 if _heavy else .23)
