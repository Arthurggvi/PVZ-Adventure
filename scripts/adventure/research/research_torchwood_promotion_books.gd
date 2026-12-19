## 火炬四阶转职。每枚弹体只接受首株有转职的火炬一次。
extends RefCounted

## 基础过火为独立加算增伤；冰豆首次解冻仍不消费此收益。
const BASE_DAMAGE_BONUS: float = 0.40
## 火炬授予的感电使用弱化档，仙人掌等原生感电保留自己的数值。
const SHOCK_COOLDOWN: float = 0.6
## 感电从起点向其他目标跳跃的最大次数。
const SHOCK_HOPS: int = 3
## 火炬感电每跳固定基础伤害。
const SHOCK_DAMAGE: int = 10
## 灼火与淬毒复用原生节拍，只弱化火炬来源的基础跳伤。
const PERIODIC_DAMAGE_MULTIPLIER: float = 0.5
## 火炬生成火豆的单目标与整次溅射预算分母。
const FIRE_SPLASH_TARGET_DIVISOR: int = 6
## 所有有效溅射目标合计至多消耗主伤的三分之一。
const FIRE_SPLASH_TOTAL_DIVISOR: int = 3

## 转职技能、伤害加成和状态参数的唯一目录。
const BOOKS: Dictionary = {
	"promotion_torchwood_scorch": {
		"title":"灼火","summary":"过火弹药伤害+3%，造成伤害后施加2秒半伤灼烧。命中可立即触发已有的爆燃和鬼烧，同次火焰溅射不重复触发。","plant_type":23,"tier":1,
		"effects":[{"kind":"torchwood_burn","bonus":0.03,"amount":2}]},
	"promotion_torchwood_electrocute": {
		"title":"感电","summary":"经过自身的合格弹药命中后施加感电：同一目标每0.6秒至多触发一次，向其他敌人跳跃3次，每跳10点基础伤害。伤害+3%。","plant_type":23,"tier":1,
		"effects":[{"kind":"torchwood_electric","bonus":0.03,"amount":1}]},
	"promotion_torchwood_detonate": {
		"title":"引爆","summary":"子弹直击施加0.5点引爆值，溅射0.125点；反弹弹减半，同弹同目标取最高值。伤害+3%。","plant_type":23,"tier":2,
		"effects":[{"kind":"torchwood_detonation","bonus":0.03,"amount":0.5}]},
	"promotion_torchwood_venom": {
		"title":"淬毒","summary":"经过自身的合格弹药命中后施加3秒半伤中毒（原生跳伤的50%），伤害+3%。","plant_type":23,"tier":2,
		"effects":[{"kind":"torchwood_poison","bonus":0.03,"amount":3}]},
	"promotion_torchwood_shock": {
		"title":"震撼","summary":"经过自身的合格弹药命中后轻微击退（受目标位移韧性影响），伤害+3%。","plant_type":23,"tier":3,
		"effects":[{"kind":"torchwood_knockback","bonus":0.03,"amount":12}]},
	"promotion_torchwood_devour": {
		"title":"吞没","summary":"经过自身的合格弹药命中后施加10%劣化，伤害+3%。","plant_type":23,"tier":3,
		"effects":[{"kind":"torchwood_degradation","bonus":0.03,"amount":0.1}]},
	"promotion_torchwood_loki": {
		"title":"洛基","summary":"经过自身的合格弹药随机转化为一种真实弹药，伤害+10%。","plant_type":23,"tier":4,
		"effects":[{"kind":"torchwood_loki","bonus":0.1,"amount":0}]},
	"promotion_torchwood_world_end": {
		"title":"灭世","summary":"经过自身的合格弹药伤害+30%。","plant_type":23,"tier":4,
		"effects":[{"kind":"torchwood_world_end","bonus":0.3,"amount":0}]},
}
