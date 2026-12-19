## 辣椒投手四阶技能书。存档保存书目编号，战场只传递本株已选词条的位集。
extends RefCounted

## 同阶二选一由研究目录校验，位集只用于无副作用的离手快照。
enum Trait {
	PASSION = 1, ## 热情，直击和溅射均附带灼烧。
	HEAT_WAVE = 2, ## 热浪，扩大落点格范围。
	FLASHOVER = 4, ## 爆燃，灼烧、火焰溅射和灼火命中累积引爆值。
	PHOSPHORUS = 8, ## 白磷，直击留下地火。
	GHOST_FIRE = 16, ## 鬼烧，延长灼烧并在死亡时传导。
	METEOR_SHOWER = 32, ## 流星，三行齐射和连发。
	WILDFIRE = 64, ## 燎原，施加火种。
	METEORITE = 128, ## 陨石，落地爆炸和抛飞。
}

## 鬼烧和火种在同一目标上共用传播次数。
const SPREAD_LIMIT: String = "鬼烧和火种共用0.2秒传播冷却，同一单位在同一伤害事务内最多传播一次。"
## 攻速交给通用出生修饰器，其他词条在真实投手上安装。
const BOOKS: Dictionary = {
	"promotion_pepperpult_passion": {
		"title": "热情", "plant_type": 59, "tier": 1,
		"summary": "直击和溅射命中时附加2秒灼烧。",
		"effects": [{"kind": "pepperpult_trait", "trait": Trait.PASSION}]},
	"promotion_pepperpult_heat_wave": {
		"title": "热浪", "plant_type": 59, "tier": 1,
		"summary": "落点溅射范围从3×3扩大到5×5。",
		"effects": [{"kind": "pepperpult_trait", "trait": Trait.HEAT_WAVE}]},
	"promotion_pepperpult_flashover": {
		"title": "爆燃", "plant_type": 59, "tier": 2,
		"summary": "直击和溅射施加爆燃。灼烧跳伤、火焰溅射或火炬「灼火」命中使目标获得1点引爆值，同次命中只算一次。",
		"effects": [{"kind": "pepperpult_trait", "trait": Trait.FLASHOVER}]},
	"promotion_pepperpult_phosphorus": {
		"title": "白磷", "plant_type": 59, "tier": 2,
		"summary": "攻速提高20%。仅直击在落点留下2秒地火，每0.5秒造成50点灼烧伤害。",
		"effects": [{"kind": "stat", "stat": "attack_rate", "percent": 0.2},
			{"kind": "pepperpult_trait", "trait": Trait.PHOSPHORUS}]},
	"promotion_pepperpult_ghost_fire": {
		"title": "鬼烧", "plant_type": 59, "tier": 3,
		"summary": "直击和溅射施加鬼烧。灼烧跳伤、火焰溅射或火炬「灼火」命中使目标叠加1秒灼烧。死亡时将鬼烧传给周围3×3内的敌人。" + SPREAD_LIMIT,
		"effects": [{"kind": "pepperpult_trait", "trait": Trait.GHOST_FIRE}]},
	"promotion_pepperpult_meteor_shower": {
		"title": "流星", "plant_type": 59, "tier": 3,
		"summary": "每轮向上下邻行各加投一次。每轮有30%概率再次齐射，连发也能触发连发。",
		"effects": [{"kind": "pepperpult_trait", "trait": Trait.METEOR_SHOWER}]},
	"promotion_pepperpult_wildfire": {
		"title": "燎原", "plant_type": 59, "tier": 4,
		"summary": "直击和溅射施加火种。目标受伤时向火豆溅射范围内的敌人传递剩余灼烧时间和引爆值的25%。死亡时在3×3内造成180点爆炸伤害，改为全量传递。" + SPREAD_LIMIT,
		"effects": [{"kind": "pepperpult_trait", "trait": Trait.WILDFIRE}]},
	"promotion_pepperpult_meteorite": {
		"title": "陨石", "plant_type": 59, "tier": 4,
		"summary": "每枚辣椒落地时额外引发半径1.3格的爆炸，造成300点伤害并将僵尸抛飞0.5格。",
		"effects": [{"kind": "pepperpult_trait", "trait": Trait.METEORITE}]},
}
