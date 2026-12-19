## 火龙草在三行内寻找近处敌人，并按原版出手帧发出独立的火焰波。
extends Plant000Base

## 喷火声使用同一个原版事件的三个随机样本。
const BREATH_SOUND: AudioStream = preload("res://assets/adventure/plants/snapdragon/breath.tres")
## 种下后的最短起手时间、后续随机攻击间隔及无目标时的重查间隔，单位为战斗秒。
const FIRST_ATTACK_DELAY: float = 0.5
const MIN_ATTACK_INTERVAL: float = 1.85
const MAX_ATTACK_INTERVAL: float = 2.0
const EMPTY_RECHECK: float = 0.12
## 原版 30 FPS 攻击动画的 use_action 帧。
const BREATH_TIME: float = 19.0 / 30.0

## 一级单次火焰伤害，由出战卡和植物增益在喷出时修正。
@export var attack_value: int = 30

## 下次可以起手的剩余时间。
var _cooldown: float = FIRST_ATTACK_DELAY
## 起手所属的有效战局；实际喷出时消费，保证每次动画仅出手一次。
var _windup: RepeaterShotContext

## 入树前冻结的转职事件集合。
var _rules: Dictionary[String, bool] = {}
## 屠龙续攻资格；每次喷火后独立抽取，上一轮动作结束后保留至下一轮起手消费。
var _repeat_pending: RepeaterShotContext
## 火龙草的转职饰物随原生头部和茎部动作。
const PromotionArt = preload("res://scripts/adventure/plant_art/adventure_snapdragon_promotion_art.gd")
## 火焰索敌和实际攻击共用同一个范围解析入口。
const PromotionRules = preload("res://scripts/adventure/research/snapdragon_promotion_rules.gd")
## 转职基础攻值、续攻概率与速度的权威目录。
const Books = preload("res://scripts/adventure/research/research_snapdragon_promotion_books.gd")

## [param event] 是出生事务提供的单个冻结事件。
func configure_snapdragon_promotion(event: Dictionary) -> void:
	_rules[str(event.get("kind", ""))] = true
	attack_value = Books.PROMOTED_ATTACK_VALUE # 仅真实转职事件设置；无转职配方不触碰原生攻值。

## 原生动画组件同步冻结、减速和速度增益。
@onready var _animation: AnimationPlayer = ($AnimComponent as AnimComponentPlayer).animation_player
## 依据当前艺术方向判定喷火侧。
@onready var _visual: Node2D = $Body/BodyCorrect/SnapdragonVisual
## 喷火起手声的空间定位点。
@onready var _mouth: Marker2D = $Body/BodyCorrect/Mouth

## 展示实例只播放待机；正式出战实例启用索敌时钟。
func _ready() -> void:
	if plant_spawn_profile != null:
		PromotionArt.apply_to_body($Body/BodyCorrect, plant_spawn_profile.promotion_tier())
	super()
	set_physics_process(character_init_type == E_CharacterInitType.IsNorm)
	_animation.animation_finished.connect(_on_animation_finished)

## 用 [param delta] 推进有效战斗时间；攻击帧取自原生动画播放进度。
func _physics_process(delta: float) -> void:
	if _windup != null and not _windup.is_active():
		_windup = null
		_repeat_pending = null
	if _repeat_pending != null and not _repeat_pending.is_active():
		_repeat_pending = null # 上一轮或阶段的续攻资格不可延续到新战局。
	var game: MainGameManager = Global.main_game # 与棋盘、阶段和进攻行共同确认当前操作资格。
	if not _can_act(game):
		return
	_cooldown = maxf(0.0, _cooldown - delta * _animation.speed_scale * character_skill_attack_rate)
	if _animation.current_animation == &"attack":
		if _windup != null and _animation.current_animation_position >= BREATH_TIME:
			_release_breath(game)
		return
	if _cooldown > 0.0:
		return
	var blind_charge: bool = is_instance_valid(battle_phase_policy) and battle_phase_policy.allows_unbound_actor_charge(self)
	if not blind_charge and not SnapdragonFlame.has_target(game, plant_cell, _facing(), PromotionRules.columns(_rules)):
		_repeat_pending = null
		_cooldown = EMPTY_RECHECK
		return
	_windup = RepeaterShotContext.from_plant(self)
	if _windup == null:
		_repeat_pending = null
		_cooldown = EMPTY_RECHECK
		return
	var replay_rate: float = Books.REPEAT_SPEED if _repeat_pending != null and _repeat_pending.source_plant() == self else 1.0 # 只消费上一轮独立抽到的续攻。
	_repeat_pending = null
	_cooldown = randf_range(MIN_ATTACK_INTERVAL, MAX_ATTACK_INTERVAL) / replay_rate # 该轮完整冷却与动作同步缩短。
	_animation.play(&"attack", -1.0, character_skill_attack_rate * replay_rate)

## 核对 [param game] 的占格和开放行；休眠、控制和停战会阻止起手与喷出。
func _can_act(game: MainGameManager) -> bool:
	return (
		is_instance_valid(game) and game.is_ancestor_of(self)
		and game.main_game_progress == MainGameManager.E_MainGameProgress.MAIN_GAME
		and not is_death and not is_queued_for_deletion() and not is_sleeping and phase_allows_attack()
		and can_process() and not get_tree().paused and _animation.speed_scale > 0.0
		and is_instance_valid(plant_cell) and game.board == plant_cell.board
		and game.zombie_manager.is_lane_open(lane)
	)

## 胶片保留未完成喷火动作，独立已离手的火浪由执行时钟推进。
func phase_holds_animation() -> bool:
	return _windup != null and not phase_allows_attack()

## 返回当前角色朝向的世界 X 符号。
func _facing() -> float:
	return -1.0 if _visual.global_transform.x.x < 0.0 else 1.0

## 消费 [param game] 中的一次待发攻击；发出的火焰波独立于本株存活。
func _release_breath(game: MainGameManager) -> void:
	var shot: RepeaterShotContext = _windup # 先取走起手资格，动画结束补偿不会再次出手。
	_windup = null
	if shot == null or shot.source_plant() != self or not _can_act(game):
		return
	shot.attack_context = capture_attack_context()
	shot.cell_pitch = game.board.local_pitch(plant_cell)
	SoundManager.play_world_sfx(BREATH_SOUND, self, _mouth.global_position, 0.0, 1.0, &"snapdragon_breath")
	SnapdragonFlame.launch(shot, plant_cell, _facing(), battle_damage(attack_value), _rules.duplicate(), _mouth.global_position)
	_repeat_pending = shot if _rules.has("snapdragon_repeat") and randf() < Books.REPEAT_CHANCE else null

## [param animation_name] 为刚完成的原版动作。加速越过出手帧时仍只喷一次。
func _on_animation_finished(animation_name: StringName) -> void:
	if animation_name == &"attack":
		if _windup != null:
			_release_breath(Global.main_game)
		if _repeat_pending != null and _repeat_pending.is_active() and _repeat_pending.source_plant() == self:
			_cooldown = 0.0 # 完整结束上一轮动作后允许续攻起手；由下一次有效起手消费资格。
		else:
			_repeat_pending = null
	elif animation_name not in [&"idle", &"idle2", &"idle3"]:
		return
	var roll: int = randi_range(1, 16) # 三个原版待机动作的权重为 10、5、1。
	var idle: StringName = &"idle" # 待机结束后挑选下一个片段，出战和展示共享权重。
	if roll > 15:
		idle = &"idle3"
	elif roll > 10:
		idle = &"idle2"
	_animation.play(idle)
