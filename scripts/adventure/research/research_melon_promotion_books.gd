## 西瓜投手的转职书目由库存、研究室和出战快照共用。
extends RefCounted

## 重磅保留原生50%触发概率与弹量，仅提高单发及次弹预算。
const HEAVY_DAMAGE_SCALE: float = 1.25
## 次弹相对本轮主弹的伤害比例。
const HEAVY_SECONDARY_SCALE: float = 0.45
## 同一子轮内同一目标累计次弹伤害的上限。
const HEAVY_SECONDARY_CAP: float = 0.90
## 爆射与幻影各自独立乘算的弹体伤害倍率。
const BURST_DAMAGE_SCALE: float = 1.75
const KRATOS_DAMAGE_SCALE: float = 1.65
## 列阵所有额外齐射共享的伤害预算；本株55%，每名同列队友+15个百分点。
const FORMATION_BASE: float = 0.55
const FORMATION_ALLY: float = 0.15
const FORMATION_CAP: float = 1.15

## 四阶各有两个选择，数值成长与投掷词条分别交给统一的出战入口。
const BOOKS := {
	"promotion_melon_scatter": {"title": "散射", "plant_type": 40, "tier": 1,
		"summary": "向本行和相邻行各投掷1个西瓜，各行自动索敌。",
		"effects": [{"kind": "melon_scatter"}]},
	"promotion_melon_heavy": {"title": "重磅出击", "plant_type": 40, "tier": 1,
		"summary": "西瓜伤害提高25%。每轮有50%概率向主目标周围3×3投掷6个西瓜，次弹各45%伤害，同目标次弹总伤不超过90%。",
		"effects": [{"kind": "melon_heavy"}]},
	"promotion_melon_shatter": {"title": "爆碎西瓜", "plant_type": 40, "tier": 2,
		"summary": "伤害+20%。西瓜的溅射伤害提高至直击伤害的55%。",
		"effects": [{"kind": "stat", "stat": "damage", "percent": 0.20}, {"kind": "melon_shatter"}]},
	"promotion_melon_knockback": {"title": "脱线一击", "plant_type": 40, "tier": 2,
		"summary": "伤害+35%，攻速+10%。西瓜命中时轻微击退目标。",
		"effects": [{"kind": "stat", "stat": "damage", "percent": 0.35}, {"kind": "stat", "stat": "attack_rate", "percent": 0.10}, {"kind": "melon_knockback"}]},
	"promotion_melon_burst": {"title": "爆射", "plant_type": 40, "tier": 3,
		"summary": "攻速-10%。西瓜伤害提高75%。",
		"effects": [{"kind": "stat", "stat": "attack_rate", "percent": -0.10}, {"kind": "melon_burst"}]},
	"promotion_melon_stun": {"title": "震撼", "plant_type": 40, "tier": 3,
		"summary": "伤害+45%，攻速+10%。每次命中增加1秒眩晕，剩余眩晕最多叠到1.25秒，受目标韧性影响。",
		"effects": [{"kind": "stat", "stat": "damage", "percent": 0.45}, {"kind": "stat", "stat": "attack_rate", "percent": 0.10}, {"kind": "melon_stun"}]},
	"promotion_melon_kratos": {"title": "克拉托斯", "plant_type": 40, "tier": 4,
		"summary": "蓄力1秒后投出幻影瓜，命中伤害再提高65%。",
		"effects": [{"kind": "melon_kratos"}]},
	"promotion_melon_formation": {"title": "列阵", "plant_type": 40, "tier": 4,
		"summary": "同列每株存活的西瓜投手（含自身）额外连投一次。额外齐射共享55%基础齐射伤害，每多一株队友再增加15%，最多115%。",
		"effects": [{"kind": "melon_formation"}]},
}
