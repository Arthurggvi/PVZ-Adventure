## 蒲公英四阶转职；各阶自由混选，增量按冻结书目累计。
extends RefCounted

## 八本独立书目；数值属性仍由共享成长入口处理。
const BOOKS: Dictionary = {
	"promotion_dandelion_first_wind": {"title":"伊始之风","summary":"攻速+20%，每个攻击子轮最多锁定两个不同敌人。","plant_type":54,"tier":1,"effects":[{"kind":"stat","stat":"attack_rate","percent":0.2},{"kind":"dandelion_targets","count":1}]},
	"promotion_dandelion_all_wind": {"title":"岚外岚","summary":"攻速+20%，索敌范围扩展至所有行，可命中空中单位。","plant_type":54,"tier":1,"effects":[{"kind":"stat","stat":"attack_rate","percent":0.2},{"kind":"dandelion_all_lanes"}]},
	"promotion_dandelion_spring": {"title":"扫春","summary":"连续攻击次数+1，种子命中施加3秒灼烧。","plant_type":54,"tier":2,"effects":[{"kind":"dandelion_volley","count":1},{"kind":"dandelion_burn"}]},
	"promotion_dandelion_petals": {"title":"落英","summary":"攻速+50%，种子额外穿透1次。","plant_type":54,"tier":2,"effects":[{"kind":"stat","stat":"attack_rate","percent":0.5},{"kind":"dandelion_pierce","count":1}]},
	"promotion_dandelion_glow": {"title":"映霞","summary":"种子的爆炸溅射范围扩大至3×3。","plant_type":54,"tier":3,"effects":[{"kind":"dandelion_wide"}]},
	"promotion_dandelion_lantern": {"title":"灯火","summary":"种子命中时向上下相邻行各分裂一颗50%伤害的种子，分裂弹不会再次分裂。","plant_type":54,"tier":3,"effects":[{"kind":"dandelion_split"}]},
	"promotion_dandelion_skyline": {"title":"天际","summary":"连续攻击次数+2，每个子轮可锁定的不同敌人数量+2。","plant_type":54,"tier":4,"effects":[{"kind":"dandelion_volley","count":2},{"kind":"dandelion_targets","count":2}]},
	"promotion_dandelion_dust": {"title":"尘埃","summary":"种子额外穿透4次，命中施加1秒眩晕。","plant_type":54,"tier":4,"effects":[{"kind":"dandelion_pierce","count":4},{"kind":"dandelion_stun"}]},
}
