## 礼盒烟花。中心开封，十字四响，斜角四响。离手后的短演出归本局所有，原小丑退场不影响后两拍。
extends Node2D

## 战场占位和命中策略。
const Parade := preload("res://scripts/character/zombie/carnival/parade.gd")
## 纸炮冲击原画。
const Burst := preload("res://scripts/character/zombie/carnival/paper_burst.gd")
## 第二拍比第一拍亮一些。
const POP := preload("res://assets/adventure/carnival/rush/poppers.ogg")
## 烟花与开盒时露头的笑脸是同一张脸。
const Props := preload("res://scripts/character/zombie/carnival/trinkets.gd")
## 预警圈的亮边。
const HONEY := Color("fff088")
## 盒子的薄荷色。
const MINT := Color("4bfce2")
## 危险底色。
const ROSE := Color("ed2649")
## 斜向的四发挂空更久。
const TIMES := [0.76,1.07]
## 当前场次。
var _game: MainGameManager
## 开盒时的责任与敌我关系。
var _scope: CombatHitScope
## 抛射目标的稳定地址，边角不往场内吸附。
var _cells: Array[Vector2i] = []
## 每个目标在当前局部坐标系中的足点。
var _feet: Array[Vector2] = []
## 十字先于斜角入列，记录分组的分界。
var _cross := 0
## 已结算的动作数。
var _released := 0
## 已受伤实例。
var _struck := {}
## 从原小丑放手起计游戏秒。
var _time := 0.0
## 一场动作的细节使用同一张道具页。
var _trinkets := load(Props.ATLAS_PATH) as Texture2D
## 保留一份本场彩纸原画，供同次冲击的各个爆点共用。
var _burst := Burst.new()

## 读取 [param actor] 投放时的位置。将演出交给本局实体层，首次命中前先固定八个地址。
func open(actor: Zombie000Base) -> void:
	var center := Parade.under(actor) # 越界或选卡界面禁止产生落点。
	_game = Global.main_game
	if center == null or _game._round_end_claimed:
		free()
		return
	_scope = Parade.ticket(actor)
	name = &"Fireworks"
	z_as_relative = false
	z_index = 297
	_game.zombie_manager.add_child(self)
	global_position = center.get_spawn_global_position()
	for group: int in 2: # 横纵四枚在前，再装对角。
		for i: int in 4: # 每种投掷距离各占四个方向。
			var step := Vector2i(1,0) if group == 0 else Vector2i(1,1) # 在棋盘坐标而非像素坐标转向。
			for _turn: int in i: # 逆时针依次取相邻地址。
				step = Vector2i(-step.y,step.x)
			var cell := _game.board.cell_at(center.row_col + step) # 边沿缺格就少一次命中。
			if cell != null:
				_cells.append(cell.row_col)
				_feet.append(to_local(cell.get_spawn_global_position()) - Vector2(0,20))
		if group == 0:
			_cross = _cells.size()
	var guest := actor.get_node_or_null(^"Body/Footlights") # 首爆压一下两排座椅。
	if guest!=null and guest.has_signal(&"thump"):
		guest.emit_signal(&"thump",global_position,.89)
	Parade.burst(center,9000,_scope,true,_struck)

## 以 [param delta] 秒推进实体。跳帧不漏判，结算时清场，暂停不偷跑。
func _physics_process(delta: float) -> void:
	if _game._round_end_claimed or not _game.zombie_manager.is_game_running():
		queue_free()
		return
	_time += delta
	while _released < 2 and _time >= TIMES[_released]:
		var begin := 0 if _released == 0 else _cross # 第一组是十字。
		var end := _cross if _released == 0 else _cells.size() # 第二组是斜角。
		_released += 1
		if end > begin:
			SoundManager.play_world_sfx(POP,self,global_position,-7.0,1.22 if _released==2 else 0.93,&"carnival_pop",true,2)
		for i: int in range(begin,end): # 受击回调有机会引发结局，后续命中要复核。
			if _game._round_end_claimed:
				break
			Parade.burst(_game.board.cell_at(_cells[i]),1800,_scope,true,_struck)
	if _time > 1.50:
		queue_free()
	else:
		queue_redraw()

## 预警落点始终贴地，短尾巴沿实际弹道，避免八根常亮线挡住整片植物。
func _draw() -> void:
	var start := Vector2(-10,-67) # 手中礼物的高度。
	_burst.paint(self,start,_time,113)
	for i: int in _feet.size(): # 同步到同一组的真实命中时刻。
		var end := _feet[i] # 落点中心。
		var duration: float = TIMES[0 if i<_cross else 1] # 对角晚一拍。
		var tint := MINT if i<_cross else ROSE # 保持礼盒的两色。
		if _time >= duration:
			_burst.paint(self,end-Vector2(0,12),_time-duration,52,(i%3-1)*0.24)
			continue
		var u := _time / duration # 从手到格。
		var arc := Vector2(0, -4.0*u*(1.0-u)*(62 if i<_cross else 112)) # 对角弹举得更高。
		var here := start.lerp(end,u) + arc # 烟花正面。
		draw_set_transform(end,0,Vector2(1,0.52))
		draw_circle(Vector2.ZERO,25.0,Color(ROSE,0.22),true,-1.0,true)
		draw_arc(Vector2.ZERO,29.0,-PI*.5,TAU*u-PI*.5,30,HONEY,3.8,true)
		draw_set_transform(Vector2.ZERO)
		if _time < 0.11:
			continue
		var tail := (end-start+Vector2(0,(u-.5)*625)).normalized() # 瞬时切线。
		draw_line(here,here-tail*22,tint,4,true)
		draw_texture_rect_region(_trinkets,Rect2(here-Vector2(14,14),Vector2(28,28)),Rect2(352,0,176,176))
