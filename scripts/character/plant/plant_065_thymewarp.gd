## 逆时草只负责种下后的引信和自然消耗。第零帧提交整场回溯，之后铲除不能截断回场。
extends Plant000Base

## 离手后的战场时钟与目标快照，展示实例不创建。
const WarpField = preload("res://scripts/battle/thymewarp_field.gd")
## 原始 TimeBeforeWarpStart，单位为有效动作秒。
const START_DELAY := 0.1

## 与图鉴、花园共用分层动画，施法时改由战场时钟定位。
@onready var _animation: AnimationPlayer = ($AnimComponent as AnimComponentPlayer).animation_player
## 尚未交给战场的准备时间，冻结和停火期间保持。
var _remaining := START_DELAY
## 轮末保存或植物历史恢复都不能再次发布同一次传送。
var _released := false
## 仅在出生阶段写入。传送开始后把冻结的分支交给战场，不再依赖这株植物。
var _promotions: Dictionary[String, Dictionary] = {}

## [param event] 来自已校验的出战卡配方，相同事件重复安装不会增加次数。
func configure_thymewarp_promotion(event: Dictionary) -> void:
	_promotions[event.kind] = event

## 展示和我是僵尸模式只播放待机，正常消耗不留下可复生的尸体。
func _ready() -> void:
	var battle := character_init_type == E_CharacterInitType.IsNorm and not is_zombie_mode # 正式种植实例。
	if battle:
		death_recording_enabled = false
	super()
	_animation.play(&"idle")
	set_physics_process(battle)

## [param delta] 为战斗秒。预种植、暂停、冻结和相位关闭期间不得提前快照目标。
func _physics_process(delta: float) -> void:
	if is_death or is_queued_for_deletion() or get_tree().paused:
		return
	if _released:
		_consume() # 轮间存档只带走已消费标记，不把旧场僵尸或声音带入新一轮。
		return
	var game: MainGameManager = Global.main_game # 只允许本局原生种植事务提交。
	if not is_instance_valid(game) or game.main_game_progress != MainGameManager.E_MainGameProgress.MAIN_GAME \
			or is_sleeping or is_cold_frozen() or is_activity_blocked() or not phase_allows_attack() \
			or not phase_allows_aim() or not BattlePhasePolicy.execution_open(game):
		return
	_remaining = maxf(0.0, _remaining - delta * speed_factor_product())
	if _remaining > 0.0:
		return
	var battle := RepeaterShotContext.from_plant(self) # 同时复核格子、轮次和实际占用者。
	if battle == null:
		return
	_released = true
	set_physics_process(false)
	var field := WarpField.new() # 场负责回收所有临时离场资格，寿命独立于母株。
	game.bombs.add_child(field)
	field.bloom_finished.connect(_consume, CONNECT_ONE_SHOT)
	field.begin(battle, _animation, global_position, _promotions)

## 原施法动画消隐后归还地块；外部已清除的实例不会再触发死亡。
func _consume() -> void:
	set_physics_process(false)
	if not is_death and not is_queued_for_deletion():
		is_can_death_language = false
		character_death_disappear()

## 轮末快照保留已发布标记，不保存战场持有的临时对象。
func gat_save_game_data_plant() -> Dictionary:
	var state := super() # 原生生命及模仿身份。
	state["thymewarp_released"] = _released
	return state

## [param state] 仅接受布尔标记，未携带该字段的预种植按尚未释放处理。
func accepts_save_state(state: Dictionary) -> bool:
	return super(state) and state.get("thymewarp_released", false) is bool

## [param state] 不能撤回已经离手的施法。读档后等首次物理步再归还占格。
func load_game_data_plant(state: Dictionary) -> void:
	super(state)
	_released = _released or bool(state.get("thymewarp_released", false))
