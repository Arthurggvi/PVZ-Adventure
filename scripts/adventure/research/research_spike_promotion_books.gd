## 地刺四阶书目；所有选择由同一冻结出战配方解析。
extends RefCounted

const BOOKS: Dictionary = {
	"promotion_spike_thorn_road": {
		"title":"荆棘之路","summary":"攻速和攻击力均变为2倍。","plant_type":22,"tier":1,
		"effects":[{"kind":"stat","stat":"attack_rate","percent":1.0},{"kind":"stat","stat":"damage","final_multiplier":2.0},{"kind":"spike_thorn"}]},
	"promotion_spike_crown": {
		"title":"冕","summary":"扎刺载具或被碾压、巨人砸击时，不再直接死亡，改为承受40%最大生命值的伤害。","plant_type":22,"tier":1,
		"effects":[{"kind":"spike_crown","fraction":0.4}]},
	"promotion_spike_long_road": {
		"title":"道阻且长","summary":"攻击命中附带轻微击退。","plant_type":22,"tier":2,
		"effects":[{"kind":"spike_long_road","distance":12.0}]},
	"promotion_spike_frost": {
		"title":"冻结之刺","summary":"普通扎刺伤害+20，每次命中施加1点冻结值。","plant_type":22,"tier":2,
		"effects":[{"kind":"spike_frost","damage":20,"freeze":1}]},
	"promotion_spike_execution": {
		"title":"斩杀之棘","summary":"命中额外附带目标已损失生命值5%的伤害。","plant_type":22,"tier":3,
		"effects":[{"kind":"spike_execution","fraction":0.05}]},
	"promotion_spike_voltage": {
		"title":"电压棘刺","summary":"命中施加感电（触电），目标再次承伤时触发局部闪电链。","plant_type":22,"tier":3,
		"effects":[{"kind":"spike_voltage"}]},
	"promotion_spike_earth": {
		"title":"大地之棘","summary":"每有一只敌方僵尸处于自身攻击范围，伤害增加100%，最多增加500%。","plant_type":22,"tier":4,
		"effects":[{"kind":"spike_earth","per_enemy":1.0,"cap":5.0}]},
	"promotion_spike_will": {
		"title":"意志","summary":"首次受到致命伤害时锁定1点生命10秒，时间结束后死亡。","plant_type":22,"tier":4,
		"effects":[{"kind":"spike_will","seconds":10.0}]},
}
