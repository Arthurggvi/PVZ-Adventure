## 大喷菇四阶转职书；书内以短句说明玩法，数值由冻结事件提供。
extends RefCounted

## 物种11沿用原生大喷菇，每阶两条路线互斥。
const BOOKS: Dictionary = {
	"promotion_fume_day_patience": {
		"title": "白昼耐性", "summary": "白天保持清醒，照常喷射。本卡冷却缩短40%。", "plant_type": 11, "tier": 1,
		"effects": [{"kind": "fume_day_awake"}, {"kind": "stat", "stat": "cooldown", "percent": -0.4}]},
	"promotion_fume_decay_energy": {
		"title": "腐能利用", "summary": "攻击速度提高30%。", "plant_type": 11, "tier": 1,
		"effects": [{"kind": "fume_attack_rate", "bonus": 0.3}]},
	"promotion_fume_surge": {
		"title": "涌潮", "summary": "伤害提高20%。喷雾攻击同排前方所有敌人。每次攻击叠加10%攻速，最多70%，失去目标时重置。阳光消耗+25。", "plant_type": 11, "tier": 2,
		"effects": [{"kind": "fume_full_row", "attack_rate_per_stack": 0.1, "max_stacks": 7}, {"kind": "stat", "stat": "damage", "percent": 0.2}, {"kind": "stat", "stat": "sun_cost", "flat": 25}]},
	"promotion_fume_interception": {
		"title": "阻击", "summary": "伤害提高20%，对带有防具的僵尸额外增伤80%。每次命中轻微击退僵尸，载具免疫击退。阳光消耗+25。", "plant_type": 11, "tier": 2,
		"effects": [{"kind": "fume_knockback", "distance": 8.0}, {"kind": "stat", "stat": "damage", "percent": 0.2}, {"kind": "stat", "stat": "armored_target_damage", "percent": 0.8}, {"kind": "stat", "stat": "sun_cost", "flat": 25}]},
	"promotion_fume_hell_touch": {
		"title": "地狱之触", "summary": "命中使敌人劣化30%，并施加2秒灼烧，灼烧伤害为常规的45%（每半秒最多18点基础伤害）。阳光消耗+25。", "plant_type": 11, "tier": 3,
		"effects": [{"kind": "fume_hell_touch", "degradation": 0.3, "burn_seconds": 2.0, "burn_multiplier": 0.45}, {"kind": "stat", "stat": "sun_cost", "flat": 25}]},
	"promotion_fume_ice_touch": {
		"title": "冰封之触", "summary": "伤害额外提高35%。命中使敌人减速并积累2点冻结值，每点额外减速10%。满10点尝试冻结，解冻后可重新积累。阳光消耗+25。", "plant_type": 11, "tier": 3,
		"effects": [{"kind": "fume_ice_touch", "slow_seconds": 5.0, "freeze_points": 2.0}, {"kind": "stat", "stat": "damage", "percent": 0.35}, {"kind": "stat", "stat": "sun_cost", "flat": 25}]},
	"promotion_fume_yog_sothoth": {
		"title": "犹格索托斯", "summary": "伤害额外提高20%。每次喷射随机附带一种异变。魅惑概率1.5%，爆炸概率6%（360点基础伤害），每次至多触发一个魅惑或爆炸目标；巨人须低于20%本体生命才可魅惑。阳光消耗+25。", "plant_type": 11, "tier": 4,
		"effects": [{"kind": "fume_yog"}, {"kind": "stat", "stat": "damage", "percent": 0.2}, {"kind": "stat", "stat": "sun_cost", "flat": 25}]},
	"promotion_fume_poseidon": {
		"title": "海神", "summary": "范围内有敌人时持续喷涌，基础伤害间隔为0.85秒，受攻速影响，每次伤害照常触发命中效果。无目标时停喷。阳光消耗+25。", "plant_type": 11, "tier": 4,
		"effects": [{"kind": "fume_poseidon", "pulse_seconds": 0.85}, {"kind": "stat", "stat": "sun_cost", "flat": 25}]},
}
