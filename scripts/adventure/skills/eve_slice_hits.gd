## 星图绘制的每笔连续碰撞。沿真实划动扫描受击框，同一笔不会重复切到同一角色。
extends RefCounted

## 单笔最多接触的敌人数量，分段移动共享该上限。
const PER_CUT: int = 6
## 用原生承伤、代伤及被动魅惑流程结算。
const Hit = preload("res://scripts/adventure/skills/eve_skill_hit.gd")
## 与旧斩击相同的窄扫掠探针。
var _query := ElectricPeaFlightQuery.new(0.18)
## 本技能自身的概率流。
var _random := RandomNumberGenerator.new()
## 本笔已经接触的实体，即使对方被保护也不会反复占用名额。
var _touched: Dictionary[int, bool] = {}
## 全笔共享承伤去重，避免多个代伤目标在同一笔中重复扣到同一护卫。
var _scope := CombatHitScope.new()

func _init() -> void:
	_random.randomize()

## 每次物理按下开始新的一笔，继承整个技能窗口的名额由宿主保管。
func begin_swipe() -> void:
	_touched.clear()
	_scope.reset_claims()

## [param from] 到 [param to] 是实际划过的世界线段，[param budget] 是窗口的剩余总命中数。
## 返回有效接触次数和实际扣血的实体 ID，空挥不消耗任何预算。
func cut(context: CharacterSkillContext, from: Vector2, to: Vector2, damage: int, budget: int) -> Dictionary:
	var affected := PackedInt64Array() # 盾卫代挡时记录原生回执里的承伤者。
	var result: Dictionary = {"used": 0, "targets": affected} # 空挥也返回相同结构。
	var capacity: int = mini(PER_CUT - _touched.size(), budget) # 多段共享每笔上限。
	if capacity <= 0 or not context.is_active():
		return result
	var contacts: Array[Dictionary] = [] # 只收录实际形状与这条线段相交的敌人。
	for target: Character000Base in context.hostile_targets(true, true, true): # 真实敌对名册包含僵王和敌对设施。
		var id: int = target.get_instance_id() # 不延长目标寿命。
		if _touched.has(id) or not ElectricPeaFlightQuery.can_hit(target):
			continue
		var fraction: float = _query.contact_fraction(target.hurt_box_component.hurt_box_real, from, to) # 快速划动也不会穿过薄受击框。
		if is_finite(fraction):
			contacts.append({"target": target, "fraction": fraction, "id": id})
	contacts.sort_custom(_comes_first)
	var receipt: Dictionary = {} # 同步回执在真实命中间复用。
	var used: int = 0 # 本段消耗的次数，与是否实际掉血独立。
	for item: Dictionary in contacts: # 优先按玩家划过的顺序结算。
		if used >= capacity or not context.is_active():
			break
		var target: Character000Base = item.target # 上一个命中可能已经引发死亡、换场或魅惑。
		if not CharacterSkillTargetQuery.is_valid_hostile(context, target):
			continue
		_touched[item.id] = true
		used += 1
		if Hit.apply(context, target, damage, _scope, 0.0, 0.0, 0.0, _random, receipt):
			var recipient: Character000Base = receipt.get("recipient") as Character000Base # 只在真正失血处播亮闪。
			if is_instance_valid(recipient):
				affected.append(recipient.get_instance_id())
	result.used = used
	result.targets = affected
	return result

## 对同一线段上的 [param a]、[param b] 排序；同时抵达时按实体顺序稳定处理。
static func _comes_first(a: Dictionary, b: Dictionary) -> bool:
	return a.id < b.id if a.fraction == b.fraction else a.fraction < b.fraction
