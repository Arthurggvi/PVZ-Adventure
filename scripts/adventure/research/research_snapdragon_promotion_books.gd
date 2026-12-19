## 火龙草四阶独立书目；各阶自由组合，数值走共享成长入口。
extends RefCounted

## 冒险转职火龙草的基础直击伤害，未转职与普通模式沿用原生30点。
const PROMOTED_ATTACK_VALUE: int = 40
## 每次有效喷火独立抽取续攻资格；连续成功仍能递归。
const REPEAT_CHANCE: float = 0.5
## 续攻动画和该轮冷却共用倍速，普通攻击保持原节奏。
const REPEAT_SPEED: float = 2.0
## 斩戈直击增伤；不传递给火浪、灼烧或引爆。
const EXECUTE_DIRECT_MULTIPLIER: float = 1.15
## 血炎直击增伤；保留正常减伤、格挡、临时护甲。
const BLOOD_DIRECT_MULTIPLIER: float = 1.35
## 每次死亡火浪的独立固定伤害，不乘直击倍率。
const WAVE_DAMAGE: int = 450

## 八个稳定书目ID及其冻结效果。
const BOOKS: Dictionary = {
	"promotion_snapdragon_blaze": {"title":"烈焰","summary":"基础攻击力提高至40，攻击范围向前延长两格。","plant_type":55,"tier":1,"effects":[{"kind":"snapdragon_range"}]},
	"promotion_snapdragon_slayer": {"title":"屠龙","summary":"基础攻击力提高至40。每次喷火后有50%概率续攻，续攻动作及该轮冷却耗时减半，可连续触发。","plant_type":55,"tier":1,"effects":[{"kind":"snapdragon_repeat"}]},
	"promotion_snapdragon_omen": {"title":"煞星","summary":"紫色火焰，攻速+30%，对仍有一类或二类防具的僵尸伤害+100%。","plant_type":55,"tier":2,"effects":[{"kind":"stat","stat":"attack_rate","percent":0.3},{"kind":"stat","stat":"armored_target_damage","percent":1.0},{"kind":"snapdragon_purple"}]},
	"promotion_snapdragon_ruin": {"title":"破军","summary":"暗红火焰，攻速+30%，命中施加5秒灼烧和1层引爆值。","plant_type":55,"tier":2,"effects":[{"kind":"stat","stat":"attack_rate","percent":0.3},{"kind":"snapdragon_ruin"}]},
	"promotion_snapdragon_execute": {"title":"斩戈","summary":"直接喷火伤害+15%，处决命中前本体当前生命低于最大生命20%的僵尸，播放辣椒焚化演出。","plant_type":55,"tier":3,"effects":[{"kind":"snapdragon_execute"}]},
	"promotion_snapdragon_wave": {"title":"火浪","summary":"每个被自身火焰击杀的敌人释放3×3同色火浪，造成450点伤害并施加7秒灼烧，击杀可传播。","plant_type":55,"tier":3,"effects":[{"kind":"snapdragon_wave"}]},
	"promotion_snapdragon_blood": {"title":"血炎","summary":"猩红火焰，直接喷火伤害+35%，攻击无视一类和二类防具，保留其余防御。","plant_type":55,"tier":4,"effects":[{"kind":"snapdragon_blood"}]},
	"promotion_snapdragon_hades": {"title":"冥炎","summary":"黑红白冥炎，攻击范围向前延长两格；普通僵尸的最大生命及当前生命减少等量，绕过减伤和格挡，对Boss仍为原生伤害。","plant_type":55,"tier":4,"effects":[{"kind":"snapdragon_hades"}]},
}
