## 杨桃的四阶技能，普通攻击才发出额外五向齐射和明星。
extends RefCounted

## 流光用同一个贯穿编号校验研究、旧存档和出战。
const PIERCE_ID: String = "promotion_starfruit_pierce"
## 瞄准路线星弹与巨星坠落的伤害保留比例；先合成星级成长，再统一结算此倍率。
const AIM_DAMAGE_MULTIPLIER: float = 0.56

## 权威物品和出战规则。
const BOOKS: Dictionary = {
	"promotion_starfruit_lurk": {
		"title": "蛰伏", "summary": "攻速提高10%。僵尸会无视杨桃，经过的载具仍能将其碾压。",
		"plant_type": 30, "tier": 1, "effects": [{"kind": "stat", "stat": "attack_rate", "percent": 0.1}, {"kind": "starfruit_lurk"}]},
	"promotion_starfruit_aim": {
		"title": "瞄准", "summary": "星弹与巨星坠落伤害降低44%。星弹离手0.9秒后，朝最近的有效地面敌人转向一次，此后直线飞行，不持续跟踪。",
		"plant_type": 30, "tier": 1, "effects": [{"kind": "starfruit_aim"}]},
	"promotion_starfruit_stellar": {
		"title": "恒星", "summary": "攻速提高10%。每轮普通攻击在五个方向的间隙发出30%伤害紫星，命中眩晕0.2秒。",
		"plant_type": 30, "tier": 2, "effects": [{"kind": "stat", "stat": "attack_rate", "percent": 0.1}, {"kind": "starfruit_stellar"}]},
	PIERCE_ID: {
		"title": "贯穿", "summary": "伤害提高15%。普通星弹穿过敌人，命中施加30%劣化。",
		"plant_type": 30, "tier": 2, "effects": [{"kind": "stat", "stat": "damage", "percent": 0.15}, {"kind": "starfruit_pierce"}]},
	"promotion_starfruit_comet": {
		"title": "彗星", "summary": "攻速提高10%。每轮普通攻击沿五个原方向发出30%伤害蓝星，命中累积2点冻结值。",
		"plant_type": 30, "tier": 3, "effects": [{"kind": "stat", "stat": "attack_rate", "percent": 0.1}, {"kind": "starfruit_comet"}]},
	"promotion_starfruit_refract": {
		"title": "折射", "summary": "伤害提高15%。被本株星弹命中的僵尸死亡时向四周溅出一圈30%伤害星弹。",
		"plant_type": 30, "tier": 3, "effects": [{"kind": "stat", "stat": "damage", "percent": 0.15}, {"kind": "starfruit_refract"}]},
	"promotion_starfruit_celebrity": {
		"title": "明星", "summary": "攻速提高10%。每三次普通攻击选中随机僵尸，召来巨星在落点格造成120固定伤害，并炸出两圈红星，命中累积1点引爆值。",
		"plant_type": 30, "tier": 4, "effects": [{"kind": "stat", "stat": "attack_rate", "percent": 0.1}, {"kind": "starfruit_celebrity"}]},
	"promotion_starfruit_stream": {
		"title": "流光", "summary": "贯穿的普通星弹与同一敌人重叠时最多结算110%原星弹伤害。需要二转贯穿。",
		"plant_type": 30, "tier": 4, "requires": PIERCE_ID,
		"effects": [{"kind": "starfruit_stream"}]},
}
