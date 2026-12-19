## 魔术菇四阶二选一；花色与特殊攻击分别由同一运行时解释。
extends RefCounted

## 技能书稳定ID进入既有研究、掉落和出战快照目录。
const BOOKS: Dictionary = {
	"promotion_magic_heart": {"title": "Heart", "plant_type": 57, "tier": 1,
		"summary": "25%扑克变为红心，双倍伤害并眩晕0.3秒；攻速+15%。",
		"effects": [{"kind": "magic_heart"}]},
	"promotion_magic_dead": {"title": "大变死尸", "plant_type": 57, "tier": 1,
		"summary": "每攻击7次随机对一名非Boss敌人造成400基础伤害；本击致死禁止其死亡派生效果。",
		"effects": [{"kind": "magic_dead"}]},
	"promotion_magic_club": {"title": "Club", "plant_type": 57, "tier": 2,
		"summary": "25%扑克变为梅花，命中分裂6枚旋转悬浮牌，半径1格、伤害40%及词条效果50%，每张母牌每个飞行程至多分裂一次，不再分裂。所有花牌继承其他花色的弱化效果。",
		"effects": [{"kind": "magic_club"}]},
	"promotion_magic_knife": {"title": "袖里藏刀", "plant_type": 57, "tier": 2,
		"summary": "每攻击4次向前方散射3枚贯穿飞刀，施加3秒流血（每半秒损失1%最大本体生命，最多20点）及2层创伤；特殊攻击也推进其他特殊攻击计数。",
		"effects": [{"kind": "magic_knife"}]},
	"promotion_magic_diamond": {"title": "Diamond", "plant_type": 57, "tier": 3,
		"summary": "25%扑克变为方片，贯穿路径敌人并灼烧1秒；普通攻击改为正向散射1至3枚扑克；单枚伤害倍率依次为100%、85%、75%，词条不衰减。",
		"effects": [{"kind": "magic_diamond"}]},
	"promotion_magic_hat": {"title": "帽子戏法", "plant_type": 57, "tier": 3,
		"summary": "每攻击6次随机锁定一名敌方僵尸，落下大帽子并召唤其独立魅惑复制体（本体生命及防具耐久减半，出生后12秒自然消散）；每次特殊攻击获得50护甲。",
		"effects": [{"kind": "magic_hat"}]},
	"promotion_magic_spade": {"title": "Spade", "plant_type": 57, "tier": 4,
		"summary": "25%扑克变为黑桃，抵达屏幕边缘折返一次并恢复分裂资格，命中施加30%劣化与2点引爆值；每轮攻击有50%概率连发，可继续触发。",
		"effects": [{"kind": "magic_spade"}]},
	"promotion_magic_laugh": {"title": "哈...哈！", "plant_type": 57, "tier": 4,
		"summary": "每攻击5次随机将一名不足半血的非Boss僵尸变为同等阶（至少三阶）小鬼，至少保留原目标剩余有效生命的35%（不足部分以护甲补足）；攻速+30%。",
		"effects": [{"kind": "magic_laugh"}]},
}
