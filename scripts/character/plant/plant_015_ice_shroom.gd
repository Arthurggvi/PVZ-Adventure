## 寒冰菇只在清醒引信完成或原生碾压触发时爆发，不以任意死亡作为引信。
extends Plant000Base
class_name Plant015IceShroom

## 出生时按冻结的转职次数装配常驻配饰。
const PromotionArt = preload("res://scripts/adventure/plant_art/adventure_ice_shroom_promotion_art.gd")
## 清醒至释放的原版正常动作时间。
const FUSE_SECONDS: float = 1.0
## 唯一引爆组件；原有音效、冰雾和转职结算保持不变。
@onready var bomb_component: BombComponentIce = $BombComponent
## 已推进的引信动作秒数；睡眠中不推进。
var _fuse_elapsed: float = 0.0

## [param uid] 与 [param events] 为出生时冻结的卡片与转职。
func configure_promotions(uid: String, events: Array[Dictionary]) -> void:
	($BombComponent as BombComponentIce).configure_promotions(uid, events)

## 展示、图鉴和花园实例从未启动引信。
func _ready() -> void:
	set_physics_process(false)
	if plant_spawn_profile != null:
		var rank: int = plant_spawn_profile.promotion_tier() # 外观按转数统一，独立于本卡的引爆词条。
		if rank > 0:
			PromotionArt.apply_to_body($Body/BodyCorrect, rank)
	super()

## 仅真实出战株启动固定引信；避免随机待机倍率改变原版一秒引信。
func ready_norm() -> void:
	random_speed_range = Vector2.ONE
	super()
	sleep_component.signal_is_sleep.connect(_sync_fuse)
	sleep_component.signal_not_is_sleep.connect(_sync_fuse)
	_sync_fuse()

## 白天休眠或唤醒均由原生 SleepComponent 决定；重新入眠取消本轮引信。
func _sync_fuse() -> void:
	_fuse_elapsed = 0.0
	set_physics_process(not is_sleeping and not is_death)

## [param delta] 为可暂停的游戏秒；实际动作停滞时，原膨胀动画与引信一起停滞。
func _physics_process(delta: float) -> void:
	if is_death or is_queued_for_deletion() or is_sleeping:
		set_physics_process(false)
		return
	if not bomb_component.is_enabling or not _battle_running() or not phase_allows_attack():
		return
	_fuse_elapsed += delta * speed_factor_product()
	if _fuse_elapsed + 0.00001 >= FUSE_SECONDS:
		_detonate()

## 避免预种植及非战斗阶段提前消耗引信。
func _battle_running() -> bool:
	var game: MainGameManager = Global.main_game
	return is_instance_valid(game) and game.is_ancestor_of(self) and game.main_game_progress == MainGameManager.E_MainGameProgress.MAIN_GAME

## 只在实际清醒、存活且未消费引信时允许释放，先占用原组件一次性门禁再退出。
func _detonate() -> void:
	if is_death or is_queued_for_deletion() or is_sleeping or not bomb_component.is_enabling or bomb_component.is_bomb or not _battle_running():
		return
	if not bomb_component.bomb_once():
		return
	set_physics_process(false)
	if not is_death:
		character_death()

## 引信及膨胀动画只在植物可生产攻击的相位推进。
func phase_holds_animation() -> bool:
	return not phase_allows_attack()

## 原版清醒的冰菇吸引僵尸啃食，但不会因此掉血；睡着的冰菇仍可正常被吃掉。
func be_zombie_eat(attack_value: int, attacker: Zombie000Base, receipt: Variant = null) -> void:
	if is_sleeping:
		super(attack_value, attacker, receipt)
	else:
		HpComponent.reset_hit_receipt(receipt,self)

## 巨人等真实碾压允许清醒冰菇秒触；保留已有无敌、护卫、献祭等冒险保护。
func be_hit_instantly(scope: CombatHitScope, suppress_language: bool = false) -> void:
	if scope != null and scope.plant_impact == CombatHitScope.PlantImpact.CRUSH and not suppress_language \
			and not is_sleeping and not is_death and not is_queued_for_deletion() and bomb_component.is_enabling and phase_allows_attack():
		var health := hp_component as HpComponentPlant
		if health != null and health.intercept_lethal_plant_hit(scope):
			return
		_detonate()
		return
	super(scope,suppress_language)
