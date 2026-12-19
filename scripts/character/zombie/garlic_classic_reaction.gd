## 原版大蒜厌恶状态机：停顿、表情、纵向改道与恢复啃食。
extends Node

## 原版物种规格与厌恶头部资格。
const Rules = preload("res://scripts/character/zombie/garlic_classic_chew.gd")
## 原版厌恶头图已存在于工程素材，不新增图像。
const FACE_PATH: String = "res://assets/reanim/Zombie_head_grossout.png"
## 有厌恶头图时，70厘秒停止啃食，170厘秒开始走，271厘秒解除厌恶。
const FACE_STOP: float = 0.70
const FACE_SHIFT: float = 1.70
const FACE_END: float = 2.71
## 无厌恶图时，原计数在第21厘秒直接跳到170。
const SHORT_SHIFT: float = 0.21
const SHORT_END: float = 1.22

## 当前真实僵尸及战局身份。
var _zombie: Zombie000Base
var _game: MainGameManager
var _round: int
## 厌恶时钟，仅在可活动的战斗秒中推进。
var _elapsed: float = 0.0
var _has_face: bool = false
## 新增冒险物种保留既有半秒反应，不擅自调整其设定。
var _classic: bool = false
var _stopped: bool = false
var _shifted: bool = false
var _active: bool = true
## 本状态是否取得限时停行动作，韧性抵抗停步不阻止后续改道。
var _holds_motion_stop: bool = false
## 本状态是否已经取得禁止啃食的门禁。
var _holds_attack_gate: bool = false
## 真实关节中的头部贴图及本状态隐藏的部件。
var _head: Sprite2D
var _original: Texture2D
var _gross: Texture2D
var _hidden: Array[Dictionary] = []

## [param zombie] 是已经完成真实闭颌的原僵尸。
func start(zombie: Zombie000Base) -> void:
	_zombie = zombie
	_game = Global.main_game
	_round = _game.curr_game_round
	_has_face = Rules.has_face(zombie)
	_classic = Rules.supports(zombie)
	zombie.signal_character_death.connect(_on_death,CONNECT_ONE_SHOT)
	zombie.signal_character_be_hypno.connect(_cancel,CONNECT_ONE_SHOT)
	_holds_motion_stop = zombie.apply_action_stop(get_instance_id(), _shift_time()) > 0.0
	set_physics_process(true)

## 厌恶改变行走方向的原生时间点，同时作为本次可申请的停步秒数。
func _shift_time() -> float:
	return (FACE_SHIFT if _has_face else SHORT_SHIFT) if _classic else 0.5

## 返回当前是否处在禁止再次啃食的厌恶窗口。
func active() -> bool:
	return _active

## 厌恶停步由本反应发起，只有其他硬控和战场暂停会中断改道计数。
func motion_paused() -> bool:
	return not _zombie.phase_allows_attack() or _zombie.is_hard_controlled(get_instance_id()) \
		or _zombie.curr_be_attack_status == Zombie000Base.E_BeAttackStatusZombie.IsDraggedUnder

## [param delta] 为可暂停的战斗秒，冻结期间不推进厌恶及换行。
func _physics_process(delta: float) -> void:
	if not is_instance_valid(_zombie) or _zombie.is_death or _zombie.is_queued_for_deletion() \
			or not is_instance_valid(_game) or _game!=Global.main_game or _game.curr_game_round!=_round:
		_cancel()
		return
	if motion_paused() or not _game.zombie_manager.is_game_running():
		return
	_elapsed += delta
	var shift: float = _shift_time() # 只有原作物种采用原版反应参数。
	var stop: float = FACE_STOP if _has_face else shift # 原版有脸者先停止啃食。
	var end: float = (FACE_END if _has_face else SHORT_END) if _classic else 1.5 # 改道后完整解除反应。
	if not _stopped and _elapsed+0.000001 >= stop:
		_stopped = true
		_holds_attack_gate = true
		_zombie.attack_component.disable_component(ComponentNormBase.E_IsEnableFactor.Garlic)
		if _has_face:
			_show_face()
		_play_yuck()
	if not _shifted and _elapsed+0.000001 >= shift:
		_shifted = true
		_release_motion_stop()
		_zombie.update_lane(true) # 由本状态统一持有禁止啃食的门禁。
	if _elapsed+0.000001 >= end:
		_cancel()

## 原作根据在场僵尸数限制厌恶音效，避免大量重叠。
func _play_yuck() -> void:
	var count: int = _game.zombie_manager.all_zombies_1d.size() # 当前实战僵尸数量。
	if count<=5 or (count<=10 and randi_range(0,1)==0):
		SoundManager.play_character_SFX("yuck")

## 替换真实头部 Sprite2D，保持关节、装备及原有颜色通道。
func _show_face() -> void:
	var correct: Node = _zombie.body.get_node_or_null(^"BodyCorrect") # 正式身体关节。
	if correct==null:
		return
	var heads: Array[Node] = correct.find_children("Anim_head1","Sprite2D",true,false) # 不包含死亡残肢。
	if heads.is_empty():
		return
	_head = heads[0] as Sprite2D
	if not _head.is_visible_in_tree() or not ResourceLoader.exists(FACE_PATH):
		return
	_gross = load(FACE_PATH) as Texture2D # 本地原版素材，按需加载。
	if _gross==null:
		return
	_original = _head.texture
	_head.texture = _gross
	for part: Node in correct.find_children("*","Sprite2D",true,false): # 原版关闭的下颌和舌头。
		if part.name in [&"Anim_head2",&"Anim_head_jaw",&"Anim_tongue"]:
			var sprite := part as Sprite2D # 仅修改自身透明度，不写共享状态乘色。
			_hidden.append({"sprite":sprite,"alpha":sprite.self_modulate.a})
			sprite.self_modulate.a = 0.0

## 只撤销本状态拥有的贴图和透明度；不覆盖掉头、装备和其他滤镜。
func _restore_face() -> void:
	if is_instance_valid(_head) and _gross!=null and _head.texture==_gross:
		_head.texture = _original
	for entry: Dictionary in _hidden:
		var sprite: Sprite2D = entry.sprite # 此状态先前隐藏的真实部件。
		if is_instance_valid(sprite):
			sprite.self_modulate.a = float(entry.alpha)
	_hidden.clear()

## 释放本状态持有的动作停顿。即使角色已经死亡，也必须让原生死亡动画继续推进。
## 不写直接动画倍率、不清理其他控制来源，也不重复发布已经释放的倍率。
func _release_motion_stop() -> void:
	if not _holds_motion_stop:
		return
	_holds_motion_stop = false
	if is_instance_valid(_zombie) and not _zombie.is_queued_for_deletion():
		_zombie.release_action_stop(get_instance_id())

## 死亡与其他终止事件共享同一退出事务，死亡攻击门禁交还原生死亡生命周期。
func _on_death() -> void:
	_finish()

## 正常结束、魅惑或失去战斗资格均经统一退出事务。
func _cancel() -> void:
	_finish()

## 先注销活动资格，再释放表现、速度与存活角色的攻击门禁，防止同步信号重入。
## 死亡路径也解除动作停顿，但不重新打开攻击组件；原生死亡流程负责永久禁用攻击。
func _finish() -> void:
	if not _active:
		return
	_active = false
	set_physics_process(false)
	_restore_face()
	_release_motion_stop()
	if _holds_attack_gate:
		_holds_attack_gate = false
		if is_instance_valid(_zombie) and not _zombie.is_death and not _zombie.is_queued_for_deletion():
			_zombie.attack_component.enable_component(ComponentNormBase.E_IsEnableFactor.Garlic)
	queue_free()
