## 惊喜盒僵尸。礼物会按小丑原有的随机计时开封，撞见观众也会抢先拆包。
extends Zombie016Jackbox

## 原画层。
const PlayerCels := preload("res://scripts/character/zombie/carnival/performer.gd")
## 走步、扑咬、翻倒和开盖原画。
var _ink := load("res://assets/adventure/carnival/rush/parcel.webp") as Texture2D
## 金属扣随礼盒一起被取走。
const Props := preload("res://scripts/character/zombie/carnival/trinkets.gd")
## 战场脚点查询。
const Parade := preload("res://scripts/character/zombie/carnival/parade.gd")
## 交替的下蹲和踏步。完整一步后才换重心。
const STEP := [0,4,1,5,2,6,3,7]
## 磁力菇吸走礼物后的步态。
const EMPTY := [8,8,9,9,8,8,11,9]
## 手空出来了才去咬人。
const BITE := [8,9,10,10,11,11]
## 开盖曝光，在弹簧弹起前后各压两拍。
const LID := [16,16,16,17,17,18,18,18,19,19,19,19]
## 被摘走时要将原生动画状态机一并切回。
var _walk_rate := 2.0

## 真实战斗和图鉴共用同一套原画。
func _ready() -> void:
	super()
	var paper := PlayerCels.new() # 画的脚跟贴近原生圆影。
	paper.dress(self,_ink,139.0)
	Props.dress(iron_node,0,60.0)

## [param value] 为开始咬合时先检查金属礼物是否仍在。
func change_is_attack(value: bool) -> void:
	super(value)
	if value and not is_pop and iron_type == IronType.IronItem:
		_strigger_bomb()

## 只在场内启用一次。原生引信和接触可能在同一帧到达。
func _strigger_bomb() -> void:
	if is_pop or is_death or not bomb_component_jackbox.is_enabling or iron_type != IronType.IronItem:
		return
	if Parade.under(self) == null or is_action_suspended():
		bomb_component_jackbox.jack_bomb_timer.start_scaled(0.45)
		return
	super()
	bomb_component_jackbox.jack_bomb_timer.stop()
	move_component.update_move_factor(true,MoveComponent.E_MoveFactor.IsCharacter)
	attack_component.update_is_attack_factors(false,AttackComponentBase.E_IsAttackFactors.Character)
	_walk_rate = anim_component.get_animation_origin_speed()
	anim_component.set_animation_origin_speed(1.25)
	anim_component.owner_update_speed(speed_factor_product())

## 吸走金属扣能在笑脸弹出后最后一刻取消开盒。取消时恢复速度和空手索敌，禁止旧动画继续执行消失轨。
func loss_iron_item() -> void:
	super()
	if not is_pop or is_death or bomb_component_jackbox.is_bomb:
		return
	is_pop = false
	($Body/Footlights as PlayerCels).stumble(&"receipt")
	var state := $AnimationTree.get("parameters/StateMachine/playback") as AnimationNodeStateMachinePlayback # 丢盒改用原生步行与啃咬。
	state.start(&"Zombie_jackbox_walk")
	anim_component.set_animation_origin_speed(_walk_rate)
	anim_component.owner_update_speed(speed_factor_product())
	move_component.update_move_factor(false,MoveComponent.E_MoveFactor.IsCharacter)
	attack_component.update_is_attack_factors(true,AttackComponentBase.E_IsAttackFactors.Character)

## 倒在揭盖途中不再执行尚未提交的动画事件。
func character_death() -> void:
	if is_pop and not bomb_component_jackbox.is_bomb:
		is_pop = false
		var state := $AnimationTree.get("parameters/StateMachine/playback") as AnimationNodeStateMachinePlayback # 原开盒片段没有死亡过渡。
		state.start(&"Zombie_jackbox_death")
		anim_component.set_animation_origin_speed(_walk_rate)
		anim_component.owner_update_speed(1.0)
	super()

## [param paper] 取原生开盒进度保证笑脸弹出来才爆炸。[param _dt] 已在共用画层计入动作时钟。
func carnival_pose(paper: PlayerCels, _dt: float) -> void:
	if is_pop:
		var t := paper.track.get_current_play_position() if paper.track.get_current_node()==&"Zombie_jackbox_pop" else 0.0 # 真实开盖轴。
		var i := clampi(int(t * LID.size() / 1.25),0,LID.size()-1) # 末帧吐舌定格。
		paper.pose(LID[i],Vector2.ZERO,0.0,Vector2(1.07,0.90) if i==2 else Vector2.ONE)
	elif iron_type != IronType.IronItem:
		if is_attack:
			paper.pose(BITE[paper.exposure(0.54,BITE.size())])
		else:
			paper.pose(EMPTY[paper.exposure(0.75,EMPTY.size())])
	elif is_show:
		paper.pose(0,Vector2(0,-1.5*sin(paper.clock*4.0)))
	else:
		paper.pose(STEP[paper.exposure(0.90,STEP.size())])
