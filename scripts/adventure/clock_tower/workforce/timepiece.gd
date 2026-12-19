## 钟楼变种随身机芯。数值只登记自己的来源，防具和生命由原生组件持有。
extends Node

## 服装、表盘与动作图集。
const Costume := preload("res://scripts/adventure/clock_tower/workforce/livery.gd")
## 物种编号保持与关卡注册表一致。
const Kind := CharacterRegistry.ZombieType
## [param unit] 已走完一轮蓄力。
signal uncoiled(unit: Zombie000Base)
## [param unit] 身上最后一只完好怀表归零。
signal burst(unit: Zombie000Base)
## [param unit] 发出覆盖战场的一拍。
signal chime(unit: Zombie000Base)
## [param unit] 过半血时把仍在走时的座钟移交给地面。
signal dropped(unit: Zombie000Base)
## [param unit] 投掷手已离开摆臂。
signal released(unit: Zombie000Base)
## [param unit] 失去了庇护资格，马上重算身后同伴的防御。
signal open_gate(unit: Zombie000Base)
## 当前实体，随父节点释放。
@onready var unit := get_parent() as Zombie000Base
## 本次出生的设备编号。
var kind := 0
## 血池和防具变化的唯一来源。
var health: HpComponentZombie
## 上弦、怀表、钟鸣及掷表距离下一拍的时间。铁桶按整秒累积。
var left := .0
## 怀表出发时的总读数。再次出现仍用原始读数。
var period := .0
## 发条冲刺还剩几秒，独立于自身五倍动作加速。
var sprint := .0
## 铁桶已经积累的传动轮数。
var teeth := 0
## 怀表已破碎或座钟已经交给地面。
var spent := false
## 砸钟或投掷之后的余势，超过一秒时已完全收势。
var gesture := 2.
## 当前的防具增益是否已登记。
var secured := false
## 装配到原生关节上的独立服装、动作和附件。
var art: Costume

## 在图鉴离树装配时保留所有挂件和关节。[param target] 只接收纯视觉副本，原场景随即释放。
## [param copy] 将可见精灵连同层叠变换送入轻量画框，动态绘制的表盘另取原生挂点。
func illustrate(target: Node2D,copy: Callable) -> void:
	var subject := get_parent() as Zombie000Base # 展示副本没有触发过角色的出生回调。
	if subject.zombie_type==Kind.Z065Loom:
		var image := Sprite2D.new() # 仅供小图，进入待机演示会装配真实八足。
		image.texture = load("res://assets/adventure/zombies/clock_tower/loom.png")
		target.add_child(image)
		return
	subject.is_show = true
	subject.body = subject.get_node(^"Body") as BodyCharacter
	art = Costume.new()
	art.install(subject)
	copy.call(subject.body,target,subject.body.transform)
	var part: Node2D = art.dial # 在原生姿态下取得各层局部矩阵，读到根节点为止。
	if part==null:
		return
	var pose := Transform2D.IDENTITY # 从拨盘坐标恢复到角色坐标。
	while part!=subject:
		pose = part.transform*pose
		part = part.get_parent() as Node2D
	var dial := art.dial # 移走的是没有战斗逻辑的纯画布节点。
	dial.get_parent().remove_child(dial)
	dial.transform = pose
	target.add_child(dial)
	if dial.show_behind_parent:
		target.move_child(dial,0)

## 子节点先入树，等亲本完成原生信号、头部、动画与防具绑定后再安装。
func _ready() -> void:
	if unit.character_init_type!=Character000Base.E_CharacterInitType.IsNorm and AdventureZombieTierArtCatalog.uses_clock_costume(int(unit.zombie_type)):
		var parts := AdventureZombieTierArtCatalog.textures_for(int(unit.zombie_type),&"base") # 直接图鉴预览没有出生绑定器。
		AdventureZombieTierArt._apply_tree(unit,parts)
	unit.ready.connect(_wind,CONNECT_ONE_SHOT)

## 注册被动齿轮，图鉴里不计时、不召唤新单位。
func _wind() -> void:
	kind = unit.zombie_type
	health = unit.hp_component as HpComponentZombie
	match kind:
		Kind.Z061Mainspring:
			period = 5.
			unit.get_node(^"Body/BodyCorrect/Ladder").hide()
			(unit.attack_component as AttackComponentZombieLadder).is_can_ladder = false
		Kind.Z062Pocketwatch:
			period = float(randi_range(3,15))
		Kind.Z063Restorer,Kind.Z066StandingClock:
			period = 2.
		Kind.Z064Regulator:
			period = 5.
	left = period
	art = Costume.new()
	art.install(unit)
	if unit.is_show or unit.character_init_type!=Character000Base.E_CharacterInitType.IsNorm:
		return
	match kind:
		Kind.Z059ClockBucket:
			health.signal_armor1_death.connect(_break_gear)
		Kind.Z060ClockDoor:
			health.signal_armor2_death.connect(_break_gear)
		Kind.Z063Restorer:
			health.signal_hp_loss.connect(_load)
		Kind.Z064Regulator:
			unit.move_component.set_move_rate_source(get_instance_id(),.7)
	unit.signal_character_death.connect(_break_gear)
	synchronize()

## 携装判定与防具破裂在同一次受击内完成，磁吸和真实伤害均会走这条路径。
func _break_gear() -> void:
	var old := secured # 只在切换时通知其他单位。
	secured = false
	if kind==Kind.Z059ClockBucket:
		teeth = 0
		left = .0
		health.damage_reduction.set_uncapped_source(get_instance_id(),.0)
		unit.set_action_speedup(get_instance_id(),1.)
	elif kind==Kind.Z060ClockDoor and old:
		open_gate.emit(unit)

## 读回生命后让身体、各类防具的免伤和运动倍率同步回到当时。
func synchronize() -> void:
	match kind:
		Kind.Z059ClockBucket:
			secured = health.curr_hp_armor1>0
			health.damage_reduction.set_uncapped_source(get_instance_id(),.7 if secured else .0)
			unit.set_action_speedup(get_instance_id(),1.+.1*teeth if secured else 1.)
		Kind.Z060ClockDoor:
			secured = health.curr_hp_armor2>0
		Kind.Z061Mainspring:
			unit.move_component.set_move_rate_source(get_instance_id(),1. if sprint>.0 else .6)
			unit.set_action_speedup(get_instance_id(),5. if sprint>.0 else 1.)
	if secured:
		var bucket := kind==Kind.Z059ClockBucket # 恢复损伤之前被原生掉件隐藏的父节点。
		unit.iron_type = Zombie000Base.IronType.IronArmor1 if bucket else Zombie000Base.IronType.IronArmor2
		var armor := unit.get_node(^"Body/BodyCorrect/Anim_bucket" if bucket else ^"Body/BodyCorrect/Anim_screendoor") as CanvasItem # 保持啃食时门板角度随肩轴。
		armor.show()
		if bucket:
			health.armor_1_control.show()
		else:
			health.armor_2_control.show()

## [param hp] 是受击后本体生命，[param _drops] 不影响过半后的交接。直接死亡不产生新出生。
func _load(hp: int, _drops: bool) -> void:
	if spent or unit.is_death or hp<=health.death_hp or 2*hp>=health.max_hp:
		return
	spent = true
	gesture = .0
	if art.arm!=null:
		art.arm.raise_arm()
	dropped.emit(unit)

## [param delta] 为本次有效战斗秒。上弦用设备自己的时间源，报时与引信按塔内公共秒表走。
func advance(delta: float) -> void:
	if unit.is_death or unit.is_queued_for_deletion():
		return
	gesture = minf(2.,gesture+delta)
	var active := not unit.is_hypno and not unit.is_action_suspended() # 阵营翻转后不会继续向旧阵营发出增益。
	match kind:
		Kind.Z059ClockBucket:
			if secured:
				left += delta
				if left>=1.:
					teeth += floori(left)
					left = fposmod(left,1.)
					unit.set_action_speedup(get_instance_id(),1.+.1*teeth)
		Kind.Z061Mainspring:
			var own := delta*unit.speed_factor_product()/(5. if sprint>.0 else 1.) # 去掉输出端对自身上弦机的正反馈。
			var boosted := sprint>.0 # 释放时另一侧的棘轮继续蓄力，每五个自身秒都能听到一次跳齿。
			left -= own
			sprint = maxf(.0,sprint-own)
			if left<=.0:
				sprint = maxf(.001,2.+left)
				left += period
				uncoiled.emit(unit)
			if boosted!=(sprint>.0):
				synchronize()
		Kind.Z062Pocketwatch:
			if not spent:
				left -= delta
				if left<=.0:
					spent = true
					left = .0
					burst.emit(unit)
		Kind.Z063Restorer,Kind.Z066StandingClock:
			if not spent and active:
				left -= delta
				if left<=.0:
					left += period
					chime.emit(unit)
		Kind.Z064Regulator:
			if active:
				if art.arm!=null and left>art.Arm.TOSS and left-delta<=art.Arm.TOSS:
					art.arm.raise_arm()
				left -= delta
				if left<=.0:
					left += period
					gesture = .0
					released.emit(unit)

## 保存机芯的滚动读数，避开所有节点和计时器引用。
func remember() -> PackedFloat32Array:
	return PackedFloat32Array([left,period,sprint,teeth,float(spent),gesture])

## [param state] 是同一身体在过去的六项刻度。没有对应记录时保留当前时刻。
func recall(state: PackedFloat32Array) -> void:
	if state.size()==6:
		left = state[0]
		period = state[1]
		sprint = state[2]
		teeth = roundi(state[3])
		spent = state[4]>.5
		gesture = state[5]
	synchronize()

## [param delta] 仅用来采样原生动作时间。死亡保持最后的触地姿态。
func _process(delta: float) -> void:
	if unit.is_node_ready() and is_instance_valid(art):
		art.pose(delta,left,period,sprint,teeth,spent,gesture,secured)
