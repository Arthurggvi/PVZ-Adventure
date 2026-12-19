## 毁灭菇使用独立的原版引信，并在出生时同步本体与引爆配色。
extends Plant000Base
class_name Plant016DoomShroom

## 原版清醒引信一秒；与动画共用实际行动速度。
const FUSE_SECONDS: float = 1.0
const ClassicRules = preload("res://scripts/character/plant/doom_shroom_classic_rules.gd")
## 与图鉴和卡面共用的转职配色。
const PromotionArt = preload("res://scripts/adventure/plant_art/adventure_doom_shroom_promotion_art.gd")

## 使用原生音效、灰烬爆炸与一次性引信。
@onready var bomb_component: BombComponentNorm = %BombComponent
## 出战时冻结的特殊效果配置。
var _rules: Dictionary[String, Dictionary] = {}
## 普通僵尸与僵王各自的基础伤害加算比例。
var _base_gain: Array[float] = [0.0, 0.0]
## 普通僵尸与僵王各自的最终伤害倍率。
var _final_gain: Array[float] = [1.0, 1.0]
## 只有需要改变伤害结算的词条才接管原生范围。
var _has_promoted_blast: bool = false
## 可选本场永久坑洞；默认仍是原版180秒恢复。
var permanent_crater: bool=false
## 只在真实战斗中推进的引信，不由普通死亡触发。
var _fuse_elapsed: float = 0.0

## 入树前冻结合法 [param events]，使白天首次睡眠判断读到昼。
func configure_promotions(events: Array[Dictionary]) -> void:
	for event: Dictionary in events: # 灭和涤同 kind，但基础增幅必须独立累加。
		var kind: String = event["kind"] # 其余异类词条按所属效果保存。
		if kind == "doom_damage":
			_base_gain[0] += float(event["normal"])
			_base_gain[1] += float(event["boss"])
		elif kind == "doom_final":
			_final_gain[0] *= float(event["normal"])
			_final_gain[1] *= float(event["boss"])
		else:
			_rules[kind] = event.duplicate(true)
		_has_promoted_blast = _has_promoted_blast or kind != "doom_day"
	if _rules.has("doom_day"):
		is_sleep_in_day = false

## 冻结本体和炸弹表现的转职色。展示、图鉴和花园实例没有战斗引信。
func _ready() -> void:
	set_physics_process(false)
	if plant_spawn_profile != null:
		var rank: int = plant_spawn_profile.promotion_tier() # 配色按转数确定，独立于转职书的爆炸效果。
		if rank > 0:
			PromotionArt.apply_to_body($Body/BodyCorrect, rank)
			bomb_component.bomb_effect.promotion_visual_rank = rank
	super()

## 清醒时推进确定的一秒，避免随机待机倍率改变引信。
func ready_norm() -> void:
	random_speed_range = Vector2.ONE
	super()
	sleep_component.signal_is_sleep.connect(_sync_fuse)
	sleep_component.signal_not_is_sleep.connect(_sync_fuse)
	_sync_fuse()

## 原生爆炸组件仍负责音效、特效与单次门禁。
func ready_norm_signal_connect() -> void:
	super()
	bomb_component.signal_bomb_once.connect(_create_crater_at_current_cell)
	bomb_component.damage_resolver = _resolve_blast
	bomb_component.phase_resolver_factory = _prepare_phase_blast

## 入睡撤销本轮引信，唤醒后从零开始。
func _sync_fuse() -> void:
	_fuse_elapsed = 0.0
	is_idle = is_sleeping or not _battle_running()
	set_physics_process(not is_sleeping and not is_death)

## 预种植与离场不消耗引信，暂停和控制沿用动作时钟。
func _battle_running() -> bool:
	var game: MainGameManager = Global.main_game
	return is_instance_valid(game) and game.is_ancestor_of(self) and game.main_game_progress == MainGameManager.E_MainGameProgress.MAIN_GAME

func _physics_process(delta: float) -> void:
	if is_death or is_queued_for_deletion() or is_sleeping:
		set_physics_process(false)
		return
	if not bomb_component.is_enabling or not _battle_running() or not phase_allows_attack():
		return
	is_idle = false
	_fuse_elapsed += delta * speed_factor_product()
	if _fuse_elapsed + 0.00001 >= FUSE_SECONDS:
		_detonate()

## 一次性引信先结算伤害与弹坑，再消耗植物。
func _detonate() -> void:
	if is_death or is_queued_for_deletion() or is_sleeping or not bomb_component.is_enabling or bomb_component.is_bomb or not _battle_running():
		return
	if not bomb_component.bomb_once():
		return
	set_physics_process(false)
	if not is_death:
		character_death()

## 引信在黑白生产；原生范围和转职连锁由相同首爆执行器保存。
func phase_holds_animation() -> bool:
	return not phase_allows_attack()

func _prepare_phase_blast(task: PhaseBlastTask) -> bool:
	task.exclude_ladders = true
	task.fire_based = false
	task.doom_cell = plant_cell if not _rules.has("doom_screen") else null
	if _has_promoted_blast:
		var shot: RepeaterShotContext = RepeaterShotContext.from_plant(self)
		if shot == null:
			return false
		var blast: AdventureDoomBlast = AdventureDoomBlast.prepare(shot, bomb_component, _resolve_damage(), _final_gain, _rules)
		task.executor = blast
		task.resolver = blast.start_prepared.bind(task.shape, task.pose, task.radius, _rules.has("doom_screen"))
	return true

## 原版只保护已激活毁灭菇免受啃食；休眠时照常受伤。
func be_zombie_eat(attack_value: int, attacker: Zombie000Base, receipt: Variant = null) -> void:
	if is_sleeping:
		super(attack_value, attacker, receipt)
	else:
		HpComponent.reset_hit_receipt(receipt, self)

## 清醒时受到真实碾压立即引爆，休眠、普通伤害及铲除不会引爆。
func be_hit_instantly(scope: CombatHitScope, suppress_language: bool = false) -> void:
	if scope != null and scope.plant_impact == CombatHitScope.PlantImpact.CRUSH and not suppress_language \
			and not is_sleeping and not is_death and not is_queued_for_deletion() and bomb_component.is_enabling and _battle_running() and phase_allows_attack():
		var health := hp_component as HpComponentPlant
		if health != null and health.intercept_lethal_plant_hit(scope):
			return
		_detonate()
		return
	super(scope, suppress_language)

## 引爆时使用当前占格。昼跳过完整坑洞事务，也保留同格其他植物。
func _create_crater_at_current_cell() -> void:
	if not _rules.has("doom_day") and is_instance_valid(plant_cell):
		plant_cell.create_crater(permanent_crater)

## 返回普通敌人和僵王各自已计入基础增幅的伤害，出战星级和光环只读一次。
func _resolve_damage() -> Vector2i:
	var base: int = bomb_component.bomb_value # 原场景的基础伤害，普通与僵王共享。
	return Vector2i(battle_damage(roundi(base * (1.0 + _base_gain[0]))),
		battle_damage(roundi(base * (1.0 + _base_gain[1]))))

## 未转职与转职首爆统一使用原版圆形目标；尽仅扩展其自身范围。
func _resolve_blast() -> bool:
	var battle := RepeaterShotContext.from_plant(self)
	if battle == null or not battle.is_active():
		return true
	if not _rules.has("doom_screen"):
		ClassicRules.clear_ladders(plant_cell)
	if _has_promoted_blast:
		AdventureDoomBlast.begin(battle, bomb_component, _resolve_damage(), _final_gain, _rules)
	else:
		CombatExplosion.resolve_plant_blast(ClassicRules.areas(bomb_component), lane,
			bomb_component.bomb_lane, bomb_component.can_attack_zombie_status,
			bomb_component.resolved_damage(), true, capture_attack_context(), -1, true, Callable(), false,
			null, Vector2.ZERO, null, int(plant_type))
	return true
