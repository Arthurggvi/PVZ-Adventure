## 高能柚子的转职目录；冻结事件直接提供战斗参数，不从描述反推数值。
extends RefCounted

const BOOKS: Dictionary = {
	"promotion_citron_stable_charge": {
		"title":"稳定电荷","summary":"主弹击杀僵尸后，若仍有剩余伤害容量，则继续穿透飞行，直至容量耗尽。","plant_type":56,"tier":1,
		"effects":[{"kind":"citron_stable_charge"}]},
	"promotion_citron_pressure_burst": {
		"title":"感压爆炸","summary":"主弹有效命中时向四周释放6枚完整电能球，以原版电能豌豆的伤害与放电方式缓慢飞行，4秒后消失。","plant_type":56,"tier":1,
		"effects":[{"kind":"citron_pressure_burst","count":6,"seconds":4.0,"speed_factor":0.45}]},
	"promotion_citron_thunder_run": {
		"title":"奔雷","summary":"主弹每飞行一格引来落雷，对3×3范围造成80点基础伤害并眩晕0.5秒；主弹命中附带轻微击退。","plant_type":56,"tier":2,
		"effects":[{"kind":"citron_thunder_run","damage":80,"stun":0.5,"step_cells":1.0,"push_cells":0.15}]},
	"promotion_citron_negative_pressure": {
		"title":"负压黑洞","summary":"每枚主弹首次有效命中时生成持续5秒的黑洞，缓慢向发射者方向漂移，吸引3×3内僵尸和可牵引实体弹体。每秒造成30点基础伤害并眩晕0.2秒。","plant_type":56,"tier":2,
		"effects":[{"kind":"citron_negative_pressure","damage":30,"stun":0.2,"seconds":5.0,"interval":1.0,"drift_cells":0.12,"pull_cells":0.65}]},
	"promotion_citron_superconducting": {
		"title":"超导回路","summary":"本株主弹与派生攻击每实际击杀一名僵尸，恢复本轮10%充能，每轮最多恢复60%。","plant_type":56,"tier":3,
		"effects":[{"kind":"citron_superconducting","refund":0.1,"cap":0.6}]},
	"promotion_citron_resonance": {
		"title":"电磁谐振","summary":"同一僵尸先后受到本株两种不同攻击（主弹、电球、落雷、黑洞）时，引发3×3内150点基础伤害的电磁爆炸；同一目标触发间隔1秒。爆炸不再次触发谐振。","plant_type":56,"tier":3,
		"effects":[{"kind":"citron_resonance","damage":150,"cooldown":1.0}]},
	"promotion_citron_electric_family": {
		"title":"电磁共生","summary":"周围3×3内每有一株其他闪电家族植物，本株伤害+30%，充能时间缩短0.3秒。","plant_type":56,"tier":4,
		"effects":[{"kind":"citron_electric_family","damage_bonus":0.3,"charge_reduction":0.3}]},
	"promotion_citron_triple_volley": {
		"title":"三相齐射","summary":"每轮攻击在正前方扇形区域同时发射3枚全伤主弹；各自独立继承前三转效果。","plant_type":56,"tier":4,
		"effects":[{"kind":"citron_triple_volley","count":3,"half_angle":18.0}]},
}
