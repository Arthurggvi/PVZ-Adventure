## 固定章节与课页身份。纸页只持有当前示例所需正式图稿。
extends RefCounted
class_name RiftTutorialLessons

const CHAPTERS := [
	["战斗","combat",[
		["布阵 → 开战","board",["base_1","zombie","ammo_pea"],[]],
		["部署区域","deploy",["base_1","zombie"],[]],
		["战中灰烬","ash",["base_21","zombie","base_1"],[]],
		["下场重新布阵","reset_board",["base_1","base_8","card_back"],[]]
	]],
	["装配","socket",[
		["装入弹药","equip",["base_1","ammo_pea","socket"],[]],
		["弹药转移","swap",["base_1","ammo_ice_pea","socket","base_8"],[]],
		["部署容量","capacity",["base_1","ammo_pea","socket"],[]],
		["发射策略","fire",["ammo_pea","ammo_ice_pea","ammo_electric","base_8","socket","base_1"],RiftFireStrategy.IDS],
		["卡牌属性","quality",["base_1","socket","book","rarity_epic"],[]]
	]],
	["成长","victory",[
		["胜利奖励","income",["combat","zombie","base_1"],[]],
		["升级扩容","rank",["card_back","socket","socket"],[]],
		["四种成长","growth",["socket","coin","card_back","book"],["扩军","投资","招募","研习"]]
	]],
	["交易","shop",[
		["购买","buy",["shop","card_back","book"],[]],
		["出售 / 刷新 / 订购","trade",["card_back","shop","book","base_1","base_8"],[]]
	]],
	["锻造","blacksmith",[
		["升星 / 融合","forge_star",["card_back","blacksmith","card_back"],[]],
		["安装 / 提取","forge_affix",["book","blacksmith","card_back"],[]],
		["洗炼","forge_reroll",["book","blacksmith","book"],[]],
		["品质提升","forge_quality",["book","blacksmith","book"],[]]
	]],
	["路线","event",[
		["三选一","route",["combat","shop","event"],["战斗","商店","奇遇"]],
		["精英战","elite",["combat","elite","zombie","card_back","book"],[]],
		["奇遇选择","event_choice",["event","card_back","book","base_1","base_8"],[]],
		["奇遇改造","event_rule",["event","base_1","socket","ammo_pea","ammo_ice_pea"],[]]
	]],
	["深入","boss",[
		["每层十房","floor",["combat","event","book"],[]],
		["每三层首领","boss",["combat","boss","book"],[]],
		["试炼累积","trial",["book","zombie","combat"],[]],
		["主题轮换","theme",["theme_camp","boss","theme_grave","theme_snow"],[]]
	]],
	["结算","book",[
		["普通战败","lives",["combat","defeat","victory"],[]],
		["首领战败","boss_defeat",["boss","defeat","book"],[]],
		["成绩与奖励","score",["coin","growth_agent","book"],[]],
		["保存 / 继续","save",["book","town","combat"],[]]
	]]
]
