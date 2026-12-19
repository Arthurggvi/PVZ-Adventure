## 逆时草四次转职各选一项。每本书同时向统一卡牌结算提供一份固定费用与基础冷却增量。
extends RefCounted

## 每阶消耗增加 50 阳光。
const COST := {"kind": "stat", "stat": "sun_cost", "flat": 50}
## 每阶冷却增加基础值的 10%，由转职目录加算。
const COOLDOWN := {"kind": "stat", "stat": "cooldown", "percent": 0.1}
## 选书与卡牌详情均显示每次转职的额外代价。
const PRICE := " 本转消耗增加50阳光，冷却增加基础值的10%。"
## 固定书号供仓库、转职链校验和出战快照共同使用。
const BOOKS := {
	"promotion_thymewarp_tmc": {
		"title": "TMC科技", "plant_type": 65, "tier": 1,
		"summary": "传送回场的僵尸行动速率降至1/12，在8秒内逐渐恢复。" + PRICE,
		"effects": [COST, COOLDOWN, {"kind": "thymewarp_tmc", "seconds": 8.0, "rate": 1.0 / 12.0}]},
	"promotion_thymewarp_turbulence": {
		"title": "乱流", "plant_type": 65, "tier": 1,
		"summary": "传出时随机秒杀本批僵尸的三分之一。余数按比例抽取。" + PRICE,
		"effects": [COST, COOLDOWN, {"kind": "thymewarp_turbulence", "divisor": 3}]},
	"promotion_thymewarp_rewind": {
		"title": "逆转时间", "plant_type": 65, "tier": 2,
		"summary": "全场植物回到5秒前的生命和状态，复生旧株，移除新株。不足5秒时回到开局。" + PRICE,
		"effects": [COST, COOLDOWN, {"kind": "thymewarp_rewind"}]},
	"promotion_thymewarp_gears": {
		"title": "疯狂齿轮", "plant_type": 65, "tier": 2,
		"summary": "携带此卡出战时，每死一只僵尸，此卡剩余冷却减少0.5秒。" + PRICE,
		"effects": [COST, COOLDOWN, {"kind": "thymewarp_gears", "seconds": 0.5}]},
	"promotion_thymewarp_destiny": {
		"title": "命运重溯", "plant_type": 65, "tier": 3,
		"summary": "施法时清空除逆时草外所有出战卡和全部角色主动技能的剩余冷却。" + PRICE,
		"effects": [COST, COOLDOWN, {"kind": "thymewarp_destiny"}]},
	"promotion_thymewarp_haste": {
		"title": "加速！", "plant_type": 65, "tier": 3,
		"summary": "全场植物获得3秒无敌，行动速率提高至5倍，在10秒内逐渐恢复。" + PRICE,
		"effects": [COST, COOLDOWN, {"kind": "thymewarp_haste", "seconds": 10.0, "rate": 5.0, "immunity": 3.0}]},
	"promotion_thymewarp_imp": {
		"title": "EMC²？", "plant_type": 65, "tier": 4,
		"summary": "所有传送回场的僵尸都变成小鬼僵尸。变形不计为击杀。" + PRICE,
		"effects": [COST, COOLDOWN, {"kind": "thymewarp_imp"}]},
	"promotion_thymewarp_stars": {
		"title": "错乱人生", "plant_type": 65, "tier": 4,
		"summary": "每次施法使本局卡槽内所有植物卡升1星，最高10星。保留原转职，已种下的植物星级不变。" + PRICE,
		"effects": [COST, COOLDOWN, {"kind": "thymewarp_stars", "stars": 1}]},
}
