## 任务静态定义。前置完成和最低等级由 activation_mode 决定全部或任一满足。
extends RefCounted
class_name AdventureQuestCatalog

## 任务定义的稳定分类顺序；不使用可翻译文本作为领域身份。
const GROUP_IDS := ["main", "side", "daily", "event", "completed"]
## 旧任务窗口的中文分类接口。UI 全量迁移前保留原始标题及折叠键。
const GROUPS := ["主线任务", "支线任务", "日常任务", "活动任务", "已完成"]

## [param group_id] 为稳定分类；仅旧窗口适配器使用此中文标题，不能作为持久化身份。
static func source_group_caption(group_id: String) -> String:
	var index: int = GROUP_IDS.find(group_id)
	return GROUPS[index] if index >= 0 else group_id
## 作者主页是活动信中唯一允许跳转到浏览器的链接。
const AUTHOR_PROFILE_URL := "https://space.bilibili.com/487448115"
## 活动信使用富文本强调提示、保留作者主页并为祝福语添加流动彩虹色。
const THANK_YOU_LETTER := """[font_size=34][color=#a4452c]感谢你下载这个游戏！[/color][/font_size]
目前游戏仍处于测试阶段，由于作者只会 [color=#24685b]vibe coding[/color]，
如果你遇到任何问题，欢迎及时向我反馈！
当前版本尚未做任何平衡调整，未来可能会对部分内容进行平衡。

我是士兵02，B 站 [url=%s][color=#185f8c]%s[/color][/url]
偶尔直播展示开发流程。
[color=#24685b]这是完全免费开源的二创作品[/color]，如果你是付费下载，请立刻举报商家！ [color=#a4452c](≧▽≦)[/color]
[center][font_size=37][outline_size=6][outline_color=#3b2d31][rainbow freq=1.0 sat=0.70 val=1.0 speed=0.35]祝你游玩愉快！！[/rainbow][/outline_color][/outline_size][/font_size][/center]""" % [AUTHOR_PROFILE_URL, AUTHOR_PROFILE_URL]
## 普通主线和噩梦清场任务共用的强化道具奖励。
const ENHANCEMENT_REWARDS := [{"id": "fertilizer_lv2", "count": 2}, {"id": "growth_agent_lv2", "count": 2}]
## 黑将军支线同时是天梯邀请剧情的奖励凭证。
const BESIEGED_CAMP := "besieged_camp"
## 指定 Boss 击败任务的强化道具奖励。
const BOSS_ENHANCEMENT_REWARDS := [{"id": "fertilizer_lv2", "count": 3}, {"id": "growth_agent_lv2", "count": 3}]
## 时空乱流与天梯日常共用的三级强化道具，各一份。
const DAILY_MODE_REWARDS := [{"id": "growth_agent_lv3", "count": 1}, {"id": "fertilizer_lv3", "count": 1}]
## 收集目标的库存 ID，以及可证明该钥匙已使用的神殿通关记录。
const EDGAR_KEYS := {
	"zombie_island.edgar_temple.nightmare_key": "zombie_island.edgar_temple/nightmare",
	"zombie_island.edgar_temple.nightmare_key_lower": "zombie_island.edgar_temple/terminal",
}
## 整局胜利推进任务，入场消耗双倍次数。两项额度独立，随同一日常记录刷新。
const DAILY_ASCENT := {"id": "daily_ascent", "group": "daily", "title": "每日高升",
	"description": """完成三场战斗（以冒险关卡的最终胜利为准）
[outline_size=4][outline_color=#75430d][color=#ffda54]每日的前三场战斗金币、配方和材料获取量会翻倍哦！[/color][/outline_color][/outline_size]
退出或失败也会消耗双倍次数。同一局的普通、噩梦和终末只计一次，重开另算。""",
	"rich_description": true, "objective": "赢得三场战斗（今日双倍还剩 {remaining} 次）",
	"event": "adventure_battle_won", "target": "", "daily": true, "accept_history": false,
	"requires_completed": [], "min_level": 0, "activation_mode": "all", "count": 3, "double_battles": 3,
	"exp": 0, "coins": 80000, "unlocks": [],
	"items": [{"id": "growth_agent_lv1", "count": 3}, {"id": "fertilizer_lv1", "count": 3}]}
## 每日战斗击杀目标，供任务目录和高频计数共用。
const FRONTLINE_SWEEP := {"id": "daily_frontline_sweep", "group": "daily", "title": "横扫千军",
	"description": "击杀 1000 只僵尸。\n\n每日北京时间 00:00 刷新。请在刷新前领取奖励。",
	"objective": "击杀 1000 只僵尸", "event": "zombie_defeated", "target": "", "daily": true, "accept_history": false,
	"requires_completed": [], "min_level": 0, "activation_mode": "all", "count": 1000,
	"exp": 2000, "coins": 20000, "unlocks": [], "items": []}
## 新旅程的章节、成长目标及旧奖励追加包。
const Extra = preload("res://scripts/adventure/quests/quest_milestone_catalog.gd")
## 稳定 ID 与业务规则；accept_history 仅用于可从现有永久状态恢复的目标。
## 空 event 表示根据当前状态判断完成；completion_level 可指定目标等级。
## adventure_boss_defeated 匹配指定遭遇的击败；history_claim 可补记能证明该击败的旧首通记录。
## additional_equipment_rewards 每个 ID 发放一件独立实例，也开放给已领取原奖励的档案补领一次。
const TASKS: Array[Dictionary] = [
	{"id": "first_expedition", "group": "main", "title": "初出茅庐",
	"description": "通过草坪的普通关卡。\n\n领奖后解锁研究室，可制作第一张植物卡。", "objective": "通过草坪的普通关卡",
	"event": "stage_cleared", "target": "zombie_island.lawn/normal", "daily": false, "accept_history": true,
	"requires_completed": [], "min_level": 0, "activation_mode": "all", "count": 1,
	"exp": 500, "coins": 2000, "unlocks": ["research"],
	"items": [{"id": "recipe_wall_nut", "count": 1}, {"id": "unsaturated_fat", "count": 1}, {"id": "nut_fragments", "count": 1}]},
	{"id": "first_craft", "group": "side", "title": "自力更生",
	"description": "在研究室中制作一张卡片。", "objective": "在研究室中制作一张卡片",
	"event": "card_crafted", "target": "", "daily": false, "accept_history": false,
	"requires_completed": [], "requires_claimed": ["first_expedition"], "min_level": 0, "activation_mode": "all", "count": 1,
	"exp": 200, "coins": 2000, "unlocks": [],
	"items": [{"id": "recipe_potato_mine", "count": 1}, {"id": "plant_starch", "count": 1}, {"id": "explosive_seed", "count": 1}, {"id": "plant_fiber", "count": 1}]},
	{"id": "solid_defense", "group": "main", "title": "固若金汤",
	"description": "通关没落营地的普通阶段。",
	"objective": "通关没落营地普通阶段",
	"event": "stage_cleared", "target": "zombie_island.fallen_camp/normal",
	"daily": false, "accept_history": true,
	"requires_completed": ["first_expedition"], "min_level": 0, "activation_mode": "all", "count": 1,
	"pack": Extra.CAMP, "exp": 1000, "coins": 2000, "unlocks": [], "items": ENHANCEMENT_REWARDS},
	{"id": "dusk_approaches", "group": "main", "title": "日薄西山",
	"description": "通关墓地上游的普通阶段。", "objective": "通关墓地上游普通阶段",
	"event": "stage_cleared", "target": "zombie_island.grave_upstream/normal", "daily": false, "accept_history": true,
	"requires_completed": ["solid_defense"], "min_level": 0, "activation_mode": "all", "count": 1,
	"exp": 1000, "coins": 2000, "unlocks": [], "items": ENHANCEMENT_REWARDS},
	{"id": "silent_hour", "group": "main", "title": "万籁俱寂",
	"description": "通关墓地下游的普通阶段。", "objective": "通关墓地下游普通阶段",
	"event": "stage_cleared", "target": "zombie_island.grave_downstream/normal", "daily": false, "accept_history": true,
	"requires_completed": ["dusk_approaches"], "min_level": 0, "activation_mode": "all", "count": 1,
	"exp": 1000, "coins": 2000, "unlocks": [], "items": ENHANCEMENT_REWARDS + [
		{"id": "recipe_p017", "count": 1}, {"id": "aquatic_fiber", "count": 1}, {"id": "plant_fiber", "count": 1}]},
	Extra.SEWER,
	{"id": "strike_at_the_heart", "group": "main", "title": "直捣黄龙",
	"description": "通关埃德加神殿的普通阶段。领奖后听戴夫说说埃德加的线索，谈完即可解锁城镇商店。",
	"objective": "通关埃德加神殿普通阶段",
	"event": "stage_cleared", "target": "zombie_island.edgar_temple/normal", "daily": false, "accept_history": true,
	"requires_completed": ["sewer_passage"], "min_level": 0, "activation_mode": "all", "count": 1,
	"exp": 2000, "coins": 5000, "unlocks": ["shop"], "unlock_after_step": "shop_dave",
	"items": [{"id": "lawn_nightmare_key", "count": 1}, {"id": "zombie_island.fallen_camp.nightmare_key", "count": 1},
		{"id": "zombie_island.grave_upstream.nightmare_key", "count": 1},
		{"id": "zombie_island.grave_downstream.nightmare_key", "count": 1}]},
	{"id": "unravel_the_clues", "group": "main", "title": "抽丝剥茧",
	"description": "收集埃德加钥匙（上）和埃德加钥匙（下）。\n\n分别击败没落营地噩梦的黑将军与墓地下游噩梦的白爵士，即可在胜利结算中获得。",
	"objective": "收集埃德加钥匙（上）和埃德加钥匙（下）",
	"event": "", "target": "", "daily": false, "accept_history": false, "collect_items": EDGAR_KEYS,
	"requires_completed": ["strike_at_the_heart"], "min_level": 0, "activation_mode": "all", "count": 2,
	"exp": 2000, "coins": 5000, "unlocks": [], "items": []},
	{"id": "hundred_night_battle", "group": "main", "title": "决一死战",
	"description": "使用埃德加钥匙（上）进入埃德加神殿的噩梦阶段，通关后使用埃德加钥匙（下）进入终末阶段，击败僵王博士。",
	"objective": "击败埃德加神殿终末阶段的僵王博士",
	"event": "adventure_boss_defeated", "target": "zombie_island.edgar_temple.terminal.doctor", "evidence": "temple_doctor_defeated",
	"daily": false, "accept_history": false,
	"requires_completed": ["unravel_the_clues"], "min_level": 0, "activation_mode": "all", "count": 1,
	"exp": 5000, "coins": 10000, "unlocks": [], "items": [], "pack": {"id": "terminal_materials_v1", "items": [{"id": "fertilizer_lv5", "count": 1}, {"id": "growth_agent_lv5", "count": 1}]}},
	Extra.COAST, Extra.DEPTHS, Extra.WILDS, Extra.GHOSTLY_LEAD, Extra.EXPLORE, Extra.CONQUER,
	Extra.KEY_MUSHROOM, Extra.KEY_PLAIN, Extra.KEY_SCHOOL, Extra.KEY_TUNDRA, Extra.KEY_BADLANDS, Extra.ENHANCEMENT,
	{"id": "tempered_card", "group": "side", "title": "千锤百炼",
	"description": "拥有或曾成功强化出一张至少 4 星的卡。", "objective": "将任意植物卡培养至至少 4 星",
	"fact": "four_stars", "event": "milestone", "target": "", "daily": false, "accept_history": false,
	"requires_completed": ["solid_defense"], "min_level": 0, "activation_mode": "all", "count": 1,
	"pack": Extra.TEMPERED, "choice_id": "first_promotion_book",
	"exp": 1000, "coins": 2000, "unlocks": ["library"], "unlock_on_completion": true,
	"items": [{"id": "fertilizer_lv2", "count": 3},
		{"id": "growth_agent_lv2", "count": 3}, {"id": "seedling_pot", "count": 3}]},
	Extra.PROMOTION, Extra.TRAINING, Extra.LADDER, Extra.RIFT,
	{"id": "rising_adventurer", "group": "side", "title": "崭露头角",
	"description": "将玩家等级提升至 5 级。", "objective": "玩家等级达到 5 级",
	"event": "", "target": "", "daily": false, "accept_history": false,
	"required_normal_clear": &"zombie_island.fallen_camp", "completion_level": 5,
	"requires_completed": [], "min_level": 0, "activation_mode": "all", "count": 1,
	"exp": 0, "coins": 5000, "unlocks": [], "items": [], "equipment_reward": "adventurer_badge"},
	{"id": "peril_on_the_lawn", "group": "side", "title": "危机四伏",
	"description": "使用草坪的噩梦钥匙进入噩梦阶段并通关。", "objective": "通关草坪噩梦阶段",
	"event": "stage_cleared", "target": "zombie_island.lawn/nightmare", "daily": false, "accept_history": true,
	"requires_completed": ["strike_at_the_heart"], "min_level": 0, "activation_mode": "all", "count": 1,
	"exp": 1000, "coins": 2000, "unlocks": [], "items": ENHANCEMENT_REWARDS},
	{"id": BESIEGED_CAMP, "group": "side", "title": "四面楚歌",
	"description": "使用没落营地的噩梦钥匙进入噩梦阶段，击败黑将军。", "objective": "击败没落营地噩梦阶段的黑将军",
	"event": "adventure_boss_defeated", "target": "zombie_island.fallen_camp.nightmare.black_general",
	"daily": false, "accept_history": true,
	"history_claim": "first_clear/zombie_island.fallen_camp.nightmare",
	"required_normal_clear": AdventureStageRegistry.EDGAR_TEMPLE_ID,
	"requires_completed": [], "min_level": 0, "activation_mode": "all", "count": 1,
	"exp": 0, "coins": 5000, "unlocks": [], "items": []},
	{"id": "graveyard_sunset", "group": "side", "title": "长夜漫漫",
	"description": "使用墓地上游的噩梦钥匙进入噩梦阶段并通关。", "objective": "通关墓地上游噩梦阶段",
	"event": "stage_cleared", "target": "zombie_island.grave_upstream/nightmare", "daily": false, "accept_history": true,
	"requires_completed": ["strike_at_the_heart"], "min_level": 0, "activation_mode": "all", "count": 1,
	"exp": 1000, "coins": 2000, "unlocks": [], "items": ENHANCEMENT_REWARDS},
	{"id": "return_of_the_dead", "group": "side", "title": "死灰复燃",
	"description": "使用墓地下游的噩梦钥匙进入噩梦阶段，击败白爵士。", "objective": "击败墓地下游噩梦阶段的白爵士",
	"event": "adventure_boss_defeated", "target": "zombie_island.grave_downstream.white_duke",
	"daily": false, "accept_history": true,
	"history_claim": "first_clear/zombie_island.grave_downstream.nightmare",
	"requires_completed": ["strike_at_the_heart"], "min_level": 0, "activation_mode": "all", "count": 1,
	"exp": 2000, "coins": 5000, "unlocks": [], "items": BOSS_ENHANCEMENT_REWARDS},
	# 档案加载后会同步任务，跨日仍在线时也满足登录目标。
	{"id": "daily_login", "group": "daily", "title": "日积月累",
	"description": "登录游戏即可完成。\n\n每日北京时间 00:00 刷新。请在刷新前领取奖励。",
	"objective": "登录游戏", "event": "", "target": "", "daily": true, "accept_history": false,
	"requires_completed": [], "min_level": 0, "activation_mode": "all", "count": 1,
	"exp": 0, "coins": 5000, "unlocks": [],
	"items": [{"id": "growth_agent_lv1", "count": 1}, {"id": "fertilizer_lv1", "count": 1}]},
	DAILY_ASCENT,
	{"id": "daily_boss", "group": "daily", "title": "擒贼先擒王",
	"description": "击败任意一个 BOSS。\n\n每日北京时间 00:00 刷新。请在刷新前领取奖励。", "objective": "击败任意一个 BOSS",
	"event": "boss_defeated", "target": "", "daily": true, "accept_history": false,
	"requires_completed": [], "min_level": 0, "activation_mode": "all", "count": 1,
	"exp": 5000, "coins": 10000, "unlocks": [], "items": [{"id": "fertilizer_lv3", "count": 1},
		{"id": "growth_agent_lv3", "count": 1}, {"id": "seedling_pot", "count": 1}]},
	FRONTLINE_SWEEP,
	{"id": "daily_rift_settlement", "group": "daily", "title": "满载而归",
	"description": "通关时空乱流并结算（进度至少达到一层）", "objective": "完成至少一层并结算",
	"event": "rift_settled", "target": "", "daily": true, "accept_history": false, "requires_rift": true,
	"requires_completed": [], "min_level": 0, "activation_mode": "all", "count": 1,
	"exp": 0, "coins": 20000, "unlocks": [], "items": DAILY_MODE_REWARDS},
	{"id": "daily_ladder_clear", "group": "daily", "title": "更上一层楼",
	"description": "通关任意一层天梯模式", "objective": "通关天梯 1 次",
	"event": "ladder_floor_cleared", "target": "", "daily": true, "accept_history": false, "requires_ladder": true,
	"requires_completed": [], "min_level": 0, "activation_mode": "all", "count": 1,
	"exp": 0, "coins": 20000, "unlocks": [], "items": DAILY_MODE_REWARDS},
	{"id": "thank_you", "group": "event", "title": "萍水相逢", "description": THANK_YOU_LETTER,
	"letter": true, "event": "", "target": "", "daily": false, "accept_history": false,
	"requires_completed": ["first_expedition"], "min_level": 0, "activation_mode": "all", "count": 1,
	"exp": 0, "coins": 0, "unlocks": [], "items": [], "equipment_reward": "deepseek_whale",
	"equipment_label": "DeepSeek 鲸鱼娘时装", "additional_equipment_rewards": ["sun_collector", "drop_collector"]},
]

## 返回 [param id] 的独立定义，未知 ID 返回空字典。
static func definition(id: String) -> Dictionary:
	for task: Dictionary in TASKS: # 静态目录唯一 ID。
		if task.id == id:
			return task.duplicate(true)
	return {}
