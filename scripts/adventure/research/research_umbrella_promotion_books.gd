## 叶子保护伞四阶转职；范围、倍率、前置与实战同源。
extends RefCounted

const BOOKS: Dictionary = {
	"promotion_umbrella_reflect": {
		"title":"反弹","summary":"从前方接收的子弹以1.5倍速度反弹向前方；友方弹保留50%伤害。每反弹一颗敌方子弹，自身损失2%最大生命。","plant_type":38,"tier":1,
		"effects":[{"kind":"umbrella_reflect","speed_multiplier":1.5,"friendly_damage_multiplier":0.5,"health_cost":0.02}]},
	"promotion_umbrella_canopy": {
		"title":"只手遮天","summary":"保护范围从3×3扩大为5×5。","plant_type":38,"tier":1,
		"effects":[{"kind":"umbrella_canopy","radius":2}]},
	"promotion_umbrella_commander": {
		"title":"是，长官！","summary":"免疫爆炸伤害，并吸收周围3×3植物受到的爆炸伤害。","plant_type":38,"tier":2,
		"effects":[{"kind":"umbrella_commander","radius":1}]},
	"promotion_umbrella_no_entry": {
		"title":"禁止入内","summary":"进入保护范围的腾空僵尸额外向右抛飞3.5格，并受到200点伤害。","plant_type":38,"tier":2,
		"effects":[{"kind":"umbrella_no_entry","cells":3.5,"damage":200}]},
	"promotion_umbrella_flower_guard": {
		"title":"护花使者","summary":"周围3×3植物攻击速度+30%（同类光环不叠加）。","plant_type":38,"tier":3,
		"effects":[{"kind":"umbrella_flower_guard","radius":1,"bonus":0.3}]},
	"promotion_umbrella_back_off": {
		"title":"退后！","summary":"自身被啃咬时，将周围3×3敌方僵尸向右抛飞1.5格并造成200点伤害；自身损失5%最大生命。","plant_type":38,"tier":3,
		"effects":[{"kind":"umbrella_back_off","radius":1,"cells":1.5,"damage":200,"health_cost":0.05}]},
	"promotion_umbrella_magic": {
		"title":"魔弹","summary":"反弹的豌豆类子弹伤害+20%，至多命中3个敌人，逐次伤害为100%/75%/50%；反弹的星星子弹获得跟踪且伤害+20%。","plant_type":38,"tier":4,
		"requires":"promotion_umbrella_reflect","effects":[{"kind":"umbrella_magic","damage_multiplier":1.2,"hit_factors":[1.0,0.75,0.5]}]},
	"promotion_umbrella_trap": {
		"title":"陷死","summary":"保护范围内任意植物被啃咬时触发退后！；抛飞范围扩大至5×5。","plant_type":38,"tier":4,
		"requires":"promotion_umbrella_back_off","effects":[{"kind":"umbrella_trap","radius":2}]},
}
