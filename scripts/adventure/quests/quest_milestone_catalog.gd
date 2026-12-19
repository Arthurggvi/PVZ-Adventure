## 旅程目标与一次性增量奖励。章节引用地图注册编号，不复制关卡身份。
extends RefCounted

## 营地已领基础奖励的档案也可领取这份独立增量。
const CAMP := {"id": "journey_v1", "coins": 3000, "items": [{"id": "growth_agent_lv1", "count": 2}]}
## 四星里程碑的金币、材料与待选择书分开记账。
const TEMPERED := {"id": "journey_v1", "coins": 8000, "items": [{"id": "growth_agent_lv5", "count": 1}]}

## 通关下水道的普通阶段。
const SEWER := {"id": "sewer_passage", "group": "main", "title": "别有洞天",
	"description": "通关下水道的普通阶段。", "objective": "通关下水道普通阶段", "event": "stage_cleared", "target": "zombie_island.sewer/normal",
	"daily": false, "accept_history": true, "requires_completed": ["silent_hour"],
	"min_level": 0, "activation_mode": "all", "count": 1, "exp": 0, "coins": 10000, "unlocks": [],
	"items": [{"id": "growth_agent_lv2", "count": 3}, {"id": "fertilizer_lv2", "count": 3}]}

## 戴夫抵达奇境大陆后交付；先自由探索的玩家可补记普通通关。
const GHOSTLY_LEAD_ID := "wonderland_ghostly_lead"
## 支线奖励依法交付，后续剧情只读取领取凭证。
const GHOSTLY_LEAD := {"id": GHOSTLY_LEAD_ID, "group": "side", "title": "鬼使神差",
	"description": "沿着致幻洋流寻找埃德加。通关普通阶段后，回来找戴夫。",
	"objective": "通关致幻洋流普通阶段", "event": "stage_cleared", "target": "wonderland.psychedelic_current/normal",
	"daily": false, "accept_history": true, "requires_completed": [],
	"requires_step": preload("res://scripts/adventure/tutorial/tutorial_progress.gd").WONDERLAND_ARRIVAL,
	"min_level": 0, "activation_mode": "all", "count": 1, "exp": 0, "coins": 10000, "unlocks": [],
	"items": [{"id": "growth_agent_lv2", "count": 2}, {"id": "fertilizer_lv2", "count": 2}]}

## 奇境大陆第一章：洋流起点与任意两个首层分支。
const COAST := {"id": "wonderland_coast", "group": "main", "title": "乘风破浪",
	"description": "通关致幻洋流，再从蘑菇森林、安息平原、废弃学校中任选两关通关普通阶段。", "objective": "洋流及任意两个初始分支", "event": "chapter", "target": "", "requires_wonderland": true,
	"daily": false, "accept_history": true, "requires_completed": [],
	"min_level": 0, "activation_mode": "all", "count": 3, "exp": 0, "coins": 40000, "unlocks": [],
	"stages": [AdventureStageRegistry.PSYCHEDELIC_CURRENT, AdventureStageRegistry.MUSHROOM_FOREST, AdventureStageRegistry.RESTING_PLAIN, AdventureStageRegistry.ABANDONED_SCHOOL],
	"required_stages": [AdventureStageRegistry.PSYCHEDELIC_CURRENT],
	"items": [{"id": "growth_agent_lv3", "count": 4}, {"id": "fertilizer_lv3", "count": 4}, {"id": "seedling_pot", "count": 8}]}

## 第二章：从五个无Boss节点中任选三处完成噩梦。
const DEPTHS := {"id": "wonderland_depths", "group": "main", "title": "渐入佳境",
	"description": "通关任意三个无Boss关卡的噩梦阶段。钥匙可在其他关卡取得。", "objective": "通关任意3个无Boss关卡噩梦", "event": "chapter", "target": "",
	"daily": false, "accept_history": true, "requires_completed": ["wonderland_coast"],
	"min_level": 0, "activation_mode": "all", "count": 3, "exp": 0, "coins": 60000, "unlocks": [],
	"stage_kind": StagePhaseDefinition.Kind.NIGHTMARE,
	"stages": [AdventureStageRegistry.MUSHROOM_FOREST, AdventureStageRegistry.RESTING_PLAIN, AdventureStageRegistry.ABANDONED_SCHOOL, AdventureStageRegistry.FROZEN_TUNDRA, AdventureStageRegistry.BADLANDS],
	"items": [{"id": "growth_agent_lv4", "count": 4}, {"id": "fertilizer_lv4", "count": 4}, {"id": "seedling_pot", "count": 16}]}

## 第三章：任选三个Boss关卡；熔炉双首领共同构成一个节点。
const WILDS := {"id": "wonderland_wilds", "group": "main", "title": "披荆斩棘",
	"description": "击败任意三个奇境大陆Boss关卡的首领并通关噩梦。熔炉需击败约翰与乔，计为一关。", "objective": "征服任意3个Boss关卡", "event": "chapter", "target": "",
	"daily": false, "accept_history": true, "requires_completed": ["wonderland_depths"],
	"min_level": 0, "activation_mode": "all", "count": 3, "exp": 0, "coins": 80000, "unlocks": [],
	"stage_kind": StagePhaseDefinition.Kind.NIGHTMARE, "require_boss_clear": true,
	"stages": [AdventureStageRegistry.PSYCHEDELIC_CURRENT, AdventureStageRegistry.SNOW_MOUNTAINS, AdventureStageRegistry.GARDEN_AIRSHIP, AdventureStageRegistry.ZOMBIE_CHURCH, AdventureStageRegistry.JOHN_FURNACE],
	"items": [{"id": "growth_agent_lv5", "count": 4}, {"id": "fertilizer_lv5", "count": 4}, {"id": "seedling_pot", "count": 32}]}

## 全图探索候选；未开放的埃德加之山不计入本版目标。
const WONDERLAND_ALL := [AdventureStageRegistry.PSYCHEDELIC_CURRENT, AdventureStageRegistry.MUSHROOM_FOREST,
	AdventureStageRegistry.RESTING_PLAIN, AdventureStageRegistry.ABANDONED_SCHOOL, AdventureStageRegistry.FROZEN_TUNDRA,
	AdventureStageRegistry.BADLANDS, AdventureStageRegistry.SNOW_MOUNTAINS, AdventureStageRegistry.GARDEN_AIRSHIP,
	AdventureStageRegistry.ZOMBIE_CHURCH, AdventureStageRegistry.JOHN_FURNACE]
## 全普通探索支线，奖励独立于原三个章节。
const EXPLORE := {"id": "wonderland_explore_all", "group": "side", "title": "跋山涉水",
	"description": "通关奇境大陆本版全部10个普通关卡。", "objective": "通关全部10个普通关卡", "event": "chapter", "target": "",
	"daily": false, "accept_history": true, "requires_completed": [], "required_normal_clear": &"wonderland.psychedelic_current",
	"min_level": 0, "activation_mode": "all", "count": 10, "exp": 0, "coins": 60000, "unlocks": [],
	"stages": WONDERLAND_ALL,
	"items": [{"id": "growth_agent_lv4", "count": 4}, {"id": "fertilizer_lv4", "count": 4}, {"id": "seedling_pot", "count": 16}]}
## 全噩梦探索支线。
const CONQUER := {"id": "wonderland_conquer_all", "group": "side", "title": "所向披靡",
	"description": "通关奇境大陆本版全部10个噩梦关卡。", "objective": "通关全部10个噩梦关卡", "event": "chapter", "target": "",
	"daily": false, "accept_history": true, "requires_completed": ["wonderland_coast"],
	"min_level": 0, "activation_mode": "all", "count": 10, "exp": 0, "coins": 100000, "unlocks": [],
	"stage_kind": StagePhaseDefinition.Kind.NIGHTMARE, "stages": WONDERLAND_ALL,
	"items": [{"id": "growth_agent_lv5", "count": 4}, {"id": "fertilizer_lv5", "count": 4}, {"id": "seedling_pot", "count": 32}]}

## 钥匙循环支线：完成无Boss关卡噩梦以取得对应区域Boss钥匙。
const KEY_LOOP_REWARDS := [{"id": "growth_agent_lv3", "count": 2}, {"id": "fertilizer_lv3", "count": 2}, {"id": "seedling_pot", "count": 4}]
const KEY_MUSHROOM := {"id": "wonderland_key_mushroom", "group": "side", "title": "柳暗花明",
	"description": "通关蘑菇森林噩梦，获得致幻洋流钥匙。", "objective": "通关蘑菇森林噩梦", "event": "chapter", "target": "",
	"daily": false, "accept_history": true, "requires_completed": [], "required_normal_clear": &"wonderland.mushroom_forest",
	"min_level": 0, "activation_mode": "all", "count": 1, "exp": 0, "coins": 15000, "unlocks": [],
	"stage_kind": StagePhaseDefinition.Kind.NIGHTMARE, "stages": [AdventureStageRegistry.MUSHROOM_FOREST], "items": KEY_LOOP_REWARDS}
const KEY_PLAIN := {"id": "wonderland_key_plain", "group": "side", "title": "扶摇直上",
	"description": "通关安息平原噩梦，获得花园飞艇钥匙。", "objective": "通关安息平原噩梦", "event": "chapter", "target": "",
	"daily": false, "accept_history": true, "requires_completed": [], "required_normal_clear": &"wonderland.resting_plain",
	"min_level": 0, "activation_mode": "all", "count": 1, "exp": 0, "coins": 15000, "unlocks": [],
	"stage_kind": StagePhaseDefinition.Kind.NIGHTMARE, "stages": [AdventureStageRegistry.RESTING_PLAIN], "items": KEY_LOOP_REWARDS}
const KEY_SCHOOL := {"id": "wonderland_key_school", "group": "side", "title": "重见天日",
	"description": "通关废弃学校噩梦，获得圣堂钥匙。", "objective": "通关废弃学校噩梦", "event": "chapter", "target": "",
	"daily": false, "accept_history": true, "requires_completed": [], "required_normal_clear": &"wonderland.abandoned_school",
	"min_level": 0, "activation_mode": "all", "count": 1, "exp": 0, "coins": 15000, "unlocks": [],
	"stage_kind": StagePhaseDefinition.Kind.NIGHTMARE, "stages": [AdventureStageRegistry.ABANDONED_SCHOOL], "items": KEY_LOOP_REWARDS}
const KEY_TUNDRA := {"id": "wonderland_key_tundra", "group": "side", "title": "冰消雪释",
	"description": "通关冻土噩梦，获得边境雪山钥匙。", "objective": "通关冻土噩梦", "event": "chapter", "target": "",
	"daily": false, "accept_history": true, "requires_completed": [], "required_normal_clear": &"wonderland.frozen_tundra",
	"min_level": 0, "activation_mode": "all", "count": 1, "exp": 0, "coins": 15000, "unlocks": [],
	"stage_kind": StagePhaseDefinition.Kind.NIGHTMARE, "stages": [AdventureStageRegistry.FROZEN_TUNDRA], "items": KEY_LOOP_REWARDS}
const KEY_BADLANDS := {"id": "wonderland_key_badlands", "group": "side", "title": "赴汤蹈火",
	"description": "通关恶地噩梦，获得约翰兄弟熔炉钥匙。", "objective": "通关恶地噩梦", "event": "chapter", "target": "",
	"daily": false, "accept_history": true, "requires_completed": [], "required_normal_clear": &"wonderland.badlands",
	"min_level": 0, "activation_mode": "all", "count": 1, "exp": 0, "coins": 15000, "unlocks": [],
	"stage_kind": StagePhaseDefinition.Kind.NIGHTMARE, "stages": [AdventureStageRegistry.BADLANDS], "items": KEY_LOOP_REWARDS}

## 在研究室成功强化一次植物卡。
const ENHANCEMENT := {"id": "first_enhancement", "group": "side", "title": "牛刀小试",
	"description": "在研究室成功强化一次植物卡。", "objective": "成功强化任意植物卡", "event": "milestone", "target": "",
	"daily": false, "accept_history": false, "requires_completed": ["solid_defense"],
	"min_level": 0, "activation_mode": "all", "count": 1, "exp": 0, "coins": 3000, "unlocks": [],
	"requires_feature": "research", "fact": "enhanced", "items": [{"id": "growth_agent_lv2", "count": 2}, {"id": "fertilizer_lv2", "count": 2}]}

## 在研究室为任意植物卡完成一次转职。
const PROMOTION := {"id": "first_promotion", "group": "side", "title": "脱胎换骨",
	"description": "在研究室为任意植物卡完成一次转职。", "objective": "为任意植物卡转职", "event": "milestone", "target": "",
	"daily": false, "accept_history": false, "requires_completed": [],
	"min_level": 0, "activation_mode": "all", "count": 1, "exp": 0, "coins": 10000, "unlocks": [],
	"promotion_goal": true, "fact": "promoted", "items": [{"id": "seedling_pot", "count": 8}]}

## 用专属晶石学习或提升一项角色技能。
const TRAINING := {"id": "character_training", "group": "side", "title": "拿手好戏",
	"description": "用专属晶石学习或提升一项角色技能。", "objective": "用晶石学习或升级角色技能", "event": "milestone", "target": "",
	"daily": false, "accept_history": false, "requires_completed": [],
	"min_level": 0, "activation_mode": "all", "count": 1, "exp": 0, "coins": 8000, "unlocks": [],
	"crystal_goal": true, "fact": "trained", "items": []}

## 在天梯通关第 5 层。
const LADDER := {"id": "ladder_first_boss", "group": "side", "title": "步步高升",
	"description": "在天梯通关第 5 层。", "objective": "通关天梯第 5 层", "event": "milestone", "target": "",
	"daily": false, "accept_history": false, "requires_completed": [],
	"min_level": 0, "activation_mode": "all", "count": 1, "exp": 0, "coins": 20000, "unlocks": [],
	"requires_ladder": true, "entry_fact": "ladder_entered", "fact": "ladder_boss", "items": [{"id": "growth_agent_lv3", "count": 3}, {"id": "fertilizer_lv3", "count": 3}]}

## 在正式时空乱流旅程中击败首领。
const RIFT := {"id": "rift_first_boss", "group": "side", "title": "旗开得胜",
	"description": "在时空乱流旅程中击败首领。", "objective": "击败一名时空乱流首领", "event": "milestone", "target": "",
	"daily": false, "accept_history": false, "requires_completed": [],
	"min_level": 0, "activation_mode": "all", "count": 1, "exp": 0, "coins": 30000, "unlocks": [],
	"requires_rift": true, "entry_fact": "rift_layer", "fact": "rift_boss", "items": [{"id": "growth_agent_lv3", "count": 3}, {"id": "fertilizer_lv3", "count": 3}]}
