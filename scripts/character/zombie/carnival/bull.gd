## 飞刀靶僵尸。沿用铁网门的二类防具、穿透和磁吸判定，破损时排队向该行反击。
extends "res://scripts/character/zombie/zombie_007_screendoor.gd"

## 双层角色原画。
const PlayerCels := preload("res://scripts/character/zombie/carnival/performer.gd")
## 靶牌、手中飞刀和离手后的独立判定。
const Dart := preload("res://scripts/character/zombie/carnival/dart.gd")
## 负重、抛刀、空手、失足。
var _ink := load("res://assets/adventure/carnival/rush/bull.webp") as Texture2D
## 铜钉一颗接一颗撞过棘轮的声音。
const RATTLE := preload("res://assets/adventure/carnival/rush/bingo_spin.ogg")
## 蓄力时长，游戏秒。
const WIND := .56
## 次次独立收势，跨多个阈值也不会在一帧打完。
const END := .94
## 扛着靶子时的两步慢拍。
const WALK := [0,0,0,1,1,2,2,2,3,3]
## 靶没了，双手往前探。
const BLIND := [8,8,8,9,9,9]
## 咬合拍。
const BITE := [10,10,10,11,11,11,10]
## 蹲下、抬手、离手、前倾时的靶心位置。身体和道具的支点不同。
const GRIP := [Vector2(-35,-50),Vector2(-37,-42),Vector2(-31,-52),Vector2(-37,-53),
	Vector2(-29,-44),Vector2(-24,-60),Vector2(-31,-40),Vector2(-30,-39)]
## 二类护甲一共耗掉的四分之一份数。升阶、修复都不能多领取反击。
var _spent := 0
## 未开始的反击次数。
var _pending := 0
## 此刻是否正在整面吸走铁器。
var _magnet := false
## 本刀时长，负数表示没有动作。
var _swing := -1.0
## 当前蓄力目标。
var _aim: Character000Base
## 旋转靶置于手与身体之前，局部压缩营造斜向厚度。
@onready var _hub := Node2D.new()
## 盘上铜钉和裂缝跟盘一起转。
@onready var _board := Dart.item(0,86)
## 破损扇面随靶盘转动，暗掉一块代表消耗一次机会。
@onready var _dents := Node2D.new()
## 近侧白手套压住靶牌边缘。
@onready var _glove := Dart.item(3,19)
## 抬手与放手使用同一张道具。
@onready var _held := Dart.item(2,45)
## 分格原画。
var _cels: PlayerCels
## 屏幕提示只占目标身边一小圈。
@onready var _ring := Node2D.new()

## 身体由原生铁门提供，图鉴也显示全新的靶牌。
func _ready() -> void:
	super()
	_cels = PlayerCels.new()
	_cels.dress(self,_ink,142)
	body.add_child(_hub)
	_hub.add_child(_board)
	_board.add_child(_dents)
	_dents.draw.connect(_patina)
	_hub.add_child(_glove)
	_glove.position = Vector2(36,2)
	_hub.scale = Vector2(.84,1)
	body.add_child(_held)
	_held.hide()
	for old: Node in iron_node.get_children(): # 磁力菇从铁器节点上复制的是旋转靶。
		if old is CanvasItem:
			(old as CanvasItem).hide()
	iron_node.add_child(Dart.item(0,73))
	_ring.z_as_relative = false
	_ring.z_index = 276
	add_child(_ring)
	_ring.draw.connect(_sight)
	_ring.hide()
	if not is_show:
		(hp_component as HpComponentZombie).signal_hp_armor2_loss.connect(_dent)
	set_physics_process(false)
	carnival_pose(_cels,0.0)

## [param hp] 是本次打击后剩余靶耐久。[param body_hp] 用于排除同时死亡的情况，[param _drop] 交由铁门原生掉落逻辑使用。
func _dent(hp: int, body_hp: int, _drop: bool) -> void:
	var full := (hp_component as HpComponentZombie).max_hp_armor2 # 取已绑定等阶后的耐久，整除边界包含恰好四分之一。
	if full<=0 or is_death or body_hp<=0 or retiring_from_battle:
		return
	var count := clampi(floori(float(full-hp)*4.0/full),0,4) # 一次重击可越过多档。
	if count<=_spent:
		return
	if not _magnet:
		_pending += count-_spent
		set_physics_process(true)
	_spent = count
	_dents.queue_redraw()
	if hp<=0:
		_hub.hide()

## 用深莓色压暗已破损的扇区，靶心依然保留金星。四枚铜钉逐枚熄灭。
func _patina() -> void:
	if _spent<=0 or _spent>=4:
		return
	var outline := PackedVector2Array() # 铜钉在上、右、下、左，裂缝沿斜角。
	var n := 9*_spent # 每个扇区九个分段，不与邻接边重合。
	for i: int in range(n+1): # 外圈包围铜钉。
		outline.append(Vector2.from_angle(-.75*PI+PI*i/18.0)*113)
	for i: int in range(n,-1,-1): # 内圈避开靶心。
		outline.append(Vector2.from_angle(-.75*PI+PI*i/18.0)*28)
	_dents.draw_colored_polygon(outline,Color("38031bac"))

## 磁吸属于卸甲。保留已吃伤害取得的反击，剩余耐久不自动换成飞刀。
func be_magnet_iron() -> void:
	_magnet = true
	super()
	_magnet = false

## 开始 [param locked] 对应的蓄力或收势时只占用自己的动作锁，冻住或击飞不会被重置。
func _stand(locked: bool) -> void:
	move_component.update_move_factor(locked,MoveComponent.E_MoveFactor.IsCharacter)
	attack_component.change_is_enabling(not locked,ComponentNormBase.E_IsEnableFactor.Character)

## [param delta] 在冰冻、恐惧、受击抛高期间不消耗反击。每一刀独立判断当前行的真实目标。
func _physics_process(delta: float) -> void:
	if is_death or retiring_from_battle or is_queued_for_deletion():
		_ring.hide()
		set_physics_process(false)
		return
	if is_action_suspended() or move_component.has_lane_shift():
		_ring.hide()
		return
	if _swing<0.0:
		_aim = Dart.nearest(self)
		if not is_instance_valid(_aim):
			_pending = 0
			set_physics_process(false)
			return
		_pending -= 1
		_swing = 0.0
		_stand(true)
		SoundManager.play_world_sfx(RATTLE,self,global_position,-7.0,1.0,&"bullseye",true,2)
	var before := _swing # 留住本帧跨越的离手时刻。
	_swing += delta*speed_factor_product()
	if before<WIND and _swing>=WIND:
		_aim = Dart.nearest(self)
		if is_instance_valid(_aim):
			Dart.new().cast(self,body.to_global(Vector2(-49,-73)),_aim,600)
		_aim = null
	_ring.visible = _swing<WIND and is_instance_valid(_aim) and Dart.valid(_aim)
	if _ring.visible:
		_ring.global_position = Dart.center(_aim)
		_ring.queue_redraw()
	if _swing>=END:
		_swing = -1.0
		_stand(false)
		set_physics_process(_pending>0)

## 透明留空的四小弧与靶上四根铜钉呼应。收紧到一起就是出手。
func _sight() -> void:
	var u := minf(_swing/WIND,1.0) # 预警的圆弧半径随时间缩小。
	var radius := 39.0-14.0*u # 每侧只亮四分之一内的一截。
	for i: int in 4: # 避开植物中心。
		var a := PI*.5*i+u # 旋转方向与手上的靶相反。
		_ring.draw_arc(Vector2.ZERO,radius,a-.26,a+.26,7,Color("4d0929"),7.0,true)
		_ring.draw_arc(Vector2.ZERO,radius,a-.26,a+.26,7,Color("fffbc2") if u>.71 else Color("ff3453"),3.5,true)

## 只画 [param paper] 当前这一格。[param dt] 为受控后的增量，靶牌先加速再失去动力。
func carnival_pose(paper: PlayerCels, dt: float) -> void:
	var shield := _spent<4 # 展示时总是带靶。
	var i := 0 # 当前轮廓。
	if _swing>=0:
		i = 4 if _swing<.18 else (5 if _swing<WIND else (6 if _swing<.71 else 7))
	elif is_attack:
		i = BITE[paper.exposure(.54,BITE.size())]
	elif not shield:
		i = BLIND[paper.exposure(.84,BLIND.size())]
	elif not is_show:
		i = WALK[paper.exposure(1.21,WALK.size())]
	var recoil := 0.0 if _swing<0 else sin(PI*clampf((_swing-.49)/.18,0,1)) # 出手时只压一格。
	paper.pose(i,Vector2(-6*recoil,0),-.05*recoil)
	_held.visible = i==5
	if _held.visible:
		_held.position = Vector2(50,-101)
		_held.rotation = 1.02+.19*sin(_swing*12)
	_hub.visible = shield
	if shield:
		_hub.position = GRIP[i] if i<GRIP.size() else Vector2(-24,-39)
		_board.frame = int(_spent>=2)
		_board.rotation -= dt*(9.0 if i==5 else (1.63+.67*_spent))
		_glove.visible = _swing<0 and not is_attack

## 倒地和炸飞要先放掉手里的道具，防止离场时留下一个瞬移的靶。
func character_death() -> void:
	_hub.hide()
	_held.hide()
	_ring.hide()
	_aim = null
	super()
