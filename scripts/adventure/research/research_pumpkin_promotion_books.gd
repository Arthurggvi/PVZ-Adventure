extends RefCounted
## Eight immutable pumpkin books; the intentionally long title is preserved verbatim.
const REPAIR_ID = "promotion_pumpkin_repair"
const BOOKS: Dictionary = {
	"promotion_pumpkin_double": {"title":"哦？","summary":"最大生命值翻倍。","plant_type":31,"tier":1,
		"effects":[{"kind":"stat","stat":"max_health","final_multiplier":2.0}]},
	REPAIR_ID: {"title":"啊！","summary":"种植冷却减少25%。可用此卡替换自身已破损的南瓜，替换触发旧南瓜亡语。","plant_type":31,"tier":1,
		"effects":[{"kind":"stat","stat":"cooldown","final_multiplier":0.75},{"kind":"pumpkin_repair"}]},
	"promotion_pumpkin_transfer": {"title":"嗯。","summary":"内部植物承受的伤害双倍转移至南瓜。","plant_type":31,"tier":2,
		"effects":[{"kind":"pumpkin_transfer","multiplier":2.0}]},
	"promotion_pumpkin_armor": {"title":"呵。","summary":"任意形式死亡时，为内部植物授予自身最大生命值50%的护甲。","plant_type":31,"tier":2,
		"effects":[{"kind":"pumpkin_armor","fraction":0.5}]},
	"promotion_pumpkin_regen": {"title":"嘻。","summary":"自身及内部植物免疫负面效果，每秒恢复各自1%最大生命。","plant_type":31,"tier":3,
		"effects":[{"kind":"pumpkin_regen","fraction":0.01}]},
	"promotion_pumpkin_rage": {"title":"嗷。","summary":"死亡时使内部植物无敌5秒、攻速增加200%持续5秒。","plant_type":31,"tier":3,
		"effects":[{"kind":"pumpkin_rage","seconds":5.0,"rate":3.0}]},
	"promotion_pumpkin_cap": {"title":"没人告诉你们我真的好喜欢南瓜罩因为这样给转职起名字真的真的好简单啊","summary":"单次承伤不超过自身最大生命的5%，碾压及砸击为10%。","plant_type":31,"tier":4,
		"effects":[{"kind":"pumpkin_cap","fraction":0.05,"crush_fraction":0.10}]},
	"promotion_pumpkin_freeze": {"title":"哈","summary":"死亡时冻结周围3×3格的僵尸7秒，并将来源卡剩余冷却减半。","plant_type":31,"tier":4,
		"effects":[{"kind":"pumpkin_freeze","seconds":7.0,"cooldown_factor":0.5}]},
}
