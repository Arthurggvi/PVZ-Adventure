## 火炬经过强化的不可变来源。单弹持有一份，转化与命中无需再读取火炬。
extends RefCounted

const Negative = preload("res://scripts/adventure/adventure_plant_negative_effects.gd")
const KIND = Negative.Kind
## 数值由统一火炬书目提供。
const TorchRules = preload("res://scripts/adventure/research/research_torchwood_promotion_books.gd")
## 过火弱化持续伤害使用公共状态的后备来源通道，不覆盖更强原生状态。
const PERIODIC_SOURCE := {"fallback_only": true, "final_multiplier": TorchRules.PERIODIC_DAMAGE_MULTIPLIER}
var shot: RepeaterShotContext
var rules: Dictionary = {}
var factor: float = 1.0
var randomize_payload: bool = false
## 同一火炬的不可变引爆上下文，逐弹命中复用来源回调。
var _detonation_context: Dictionary
const PassVisual = preload("res://scripts/adventure/research/torchwood_pass_visual.gd")

## 主色与分支一致。四转优先，低阶取已选最高阶；原图与原火豆不换素材。
static func tint_for(selected: Dictionary) -> Color:
	if selected.has("torchwood_loki"):
		return Color("d69aff")
	if selected.has("torchwood_world_end"):
		return Color("ff8252")
	if selected.has("torchwood_degradation"):
		return Color("b88cff")
	if selected.has("torchwood_knockback"):
		return Color("ffe49a")
	if selected.has("torchwood_poison"):
		return Color("a1ed62")
	if selected.has("torchwood_detonation"):
		return Color("ffbd66")
	if selected.has("torchwood_electric"):
		return Color("73e4ff")
	return Color("ff9a42")

func tint() -> Color:
	return tint_for(rules)

## 高阶主焰与低阶命中词条采用双色火舌。
func accent() -> Color:
	if rules.has("torchwood_electric"):
		return Color("72dfff")
	if rules.has("torchwood_poison"):
		return Color("adeb72")
	return Color("ffd18b")

func present(point: Vector2, direction: Vector2) -> void:
	PassVisual.emit(shot.game, point, direction, shot.source_id, tint(), accent(), randomize_payload, factor)

## 按统一转职目录加算同株的百分比；火炬本身星级不再次放大发射植物的伤害。
static func capture(plant: Plant000Base, selected: Dictionary) -> RefCounted:
	var context: RepeaterShotContext = RepeaterShotContext.from_plant(plant)
	if context == null or selected.is_empty():
		return null
	var infusion = (load("res://scripts/adventure/research/torchwood_infusion.gd") as Script).new()
	infusion.shot = context
	infusion.rules = selected.duplicate(true)
	for rule: Dictionary in selected.values():
		infusion.factor += float(rule.bonus)
	infusion.randomize_payload = selected.has("torchwood_loki")
	return infusion

## [param bullet] 真正经过的实体；记录唯一印记后，原伤害只乘一次。
func grant(bullet: Bullet000Base, heading: Vector2 = Vector2.ZERO) -> void:
	if not bullet.can_receive_native_torchwood() or bullet.torchwood_infusion != null:
		return
	var previous: float = bullet.torchwood_factor() # 已有基础点火时按加算差额缩放。
	bullet.torchwood_infusion = self
	bullet.scale_projectile_damage(bullet.torchwood_factor() / previous)
	bullet.show_torchwood_infusion()
	var facing: Vector2 = bullet.direction if heading.is_zero_approx() and bullet is Bullet000NormBase else heading
	present(bullet.global_position, facing if not facing.is_zero_approx() else Vector2.RIGHT)

## 对实际承伤者 [param target] 施加状态。[param charge_weight] 只限制火炬自身的引爆贡献。
## [param hit_tags] 标记本次实伤已触发的反应，直击与溅射合并后只结算一次灼火。
func after_hit(target: Character000Base, charge_weight: float = 1.0, hit_tags: int = 0) -> void:
	if shot == null or not shot.is_active() or not is_instance_valid(target) or target.is_death or target.is_queued_for_deletion() or target.is_hypno:
		return
	for key: String in rules: # 逐条兑现过火时冻结的附魔。
		if not shot.is_active() or not is_instance_valid(target) or target.is_death or target.is_queued_for_deletion() or target.is_hypno:
			return
		var amount: float = float(rules[key].amount) # 当前附魔的时长或数值。
		match key:
			"torchwood_burn":
				if Negative.apply(target, KIND.BURN, shot.source_id, amount, 0.0, PERIODIC_SOURCE):
					var marks := target.get_node_or_null(^"AdventurePepperMarks") # 只通知已有标记，不给普通目标新挂辣椒状态。
					if marks != null:
						marks.on_scorch_hit(hit_tags)
			"torchwood_electric":
				_apply_shock(target)
			"torchwood_detonation":
				if charge_weight <= 0.0:
					continue
				if _detonation_context.is_empty():
					_detonation_context = {"on_detonate": RepeaterAreaEffects.detonate.bind(shot)}
				Negative.apply(target, KIND.DETONATION_CHARGE, shot.source_id, amount * charge_weight, 0.0, _detonation_context)
			"torchwood_poison":
				Negative.apply(target, KIND.POISON, shot.source_id, amount, 0.0, PERIODIC_SOURCE)
			"torchwood_knockback":
				if target is Zombie000Base:
					target.apply_projectile_knockback(amount)
			"torchwood_degradation":
				Negative.apply(target, KIND.DEGRADATION, shot.source_id, amount)

## 与仙人掌/地刺共用真实感电节点，不另造同名 Buff。
func _apply_shock(target: Character000Base) -> void:
	if not target is Zombie000Base:
		return
	var runtime: Node = shot.game.bullets.get_node_or_null(^"CactusBattleEffects")
	if runtime == null:
		var script: Script = load("res://scripts/adventure/research/cactus_battle_effects.gd")
		runtime = script.new(shot.game)
		shot.game.bullets.add_child(runtime)
	Negative.apply(target, KIND.CACTUS_SHOCK, shot.source_id, 1.0, 0.0,
		{"cactus_runtime": runtime, "shot": shot, "torchwood_shock": true})
