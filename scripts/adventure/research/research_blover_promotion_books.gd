## 三叶草八本转职书：数值走通用卡片解析，事件在原生吹风帧冻结结算。
extends RefCounted

const BOOKS: Dictionary = {
	"promotion_blover_breath": {
		"title": "息吹", "summary": "击退距离增加1格。", "plant_type": 28, "tier": 1,
		"effects": [{"kind": "blover_breath", "extra_cells": 1}]},
	"promotion_blover_cold_front": {
		"title": "寒潮", "summary": "吹风时同步施加5秒减速。", "plant_type": 28, "tier": 1,
		"effects": [{"kind": "blover_cold_front", "seconds": 5.0}]},
	"promotion_blover_solar": {
		"title": "光能转化", "summary": "冷却增加5秒。每吹出屏幕一个敌人，全场向日葵各掉落一个阳光。", "plant_type": 28, "tier": 2,
		"effects": [{"kind": "stat", "stat": "cooldown", "flat": 5.0},
			{"kind": "blover_solar", "sun_value": 25}]},
	"promotion_blover_space_glide": {
		"title": "滑行太空", "summary": "击退后维持3秒风场，以普僵基准移速向右推阻僵尸。", "plant_type": 28, "tier": 2,
		"effects": [{"kind": "blover_space_glide", "seconds": 3.0}]},
	"promotion_blover_spring": {
		"title": "唤春", "summary": "阳光耗费减少75，冷却减半；吹风时其他植物卡槽的剩余冷却减少5秒。", "plant_type": 28, "tier": 3,
		"effects": [{"kind": "stat", "stat": "sun_cost", "flat": -75},
			{"kind": "stat", "stat": "cooldown", "final_multiplier": 0.5},
			{"kind": "blover_spring", "seconds": 5.0}]},
	"promotion_blover_north_wind": {
		"title": "北风", "summary": "额外施加5点冻结值与20%劣化。", "plant_type": 28, "tier": 3,
		"effects": [{"kind": "blover_north_wind", "freeze_points": 5.0, "degradation": 0.2}]},
	"promotion_blover_gale": {
		"title": "狂风", "summary": "冷却增加4秒，击退距离增加3格。", "plant_type": 28, "tier": 4,
		"effects": [{"kind": "stat", "stat": "cooldown", "flat": 4.0},
			{"kind": "blover_gale", "extra_cells": 3}]},
	"promotion_blover_tailwind": {
		"title": "过境", "summary": "全场当前植物获得5秒5倍攻速。", "plant_type": 28, "tier": 4,
		"effects": [{"kind": "blover_tailwind", "seconds": 5.0, "rate": 5.0}]},
}
