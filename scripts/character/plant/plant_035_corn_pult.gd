## 玉米投手沿用原生随机装填与离手动画，以出战转数选择常驻配饰。
extends Plant000Base
class_name Plant035CornPult

## 正常投掷和相位延迟攻击共用同一规划。
const Volley=preload("res://scripts/adventure/research/corn_volley.gd")
const Deferred=preload("res://scripts/battle/phase_deferred_call.gd")
const CornPultArt=preload("res://scripts/adventure/plant_art/adventure_corn_pult_promotion_art.gd")
const Power=Volley.Power
## 原生装填概率、目标记录和离手帧均使用同一组件。
@onready var attack_component: AttackComponentBulletCorn = $AttackComponent
## 一次出战的全部词条。
var _powers: int = 0
## 每枚非黄油投掷增加一层，黄油谱系清空。
var _volley:=Volley.new()
var gambler_stacks: int:
	get:
		return _volley.stacks
	set(value):
		_volley.stacks=value
## 赌徒只叠加在这次固定的转职攻速上，不覆盖其他状态因素。
var _fixed_attack_rate: float = 1.0

## 用本株冻结的出战转数初始化帽子、眼镜和卷胡子。
func _ready() -> void:
	if plant_spawn_profile != null:
		CornPultArt.apply_to_body($Body/BodyCorrect, plant_spawn_profile.promotion_tier())
	super()

## [param events] 经正式研究卡校验后在节点入场前传入。
func configure_promotions(events: Array[Dictionary]) -> void:
	for event: Dictionary in events: # 每阶只拥有实际选择的事件。
		match String(event.kind):
			"corn_popcap": _powers |= Power.HAT
			"corn_slippery": _powers |= Power.SLIPPERY
			"corn_airraid": _powers |= Power.AIR
			"corn_butter_day": _powers |= Power.BUTTER_DAY
			"corn_poison": _powers |= Power.POISON
			"corn_gambler": _powers |= Power.GAMBLER
			"corn_green": _powers |= Power.GREEN
			"corn_genetic": _powers |= Power.GENETIC

## 普通投手保留原版。绿色食品在装填时就禁止黄油分支与黄油贴图。
func ready_norm_signal_connect() -> void:
	super()
	signal_update_speed.connect(attack_component.owner_update_speed)
	if _powers == 0:
		return
	_fixed_attack_rate = float(influence_speed_factors.get(E_Influence_Speed_Factor.AdventurePromotionAttackRate, 1.0))
	if _powers & Power.GREEN:
		attack_component.p_butter = 0.0
	if _powers & Power.BUTTER_DAY:
		attack_component.detect_component.configure_active_scope(DetectComponent.ActiveQuery.Scope.NEIGHBOR_FORWARD)
	elif _powers & Power.AIR:
		attack_component.air_raid_enabled = true
		attack_component.air_payloads = _air_payloads
		attack_component.detect_component.configure_active_scope(DetectComponent.ActiveQuery.Scope.FIELD, -1.0, _air_target_allowed)
	if _powers & Power.GAMBLER:
		body.draw.connect(_draw_gambler)
	attack_component.install_shoot_override(_release_volley,AttackComponentBulletBase.PayloadTargetRequirement.UNBOUND)
	attack_component.enable_readable_throws()

## 当前合法载荷按实际能力分开；无黄油的绿色食品绝不借用原生本行许可。
func _air_payloads(target: Character000Base) -> int:
	var game: MainGameManager=Global.main_game
	if not is_instance_valid(game):
		return 0
	return Volley.air_payloads(game,target,lane,global_position.x,attack_component.can_attack_zombie_status,attack_component.p_butter)

func _air_target_allowed(target: Character000Base) -> bool:
	return _air_payloads(target) != 0

## 一次离手发完有限的投掷计划，每粒及每块额外黄油按顺序应用赌徒。
func _release_volley() -> void:
	var shot: RepeaterShotContext=RepeaterShotContext.from_plant(self)
	if shot==null or attack_component._aimed_lane<0:
		return
	var origin: Vector2=attack_component.release_origin()
	var lead: float=attack_component.release_delay()
	var butter: bool=attack_component.attack_bullet_type==BulletRegistry.BulletType.Bullet011Butter
	if attack_component.phase_charges_unbound():
		var sfx: StringName=attack_component.attack_sfx if attack_component.is_first_animated_volley() else &""
		var task: PhaseCombatTask=Deferred.capture(Volley.execute_deferred.bind(_volley,shot,_powers,attack_component.can_attack_zombie_status,global_position.x,attack_component.p_butter,origin,lead,butter,sfx))
		battle_phase_policy.store_committed_attack(task)
		attack_component.signal_shoot_bullet.emit()
		return
	var target: Character000Base=attack_component.last_target_enemy if is_instance_valid(attack_component.last_target_enemy) else null
	var aim: Vector2=attack_component.last_target_enemy_global_pos
	var row: int=target.lane if target!=null and target.lane>=0 else attack_component._aimed_lane
	var success: bool=_volley.release(shot,_powers,attack_component.can_attack_zombie_status,global_position.x,attack_component.p_butter,target,origin,aim,row,lead,butter,attack_component.can_throw_butter(),attack_component.signal_shoot_bullet.emit)
	if success:
		if (_powers & Power.GAMBLER)!=0:
			body.queue_redraw()
		if attack_component.is_first_animated_volley():
			attack_component.play_throw_sfx(origin)

## 赌徒层数只在出手改变时重画，用近根部的蓄力粒粒提示连投与清空。
func _draw_gambler() -> void:
	var visible_stacks: int = mini(7, gambler_stacks) # 显示容量只限制画布标记。
	for index: int in range(visible_stacks): # 弧形指示随原株一起移动。
		var orbit: Vector2 = Vector2.RIGHT.rotated(0.25 + index * 0.39) # 沿真实株脚布置，不遮脸或帽子。
		var point: Vector2 = orbit * Vector2(39, 14) + Vector2(0, -8) # 细碎金粒勾勒在草地上。
		body.draw_circle(point, 5.1, Color(0.32, 0.15, 0.07, 0.79), true, -1, true)
		body.draw_circle(point - Vector2(0.6, 0.8), 3.8, Color(1.0, 0.77, 0.22), true, -1, true)
		body.draw_circle(point - Vector2(1.3, 1.6), 1.45, Color(1.0, 0.99, 0.73), true, -1, true)
