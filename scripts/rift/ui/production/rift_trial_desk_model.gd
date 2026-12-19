## 只读契约页的短句和数值；从真实试炼及事件账本按取得时的分档读取。
extends RefCounted

## 只读契约的稳定展示状态，与语言及战斗结算独立。
const STATUS_SEALED := "sealed"
const STATUS_ACTIVE := "active"
const STATUS_PER_VICTORY := "per_victory"

## [param status] 为投影的状态 ID；中文始终沿用原册印文。
static func status_caption(status: String) -> String:
	match status:
		STATUS_SEALED: return Global.localization.text("rift.trial.status.sealed", "封存")
		STATUS_ACTIVE: return Global.localization.text("rift.trial.status.active", "生效")
		STATUS_PER_VICTORY: return Global.localization.text("rift.trial.status.per_victory", "每次胜利")
		_: return ""

## 有倍率的试炼直接展示可比的数值，每条用游戏内同类图标。
const EFFECTS := {
	"body_factor": ["heal", "敌军生命"], "armor_factor": ["defense", "防具生命"],
	"boss_factor": ["damage", "首领生命"], "move_factor": ["speed", "敌军移速"],
	"bite_factor": ["damage", "啃咬伤害"], "bullet_factor": ["speed", "直射弹速"],
	"cold_factor": ["ice", "寒冷时长"], "heal_factor": ["heal", "植物治疗"],
	"arrival_factor": ["speed", "敌军出场间隔"], "area_factor": ["damage", "植物范围承伤"],
}
## 概率机制沿用背包的图标语义，细节取已配置的描述。
const CHANCE_GLYPHS := {
	"command_rate": "link", "entry_immunity": "defense", "death_spawn": "death", "regen_fraction": "heal",
	"death_heal": "heal", "death_bite": "damage", "entry_shift": "speed", "entry_freeze": "ice",
	"area_reduction": "defense", "hit_barrier": "defense", "suppress_rate": "control",
	"legion_reduction": "defense", "death_blast": "fire",
}

## [param state] 冻结的旅程快照。先试炼后合同，同一暂停期限不参与下一仗的有效标记。
static func sections(state: RiftRunState) -> Array[Array]:
	var history: Array = state.data.get("trials", []) # 已签署来源，保留其稳定索引。
	var ledger: Dictionary = state.data.get("event_contracts", {}) # 旧旅程允许没有合同字段。
	var suspension: Dictionary = {} # 试炼索引到剩余常规战数。
	var trials: Array[Dictionary] = [] # 左册的试炼记录。
	var contracts: Array[Dictionary] = [] # 右册的待兑现合同。
	for item: Dictionary in ledger.get("suspended", []): # 按现存期限展示。
		suspension[int(item.index)] = int(item.left)
	for index: int in history.size(): # 层号冻结当时的爆破伤害，不随当前楼层重算。
		var pick: Dictionary = history[index] # 已签署的原记录。
		var definition: Dictionary = state.rules.cycle.trial_definition(str(pick.id), int(pick.floor)) # 取得时的真实定义。
		trials.append(_trial(pick, definition, int(suspension.get(index, 0))))
	for item: Dictionary in ledger.get("income", []): # 多份待收成分别保留金额和次数。
		contracts.append(_payment(Global.localization.text("rift.trial.payment.income", "待收成"), item, 1))
	var loan: Dictionary = ledger.get("loan", {}) # 当前唯一仍有余期的借款。
	if not loan.is_empty():
		contracts.append(_payment(Global.localization.text("rift.trial.payment.loan", "还款"), loan, -1))
	for index: int in suspension: # 同一事件也在合同页标明期限。
		contracts.append({"name": trials[index].name, "status": STATUS_SEALED, "ink": "speed", "related": false,
			"metrics": [_metric("speed", Global.localization.text("rift.trial.metric.remaining_battles", "剩余常规战"), str(suspension[index]))], "note": Global.localization.text("rift.trial.note.boss_active", "Boss 战仍生效"), "floor": 0})
	return [trials, contracts]

## [param state] 当前待签批次，[param id] 已冻结的候选。选择页与只读册以同一份规则解释风险。
static func offered(state: RiftRunState,id: String) -> Dictionary:
	var floor_index: int = int(state.data.floor) # 数值按签署这一层定档。
	var definition: Dictionary = state.rules.cycle.trial_definition(id,floor_index) # 一次读出倍率、亡语和适用人群。
	var result: Dictionary = _trial({"id":id,"floor":floor_index},definition,0) # 与签署后的记录使用同样的术语。
	var warning_glyphs := {"body_factor":"enemy","boss_factor":"crown"} # 敌军标记和正面回复的心形可一眼区分。
	var primary: int = 0 # 组合倍率把变化最大的那个印在牌首，爆破始终优先。
	var largest: float = -1.0 # 零变动也仍然可以显示真实倍率。
	for index: int in result.metrics.size():
		var metric: Dictionary = result.metrics[index] # 读出模型提供的稳定效果类型。
		var key: String = str(metric.get("effect","")) # 排序直接用数值，避免从显示文案反推。
		if warning_glyphs.has(key): metric.glyph = warning_glyphs[key]
		if key=="death_damage":
			primary = index
			largest = INF
			continue
		var delta: float = absf(float(definition.get(key,1.0))-1.0) # 比较同一张牌的相对变化。
		if delta>largest:
			primary = index
			largest = delta
	if primary>0:
		result.metrics.push_front(result.metrics.pop_at(primary))
	if definition.has("grant") and not result.metrics.is_empty():
		result.metrics[0].label = Global.localization.text("rift.trial.metric.affected_enemies", "受影响敌军") # 概率指附带机制的敌军比例。
	return result

## [param pick] 签署层号，[param definition] 冻结数值，[param left] 封存余期；用词与游戏结算保持一致。
static func _trial(pick: Dictionary, definition: Dictionary, left: int) -> Dictionary:
	var title: String = str(definition.get("label", pick.id)) # 标签第一段是书页上的短名。
	var metrics: Array[Dictionary] = [] # 各项独立成行，便于扫读。
	var paragraphs := PackedStringArray() # 仅收录数值之外的必要条件。
	var affect_combat := false # Boss 专属效果不在普通、精英牌上做标记。
	for key: String in EFFECTS: # 合成试炼拆开展示三个不同目标。
		if not definition.has(key):
			continue
		var spec: Array = EFFECTS[key] # 图形语义与短标签。
		var metric: Dictionary = _metric(spec[0], Global.localization.text("rift.trial.metric.%s" % key, str(spec[1])), _delta(float(definition[key]))) # 层末候选可据此突出最强变化。
		metric.effect = key
		metrics.append(metric)
		affect_combat = affect_combat or key != "boss_factor"
	if definition.has("death_damage"):
		var blast: Dictionary = _metric("fire", Global.localization.text("rift.trial.metric.death_damage", "爆破伤害"), str(definition.death_damage)) # 爆破与生成亡者的骷髅印区分。
		blast.effect = "death_damage"
		metrics.append(blast)
		paragraphs.append(Global.localization.format_text("rift.trial.death_condition", "一阶威胁低于 {score} 的敌军死亡时触发", {"score": int(definition.score_below)}))
		affect_combat = true
	if definition.has("grant"):
		var grant: Dictionary = definition.grant # 概率来自冻结定义，兼容条件沿用目录文字。
		var chance: String = "%d%%" % int(grant.percent) # 与只在符合条件的敌军中抽取的概率相同。
		var body: String = title.substr(title.find(" · ") + 3) if title.contains(" · ") else ""
		metrics.append(_metric(str(CHANCE_GLYPHS.get(str(grant.effect), "defense")), Global.localization.text("rift.trial.metric.grant_chance", "触发概率"), chance))
		if not body.is_empty():
			paragraphs.append(Global.localization.revision_text("rift.trial.%s.condition" % str(pick.id), body.trim_prefix(chance).strip_edges()))
		affect_combat = true
	if left > 0:
		metrics.append(_metric("speed", Global.localization.text("rift.trial.metric.remaining_battles", "剩余常规战"), str(left)))
		paragraphs.append(Global.localization.text("rift.trial.note.boss_active", "Boss 战仍生效"))
	elif not affect_combat:
		paragraphs.append(Global.localization.text("rift.trial.note.boss_only", "仅影响 Boss 战"))
	return {"name": Global.localization.text("rift.trial.%s.name" % str(pick.id), title.get_slice(" · ", 0)), "status": STATUS_SEALED if left > 0 else STATUS_ACTIVE,
		"ink": str(metrics[0].glyph) if not metrics.is_empty() else "defense", "related": affect_combat and left == 0,
		"metrics": metrics, "note": "\n".join(paragraphs), "floor": int(pick.floor)}

## [param title] 收入或借款名称，[param item] 冻结单次金额和剩余胜利数，[param direction] 入账或扣除。
static func _payment(title: String, item: Dictionary, direction: int) -> Dictionary:
	var amount: String = ("+" if direction > 0 else "−") + str(int(item.amount)) # 阳光保持有符号，便于一眼看出方向。
	return {"name": title, "status": STATUS_PER_VICTORY, "ink": "economy", "related": true, "floor": 0,
		"metrics": [_metric("economy", Global.localization.text("rift.trial.metric.sun", "阳光"), amount), _metric("speed", Global.localization.text("rift.trial.metric.remaining_victories", "剩余胜利"), str(item.left))], "note": ""}

## [param factor] 规则实际倍率，显示相对基线变化，保留分数而不引入浮点尾巴。
static func _delta(factor: float) -> String:
	var points: float = snappedf((factor - 1.0) * 100.0, 0.1) # 既有倍率保留到百分之一档内的一位小数。
	return ("+" if points >= 0.0 else "−") + str(absf(points)).trim_suffix(".0") + "%"

## [param glyph] 已有语义图形，[param label] 数值含义，[param value] 同行的实际读数。
static func _metric(glyph: String, label: String, value: String) -> Dictionary:
	return {"glyph": glyph, "label": label, "value": value}
