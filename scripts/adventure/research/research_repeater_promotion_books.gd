## 双发射手四阶转职书；每阶二选一，所有弹种与额外发数由同一冻结选择解析。
extends RefCounted

## 每转增加星级基础伤害的25%，四阶累计倍率为1.25、1.50、1.75、2.00。
## 目录的最终倍率按乘算合成，使用相邻累计倍率之比，保证转职加算而非每阶复利。
const DAMAGE_STEP_1: float = 1.25
const DAMAGE_STEP_2: float = 1.50 / 1.25
const DAMAGE_STEP_3: float = 1.75 / 1.50
const DAMAGE_STEP_4: float = 2.00 / 1.75

## 每转的原生攻击时钟加成，目录按百分比加算。
const ATTACK_RATE_PER_TIER: float = 0.05

## 每本书增加一发，并独占四分之一弹种抽签区间；四转后每轮共六发。
const BOOKS: Dictionary = {
	"promotion_repeater_deep_blue": {
		"title": "深蓝之星", "summary": "基础伤害+25%（以星级基础伤害为基准，逐转加算），攻速+5%；每轮多射1发（80%伤害）；25%的豌豆化为深蓝冻结弹，命中附加减速与1点冻结值。", "plant_type": 8, "tier": 1,
		"effects": [{"kind": "stat", "stat": "damage", "final_multiplier": DAMAGE_STEP_1}, {"kind": "stat", "stat": "attack_rate", "percent": ATTACK_RATE_PER_TIER}, {"kind": "repeater_variant", "variant": "frost", "extra_shots": 1, "chance": 0.25}]},
	"promotion_repeater_deep_red": {
		"title": "深红之星", "summary": "基础伤害+25%（以星级基础伤害为基准，逐转加算），攻速+5%；每轮多射1发（80%伤害）；25%的豌豆化为红焰焚烧弹，保留火豆溅射，命中附加1秒弱灼烧（最多约20%原生一发伤害）。", "plant_type": 8, "tier": 1,
		"effects": [{"kind": "stat", "stat": "damage", "final_multiplier": DAMAGE_STEP_1}, {"kind": "stat", "stat": "attack_rate", "percent": ATTACK_RATE_PER_TIER}, {"kind": "repeater_variant", "variant": "ember", "extra_shots": 1, "chance": 0.25}]},
	"promotion_repeater_pride": {
		"title": "傲慢之眼", "summary": "基础伤害+25%（以星级基础伤害为基准，逐转加算），攻速+5%；每轮多射1发（80%伤害）；25%的豌豆化为震撼弹，命中眩晕0.4秒，并击退无二类防具的非载具僵尸。", "plant_type": 8, "tier": 2,
		"effects": [{"kind": "stat", "stat": "damage", "final_multiplier": DAMAGE_STEP_2}, {"kind": "stat", "stat": "attack_rate", "percent": ATTACK_RATE_PER_TIER}, {"kind": "repeater_variant", "variant": "shock", "extra_shots": 1, "chance": 0.25}]},
	"promotion_repeater_wrath": {
		"title": "暴怒之眼", "summary": "基础伤害+25%（以星级基础伤害为基准，逐转加算），攻速+5%；每轮多射1发（80%伤害）；25%的豌豆化为引爆弹，命中叠加5%劣化，最多25%，并积累1点引爆值；满10点引爆，造成一格180点固定伤害。", "plant_type": 8, "tier": 2,
		"effects": [{"kind": "stat", "stat": "damage", "final_multiplier": DAMAGE_STEP_2}, {"kind": "stat", "stat": "attack_rate", "percent": ATTACK_RATE_PER_TIER}, {"kind": "repeater_variant", "variant": "detonation", "extra_shots": 1, "chance": 0.25}]},
	"promotion_repeater_poor_star": {
		"title": "穷星之触", "summary": "基础伤害+25%（以星级基础伤害为基准，逐转加算），攻速+5%；每轮多射1发（80%伤害）；25%的豌豆化为晨星弹。命中散出5颗40%伤害深色星，每颗再分裂3颗45%母星伤害浅色星。", "plant_type": 8, "tier": 3,
		"effects": [{"kind": "stat", "stat": "damage", "final_multiplier": DAMAGE_STEP_3}, {"kind": "stat", "stat": "attack_rate", "percent": ATTACK_RATE_PER_TIER}, {"kind": "repeater_variant", "variant": "morning", "extra_shots": 1, "chance": 0.25}]},
	"promotion_repeater_abyss": {
		"title": "奈落之触", "summary": "基础伤害+25%（以星级基础伤害为基准，逐转加算），攻速+5%；每轮多射1发（80%伤害）；25%的豌豆化为地狱弹。命中留下后移5秒的黑色漩涡，每秒吸取周围3×3敌人最大本体生命的0.075%（最多6点），等量治疗本株。", "plant_type": 8, "tier": 3,
		"effects": [{"kind": "stat", "stat": "damage", "final_multiplier": DAMAGE_STEP_3}, {"kind": "stat", "stat": "attack_rate", "percent": ATTACK_RATE_PER_TIER}, {"kind": "repeater_variant", "variant": "hell", "extra_shots": 1, "chance": 0.25}]},
	"promotion_repeater_nyx": {
		"title": "倪克斯", "summary": "基础伤害+25%（以星级基础伤害为基准，逐转加算），攻速+5%；每轮多射1发（80%伤害）；25%的豌豆化为辉夜弹。命中绽开彩色星屑，停留3秒，接触敌人每0.15秒结算1点固定伤害；重叠星屑不重复结算。", "plant_type": 8, "tier": 4,
		"effects": [{"kind": "stat", "stat": "damage", "final_multiplier": DAMAGE_STEP_4}, {"kind": "stat", "stat": "attack_rate", "percent": ATTACK_RATE_PER_TIER}, {"kind": "repeater_variant", "variant": "kaguya", "extra_shots": 1, "chance": 0.25}]},
	"promotion_repeater_hades": {
		"title": "哈迪斯", "summary": "基础伤害+25%（以星级基础伤害为基准，逐转加算），攻速+5%；每轮多射1发（80%伤害）；25%的豌豆化为冥弹，穿透并处决有效生命低于10%的非巨人普通僵尸；否则为周围3×3敌人附加缠怨，每秒流失最大本体生命的0.2%（最多15点），直至死亡。", "plant_type": 8, "tier": 4,
		"effects": [{"kind": "stat", "stat": "damage", "final_multiplier": DAMAGE_STEP_4}, {"kind": "stat", "stat": "attack_rate", "percent": ATTACK_RATE_PER_TIER}, {"kind": "repeater_variant", "variant": "hades", "extra_shots": 1, "chance": 0.25}]},
}
