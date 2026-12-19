## 三叶草联动与绒球再生的独立时钟；仍使用蒲公英原有发射及动画入口。
extends RefCounted

## 三叶草联动只向本行与上下相邻行发射，不受普攻索敌数量影响。
const LANES: Array[int] = [0, 1, -1]
## 固定联动数量及随机离手间隔，单位为动作秒。
const SEEDS: int = 12
const GAP: Vector2 = Vector2(0.01, 0.05)
## 风吹动画起手的原始离手帧与绒球再生时间。
const RELEASE: float = 4.0 / 30.0
const REGROW: float = 10.0
const REGROW_CLIP: float = 62.0 / 30.0
## 一级小种子的基础伤害。
const DAMAGE: int = 40
## 原版联动及再生的独立音效。
const WIND_SOUND: AudioStream = preload("res://assets/adventure/plants/dandelion/audio/wind.tres")
const REGROW_SOUND: AudioStream = preload("res://assets/adventure/plants/dandelion/audio/regrow.tres")

## 正在吹散与恢复的原战局。
var _shot: RepeaterShotContext
## 本轮按真实开放行均分。
var _lanes: Array[int] = []
## 吹散至恢复的剩余动作秒。
var _remaining: float = 0.0
## 下一颗种子离手的剩余动作秒。
var _next: float = 0.0
## 本轮已发射数量。
var _fired: int = 0
## 第一颗离手时冻结的伤害。
var _damage: int = 0
## 再生收尾动画仅播放一次。
var _regrowing: bool = false

## 是否仍处于吹秃状态。
func active() -> bool:
	return _remaining > 0.0

## [param plant] 吹散的原株；[param shot] 是真实占格的战局；[param animation] 为原动画播放器。
func begin(plant: Plant000Base, shot: RepeaterShotContext, animation: AnimationPlayer) -> bool:
	if active() or shot == null or not shot.is_active():
		return false
	_lanes.clear()
	for offset: int in LANES: # 只用当前开放攻防行。
		if shot.game.zombie_manager.is_lane_open(plant.lane + offset):
			_lanes.append(plant.lane + offset)
	if _lanes.is_empty():
		return false
	_shot = shot
	_remaining = REGROW
	_next = RELEASE
	_fired = 0
	_regrowing = false
	animation.stop()
	animation.play(&"special_attack_start", -1.0, 1.0 / _promotion_rate(plant))
	return true

## [param plant] 与 [param elapsed] 提供原株及受控动作秒；[param animation] 负责原版状态。
## [param wind_launch] 和 [param launch] 为音效挂点，[param emit_seed] 是原株共享发射入口。
## 返回 true 表示绒球已恢复或原来源已失效。
func advance(plant: Plant000Base, elapsed: float, animation: AnimationPlayer,
		wind_launch: Marker2D, launch: Marker2D, emit_seed: Callable) -> bool:
	if _shot == null or not _shot.is_active() or _shot.source_plant() != plant:
		reset()
		return true
	var action_seconds: float = elapsed / _promotion_rate(plant) # 固定普攻攻速词条不加速吹秃恢复。
	_remaining -= action_seconds
	_next -= action_seconds
	while _fired < SEEDS and _next <= 0.0:
		if _fired == 0:
			_shot.attack_context = plant.capture_attack_context()
			_damage = plant.battle_damage(DAMAGE)
			SoundManager.play_world_sfx(WIND_SOUND, plant, wind_launch.global_position, 0.0, 1.0, &"dandelion_wind")
		var row: int = _lanes[_fired % _lanes.size()] # 原版轮流均分小种子。
		_fired += 1
		_next += randf_range(GAP.x, GAP.y)
		if plant.lane != _shot.lane:
			continue
		if not _shot.game.zombie_manager.is_lane_open(row):
			row = plant.lane
		if _shot.game.zombie_manager.is_lane_open(row):
			emit_seed.call(_shot, row, _damage, true)
	if _remaining <= 0.0:
		reset()
		return true
	if _remaining <= REGROW_CLIP and not _regrowing:
		_regrowing = true
		animation.play(&"special_attack_spawn_ready", -1.0, 1.0 / _promotion_rate(plant))
		SoundManager.play_world_sfx(REGROW_SOUND, plant, launch.global_position, 0.0, 1.0, &"dandelion_regrow")
	return false

## [param plant] 的吹秃开始动画结束，保持原光秃待机，不覆盖已开始的再生。
func on_start_finished(plant: Plant000Base, animation: AnimationPlayer) -> void:
	if active() and not _regrowing:
		animation.play(&"special_attack_idle_loop", -1.0, 1.0 / _promotion_rate(plant))

## 清除原战局与待发种子；已发弹体不受影响。
func reset() -> void:
	_shot = null
	_remaining = 0.0
	_lanes.clear()

## 返回 [param plant] 的纯转职攻速因子，避免联动时钟被该数值二次强化。
func _promotion_rate(plant: Plant000Base) -> float:
	return maxf(0.001, float(plant.influence_speed_factors.get(Character000Base.E_Influence_Speed_Factor.AdventurePromotionAttackRate, 1.0)))
