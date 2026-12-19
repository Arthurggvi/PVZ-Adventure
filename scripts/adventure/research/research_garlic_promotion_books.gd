## 大蒜四阶转职书：静态属性和真实损血事件由公共出生配方冻结。
extends RefCounted

## 每阶两种稳定书目 ID，供研究所、图书馆及出战快照共用。
const BOOKS: Dictionary = {
	"promotion_garlic_cheap_crop": {
		"title":"廉价作物","summary":"种植冷却减半，阳光消耗减少25。","plant_type":37,"tier":1,
		"effects":[{"kind":"stat","stat":"cooldown","final_multiplier":0.5},{"kind":"stat","stat":"sun_cost","flat":-25.0}]},
	"promotion_garlic_endurance": {
		"title":"耐性","summary":"最大生命值变为2倍。","plant_type":37,"tier":1,
		"effects":[{"kind":"stat","stat":"max_health","final_multiplier":2.0}]},
	"promotion_garlic_healthy": {
		"title":"有益健康","summary":"每3秒对周围3×3格内僵尸施加1层蒜毒，每层每秒流失2%最大生命。","plant_type":37,"tier":2,
		"effects":[{"kind":"garlic_healthy","interval":3.0,"stacks":1}]},
	"promotion_garlic_tough_skin": {
		"title":"皮糙肉厚","summary":"每次普通承伤不超过最大生命的2%，碾压、巨人砸击及秒杀除外。","plant_type":37,"tier":2,
		"effects":[{"kind":"garlic_tough_skin","fraction":0.02}]},
	"promotion_garlic_solar": {
		"title":"阳光大蒜","summary":"每累计损失10%最大生命，掉落25阳光。","plant_type":37,"tier":3,
		"effects":[{"kind":"garlic_solar","fraction":0.10,"sun":25}]},
	"promotion_garlic_gloom": {
		"title":"郁闷大蒜","summary":"对啃食自己的僵尸施加50层脆弱。","plant_type":37,"tier":3,
		"effects":[{"kind":"garlic_gloom","stacks":50}]},
	"promotion_garlic_golden_leaf": {
		"title":"黄金叶","summary":"每累计承受5%最大生命值的实际伤害，掉落一枚金币。","plant_type":37,"tier":4,
		"effects":[{"kind":"garlic_golden_leaf","fraction":0.05}]},
	"promotion_garlic_reaper": {
		"title":"死神","summary":"战斗死亡时对周围3×3格内僵尸施加20层蒜毒。","plant_type":37,"tier":4,
		"effects":[{"kind":"garlic_reaper","stacks":20}]},
}
