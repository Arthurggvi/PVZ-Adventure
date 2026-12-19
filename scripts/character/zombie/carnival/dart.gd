## 嘉年华的绸带飞刀。场上手势和离手飞行共用同一件道具，落点在离手时固定。
extends Node2D

## 画面四列依次为新靶、裂靶、飞刀和手套。
const PROPS_PATH := "res://assets/adventure/carnival/rush/roundel.webp"
## 击中的一拍沿用马戏团金花。
const Burst := preload("res://scripts/character/zombie/carnival/paper_burst.gd")
## 抛出时的破空声。
const SWISH := preload("res://assets/adventure/carnival/rush/bingo_pass.ogg")
## 命中结尾保留半拍弹簧余音。
const CLANG := preload("res://assets/adventure/carnival/rush/bingo_ring.ogg")
## 不跨场次继续追击。
var _game: MainGameManager
## 释放瞬间的投掷方。演员死亡不会删除已离手的道具。
var _ticket: CombatHitScope
## 不保存角色强引用。
var _who := 0
## 投出的行。
var _row := -1
## 飞出时确认的目标位置。
var _to := Vector2.ZERO
## 经过增益结算的攻击力。
var _damage := 0
## 游戏秒，从投掷数到撞击。
var _age := 0.0
## 根据距离调节快慢，落在脚边也留两三帧飞行。
var _span := 0.0
## 离手后只结算一次。
var _arrived := false
## 标记真实中靶或扑空。
var _struck := false
## 旋转和落点共用的靶盘原画。
var _props := load(PROPS_PATH) as Texture2D
## 保留一份本场彩纸原画，供同次冲击的各个爆点共用。
var _burst := Burst.new()

## 从 [param i] 号格取出 [param size] 像素见方的道具，不生成独立纹理。
static func item(i: int, size: float) -> Sprite2D:
	var prop := Sprite2D.new() # 同一张小图的四种切片。
	prop.texture = load(PROPS_PATH) as Texture2D
	prop.hframes = 4
	prop.frame = i
	prop.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	prop.scale = Vector2.ONE*(size/256.0)
	return prop

## 返回 [param target] 是否是当下可见、存活且允许远射的身体。
static func valid(target: Character000Base) -> bool:
	if not is_instance_valid(target) or not target.combat_target_active() or not target.is_inside_tree():
		return false
	if target is Plant000Base:
		return not target.battle_hidden_from_zombies and not target.is_being_relocated
	return target is Zombie000Base and not target.retiring_from_battle

## 当前行的最近目标。以 [param actor] 脚点为基准，魅惑时改选同排敌对僵尸，空排返回空。
static func nearest(actor: Zombie000Base) -> Character000Base:
	var game: MainGameManager = Global.main_game # 按当下阵营建一份筛选条件。
	var ticket := CombatHitScope.for_plant_attack(actor) # 临时身份只读，不消耗命中。
	var best: Character000Base # 背后有植物时同样计算距离。
	var distance := INF # 行内只比较横向距离。
	if actor.is_hypno:
		for other: Zombie000Base in game.zombie_manager.all_zombies_2d[actor.lane]: # 仅在蓄力和放手各检查一次。
			if not valid(other) or not ticket.permits_target(other):
				continue
			var apart := absf(other.global_position.x-actor.global_position.x) # 包含同格重叠。
			if apart<distance:
				best = other
				distance = apart
	else:
		for col: int in game.board.extent.y: # 仅检查本排，重叠时优先外壳。
			var square := game.board.cell_at(Vector2i(actor.lane,col)) # 本局可能存在不规则棋盘。
			if square==null:
				continue
			var apart := absf(square.get_spawn_global_position().x-actor.global_position.x) # 用格中心给地刺和扁平植物定距。
			if apart>=distance:
				continue
			var local: Plant000Base # 优先南瓜壳，同格其余主株次之。
			for plant: Plant000Base in square.living_plants(): # 避免误打隐匿或正在抛投的植株。
				if not valid(plant) or not ticket.permits_target(plant):
					continue
				if plant==square.plant_in_cell.get(CharacterRegistry.PlacePlantInCell.Shell):
					local = plant
					break
				if local==null or plant==square.plant_in_cell.get(CharacterRegistry.PlacePlantInCell.Norm):
					local = plant
			if local!=null:
				best = local
				distance = apart
	return best

## 飞刀瞄向 [param target] 的胸口。保留实际植物和敌人的高度差。
static func center(target: Character000Base) -> Vector2:
	return target.global_position-Vector2(0,34 if target is Plant000Base else 55)

## [param actor] 从 [param release] 向 [param victim] 投出一刀。按 [param damage] 基础伤害计算，离手后不转弯追击。
func cast(actor: Zombie000Base, release: Vector2, victim: Character000Base, damage: int) -> void:
	_game = Global.main_game
	_ticket = CombatHitScope.for_plant_attack(actor)
	_damage = actor.hp_component.outgoing_damage(damage)
	_who = victim.get_instance_id()
	_row = actor.lane
	z_as_relative = false
	z_index = 277
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_game.zombie_manager.add_child(self)
	global_position = release
	_to = center(victim)
	_span = clampf(_to.distance_to(release)/1330.0,.105,.62)
	SoundManager.play_world_sfx(SWISH,self,release,-6,1.0,&"carnival_blade",true,2)

## [param delta] 为战斗秒。离开原行、改换阵营、被铲走或躲开落点时不补打新目标。
func _physics_process(delta: float) -> void:
	if _game._round_end_claimed or not _game.zombie_manager.is_game_running():
		queue_free()
		return
	_age += delta
	if not _arrived and _age>=_span:
		_arrived = true
		var victim := instance_from_id(_who) as Character000Base # 原来的受击者可能早已离场。
		if valid(victim) and victim.lane==_row and _ticket.permits_target(victim) and center(victim).distance_to(_to)<47:
			_struck = true
			var shooter := instance_from_id(_ticket.attacker_id) as Zombie000Base # 可以有先离场、后命中的射手。
			var receipt: Variant = {} if victim is Zombie000Base and is_instance_valid(shooter) and shooter.is_hypno else null # 友方击杀通报给原生魅惑组件。
			victim.be_attacked_bullet(_damage,BulletRegistry.AttackMode.Norm,true,false,0,-1,receipt,_ticket)
			if receipt!=null and is_instance_valid(shooter):
				shooter.report_hypno_kill(receipt.get("casualty"))
			SoundManager.play_world_sfx(CLANG,self,_to,-7.0,1.0,&"carnival_mark",true,2)
	if _age>_span+(.39 if _struck else .06):
		queue_free()
		return
	queue_redraw()

## [param u] 为离手到撞击之间的比例，保持影子与飞刀的同向运动。
func _arc(u: float) -> Vector2:
	return to_local(_to)*u-Vector2(0,32.0*u*(1.0-u))

## 缎带后面拖两笔残色，刀身旋一圈后停在原定位置。
func _draw() -> void:
	if _arrived:
		if _struck:
			_burst.paint(self,to_local(_to),_age-_span,36.0)
		return
	var u := _age/_span # 飞行尚未结束。
	var p := _arc(u) # 脚点上方的小弧线。
	var angle := to_local(_to).angle()+PI+TAU*smoothstep(0.0,.91,u) # 首尾对准同一个目标。
	draw_line(_arc(maxf(0.0,u-.25)),p,Color("fa115599"),8.0,true)
	draw_line(_arc(maxf(0.0,u-.13)),p,Color("fff1bb"),3.0,true)
	draw_set_transform(p,angle)
	draw_texture_rect_region(_props,Rect2(-24,-20,46,46),Rect2(512,0,256,256))
