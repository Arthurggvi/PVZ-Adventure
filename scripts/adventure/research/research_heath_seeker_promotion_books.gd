## 石楠探索者四阶转职；使用现有冻结卡片成长及独立齐射机制。
extends RefCounted

## 八本稳定转职书；各阶互斥，跨阶可自由组合。
const BOOKS: Dictionary = {
	"promotion_heath_seeker_bloom": {"title":"茂盛","summary":"额外发射3枚飞镖。","plant_type":53,"tier":1,"effects":[{"kind":"heath_darts","count":3}]},
	"promotion_heath_seeker_flow": {"title":"流转","summary":"每击杀一名僵尸，使来源卡当前冷却减少1秒，每次使用最多减少20秒。","plant_type":53,"tier":1,"effects":[{"kind":"heath_flow"}]},
	"promotion_heath_seeker_sharp": {"title":"折锐","summary":"对仍有一类或二类装备防具的单位伤害+100%。","plant_type":53,"tier":2,"effects":[{"kind":"stat","stat":"armored_target_damage","percent":1.0}]},
	"promotion_heath_seeker_fragments": {"title":"碎花","summary":"飞镖击杀时分裂2枚30%伤害的小飞镖，每枚最多穿透1次，不再分裂。","plant_type":53,"tier":2,"effects":[{"kind":"heath_split"}]},
	"promotion_heath_seeker_frost": {"title":"凝冰","summary":"飞镖+1，命中施加5秒特殊冻结、3秒特殊减速与20层脆弱。","plant_type":53,"tier":3,"effects":[{"kind":"heath_darts","count":1},{"kind":"heath_frost"}]},
	"promotion_heath_seeker_burst": {"title":"引爆","summary":"飞镖+1，飞镖击杀时在该格爆炸造成600伤害，对Boss减半。","plant_type":53,"tier":3,"effects":[{"kind":"heath_darts","count":1},{"kind":"heath_kill_blast"}]},
	"promotion_heath_seeker_symphony": {"title":"交响","summary":"本次齐射飞镖数量翻倍，包含前阶额外飞镖。","plant_type":53,"tier":4,"effects":[{"kind":"heath_double"}]},
	"promotion_heath_seeker_fanfare": {"title":"华彩","summary":"飞镖正常消失时引发一格范围爆炸，造成1200伤害。","plant_type":53,"tier":4,"effects":[{"kind":"heath_exit_blast"}]},
}
