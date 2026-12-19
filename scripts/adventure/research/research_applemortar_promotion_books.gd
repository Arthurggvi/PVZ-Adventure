## 苹果迫击炮每阶占四分之一弹药池，命中与溅射由同一份离手配方结算。
extends RefCounted

## 书号、卡牌详情和弹药数值共用目录。溅射只传播状态，不重复结算直击倍率。
const BOOKS := {
	"promotion_applemortar_gold": {
		"title": "黄金", "plant_type": 63, "tier": 1,
		"summary": "25% 的炮弹变为黄金苹果，直击伤害提高 50%，命中和溅射造成 0.75 秒眩晕，受目标韧性影响。",
		"effects": [{"kind": "applemortar_gem", "gem": &"gold", "damage": 1.5, "stun": 0.75}]},
	"promotion_applemortar_jade": {
		"title": "翡翠", "plant_type": 63, "tier": 1,
		"summary": "25% 的炮弹变为翡翠苹果，直击伤害提高 50%，命中和溅射施加 5 秒中毒。",
		"effects": [{"kind": "applemortar_gem", "gem": &"jade", "damage": 1.5, "poison": 5.0}]},
	"promotion_applemortar_agate": {
		"title": "赤红", "plant_type": 63, "tier": 2,
		"summary": "25% 的炮弹变为红玛瑙苹果，直击伤害提高 50%，命中和溅射施加 5 秒灼烧和 2 点引爆值。",
		"effects": [{"kind": "applemortar_gem", "gem": &"agate", "damage": 1.5, "burn": 5.0, "charge": 2.0}]},
	"promotion_applemortar_obsidian": {
		"title": "黑曜", "plant_type": 63, "tier": 2,
		"summary": "25% 的炮弹变为黑曜石苹果，直击伤害提高 50%，命中和溅射施加 30% 劣化。",
		"effects": [{"kind": "applemortar_gem", "gem": &"obsidian", "damage": 1.5, "degradation": 0.3}]},
	"promotion_applemortar_aquamarine": {
		"title": "海蓝", "plant_type": 63, "tier": 3,
		"summary": "25% 的炮弹变为海蓝宝石苹果，直击伤害提高 50%，命中和溅射施加 7 秒减速和 2 点冻结值。",
		"effects": [{"kind": "applemortar_gem", "gem": &"aquamarine", "damage": 1.5, "slow": 7.0, "freeze": 2.0}]},
	"promotion_applemortar_violet": {
		"title": "绛紫", "plant_type": 63, "tier": 3,
		"summary": "25% 的炮弹变为紫罗兰苹果，命中和溅射施加感电和 3 秒沉默。",
		"effects": [{"kind": "applemortar_gem", "gem": &"violet", "damage": 1.0, "silence": 3.0}]},
	"promotion_applemortar_diamond": {
		"title": "璀璨", "plant_type": 63, "tier": 4,
		"summary": "25% 的炮弹变为钻石苹果，直击造成 500% 伤害。",
		"effects": [{"kind": "applemortar_gem", "gem": &"diamond", "damage": 5.0}]},
	"promotion_applemortar_opal": {
		"title": "流彩", "plant_type": 63, "tier": 4,
		"summary": "25% 的炮弹变为欧泊苹果，直击伤害提高 50%。命中和溅射时，对生命不超过 40% 的僵尸各有 5% 概率魅惑。",
		"effects": [{"kind": "applemortar_gem", "gem": &"opal", "damage": 1.5, "hp_limit": 0.4, "charm": 0.05}]},
}
