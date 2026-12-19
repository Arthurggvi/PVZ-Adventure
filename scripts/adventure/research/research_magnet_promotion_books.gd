## 磁力菇四阶二选一书目。
extends RefCounted
const BOOKS: Dictionary = {
	"promotion_magnet_eternity": {"title":"永恒","summary":"吸取范围扩大至全屏，白天不会睡觉。","plant_type":32,"tier":1,"effects":[{"kind":"magnet_eternity"}]},
	"promotion_magnet_flux": {"title":"通量","summary":"消化时间与种植冷却减半。","plant_type":32,"tier":1,"effects":[{"kind":"stat","stat":"cooldown","final_multiplier":0.5},{"kind":"magnet_flux","multiplier":0.5}]},
	"promotion_magnet_field": {"title":"磁场","summary":"每轮额外吸取2件铁器。","plant_type":32,"tier":2,"effects":[{"kind":"magnet_field","extra":2}]},
	"promotion_magnet_slingshot": {"title":"弹弓","summary":"消化结束后，将铁器抛向本行及相邻行的敌人，造成其吸取时剩余耐久等量的伤害。","plant_type":32,"tier":2,"effects":[{"kind":"magnet_slingshot"}]},
	"promotion_magnet_conversion": {"title":"转化","summary":"消化结束后，为前方一格的植物授予等同于铁器剩余耐久的护甲。","plant_type":32,"tier":3,"effects":[{"kind":"magnet_conversion"}]},
	"promotion_magnet_gravity": {"title":"引力","summary":"每成功吸取僵尸的铁器，将其所在格的僵尸抛飞1格并造成600伤害。","plant_type":32,"tier":3,"effects":[{"kind":"magnet_gravity","damage":600,"distance":1.0}]},
	"promotion_magnet_phobia": {"title":"磁恐惧","summary":"额外吸取10件铁器；每多吸取一件，消化时间增加1秒。","plant_type":32,"tier":4,"effects":[{"kind":"magnet_phobia","extra":10,"seconds":1.0}]},
	"promotion_magnet_attachment": {"title":"附着","summary":"种植冷却增加3秒；空格正常种植，有植物时附着为基座，随宿主死亡，不单独承伤。","plant_type":32,"tier":4,"effects":[{"kind":"stat","stat":"cooldown","final_flat":3.0},{"kind":"magnet_attachment"}]},
}
