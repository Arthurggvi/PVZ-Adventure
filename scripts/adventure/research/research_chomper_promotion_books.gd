## 大嘴花四阶转职书；每阶二选一，费用与冷却走公共出战属性。
extends RefCounted

## 稳定书目ID供研究、库存、出战快照及历史存档共用。
const BOOKS: Dictionary = {
	"promotion_chomper_rapid_chew": {
		"title": "极速咀嚼", "summary": "咀嚼时间减半。", "plant_type": 7, "tier": 1,
		"effects": [{"kind": "chomper_rapid_chew", "multiplier": 0.5}]},
	"promotion_chomper_cheap_crop": {
		"title": "廉价作物", "summary": "阳光消耗降低50，卡片冷却减半。", "plant_type": 7, "tier": 1,
		"effects": [{"kind": "stat", "stat": "sun_cost", "flat": -50}, {"kind": "stat", "stat": "cooldown", "final_multiplier": 0.5}]},
	"promotion_chomper_giant_mouth": {
		"title": "巨口", "summary": "攻击改为尝试吞噬目标格周围一格内的全部僵尸。", "plant_type": 7, "tier": 2,
		"effects": [{"kind": "chomper_giant_mouth", "radius": 1}]},
	"promotion_chomper_steel_teeth": {
		"title": "钢牙", "summary": "对无法吞噬的僵尸撕咬造成1800点穿透伤害，随后进入咀嚼。", "plant_type": 7, "tier": 2,
		"effects": [{"kind": "chomper_steel_teeth", "damage": 1800}]},
	"promotion_chomper_impulse": {
		"title": "冲动", "summary": "每次撕咬后将面前三列、上下各一行的僵尸抛飞2格，落地造成900点伤害。", "plant_type": 7, "tier": 3,
		"effects": [{"kind": "chomper_impulse", "distance": 2.0, "damage": 900}]},
	"promotion_chomper_abundance": {
		"title": "富饶", "summary": "咀嚼吞咽结束后，为面前一格的植物恢复3000点生命。", "plant_type": 7, "tier": 3,
		"effects": [{"kind": "chomper_abundance", "heal": 3000}]},
	"promotion_chomper_remnant": {
		"title": "余孽", "summary": "每击杀一个单位，咀嚼冷却减少1秒，现在可以吞噬巨人。", "plant_type": 7, "tier": 4,
		"effects": [{"kind": "chomper_remnant", "seconds": 1.0}]},
	"promotion_chomper_ksksk": {
		"title": "克赛克修克鲁斯", "summary": "咀嚼时间减半；每次攻击在上下邻行各召唤一个继承自身词条的残影同步攻击，攻击后消失。", "plant_type": 7, "tier": 4,
		"effects": [{"kind": "chomper_ksksk", "multiplier": 0.5}]},
}
