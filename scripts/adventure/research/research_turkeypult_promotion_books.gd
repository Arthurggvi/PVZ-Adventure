## 火鸡投手的四阶转职。投掷伤害、火鸡啄食和死亡效果分别结算。
extends RefCounted

## 卡面和离手配方共用数值，装备只在每只火鸡真正出生时抽取。
const BOOKS := {
	"promotion_turkeypult_hell": {
		"title": "地狱鸡", "plant_type": 61, "tier": 1,
		"summary": "每只火鸡独立抽取路障、铁桶或无防具，三种结果等概率。路障有 370 点耐久，铁桶有 1100 点耐久。",
		"effects": [{"kind": "turkeypult_hell", "cone": 370, "bucket": 1100}]},
	"promotion_turkeypult_army": {
		"title": "鸡大军", "plant_type": 61, "tier": 1,
		"summary": "攻击时向上下邻行各加投一只火鸡。仅一条邻行可用时，两只都投向该行。",
		"effects": [{"kind": "turkeypult_army"}]},
	"promotion_turkeypult_warrior": {
		"title": "战神鸡", "plant_type": 61, "tier": 2,
		"summary": "火鸡的啄食伤害翻倍，可与古巨鸡叠加。",
		"effects": [{"kind": "turkeypult_warrior", "damage": 2.0}]},
	"promotion_turkeypult_bomber": {
		"title": "轰炸鸡", "plant_type": 61, "tier": 2,
		"summary": "火鸡阵亡时爆炸，对周围 3×3 的敌人造成 180 点爆炸伤害。",
		"effects": [{"kind": "turkeypult_bomber", "damage": 180}]},
	"promotion_turkeypult_star": {
		"title": "厉不厉害你鸡哥", "plant_type": 61, "tier": 3,
		"summary": "火鸡梳中分、穿背带裤。出生时获得 99% 减伤，5 秒内线性衰减至零。每次啄食施加 2 秒灼烧。",
		"effects": [{"kind": "turkeypult_star", "reduction": 0.99, "seconds": 5.0, "burn": 2.0}]},
	"promotion_turkeypult_frost": {
		"title": "冷冻鸡", "plant_type": 61, "tier": 3,
		"summary": "火鸡阵亡时给周围 3×3 的僵尸施加 2 点冻结值。",
		"effects": [{"kind": "turkeypult_frost", "points": 2.0}]},
	"promotion_turkeypult_giant": {
		"title": "古巨鸡", "plant_type": 61, "tier": 4,
		"summary": "火鸡体型、本体生命与啄食伤害全部翻倍。与战神鸡叠加时啄食伤害为 4 倍。",
		"effects": [{"kind": "turkeypult_giant", "scale": 2.0, "health": 2.0, "damage": 2.0}]},
	"promotion_turkeypult_kentucky": {
		"title": "肯的鸡", "plant_type": 61, "tier": 4,
		"summary": "火鸡阵亡时使击杀者眩晕 2 秒，并施加永久缠怨。",
		"effects": [{"kind": "turkeypult_kentucky", "stun": 2.0}]},
}
