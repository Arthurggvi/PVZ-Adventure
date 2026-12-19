## 路灯花四阶转职书；光照和防护由战局共享运行时结算。
extends RefCounted

## 固定书目 ID，供库存、图书馆、研究所和出战快照共用。
const BOOKS: Dictionary = {
	"promotion_plantern_blessing": {
		"title": "庇佑", "summary": "每秒为光照范围内除路灯花外的植物恢复1%最大生命。", "plant_type": 26, "tier": 1,
		"effects": [{"kind": "plantern_blessing", "fraction": 0.01}]},
	"promotion_plantern_contemplation": {
		"title": "沉思", "summary": "光照范围内的僵尸受到30%劣化，离开光照后解除。", "plant_type": 26, "tier": 1,
		"effects": [{"kind": "plantern_contemplation", "fraction": 0.3}]},
	"promotion_plantern_guard": {
		"title": "加护", "summary": "吸收周围3×3内的爆炸伤害，每次爆炸改为自身失去5%最大生命。", "plant_type": 26, "tier": 2,
		"effects": [{"kind": "plantern_guard", "fraction": 0.05}]},
	"promotion_plantern_dispel": {
		"title": "驱散", "summary": "每秒为光照范围内的僵尸施加1点冻结值。", "plant_type": 26, "tier": 2,
		"effects": [{"kind": "plantern_dispel", "points": 1.0}]},
	"promotion_plantern_purify": {
		"title": "净化", "summary": "光照范围内的植物负面状态仍可施加和保留，但实际效果失效。", "plant_type": 26, "tier": 3,
		"effects": [{"kind": "plantern_purify"}]},
	"promotion_plantern_exorcise": {
		"title": "镇邪", "summary": "每秒为光照范围内的僵尸施加灼烧、中毒及7%可叠加易伤。", "plant_type": 26, "tier": 3,
		"effects": [{"kind": "plantern_exorcise", "seconds": 1.0, "vulnerability": 0.07}]},
	"promotion_plantern_sacrifice": {
		"title": "献祭", "summary": "光照范围内其他植物受到致命伤害时免疫本击，生命恢复至10%，获得5秒无敌；自身代替其死亡。", "plant_type": 26, "tier": 4,
		"effects": [{"kind": "plantern_sacrifice", "fraction": 0.1, "seconds": 5.0}]},
	"promotion_plantern_true_form": {
		"title": "真形", "summary": "僵尸无视自身，战斗中生命不会降到10以下。", "plant_type": 26, "tier": 4,
		"effects": [{"kind": "plantern_true_form", "minimum": 10}]},
}
