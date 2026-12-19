## 研究所只提示当前模式与实时风险，不替玩家放耗材或提交交易。
extends "res://scripts/adventure/tutorial/journey_context_guide.gd"

## 技能名称复用现行本地化入口，不复制转职效果。
const PromotionText = preload("res://scripts/localization/promotion_text.gd")

## 已隐藏花盆提示的冒险档案实例 ID。重新登录会加载新实例，0 表示尚未隐藏。
static var _muted_pot_tip_state_id: int = 0

## [param host] 的 [param mode] 决定当前说明；[param quote] 必须是实时报价，[param target] 仅定位。
## 缺少报价时不虚构概率或成功结果。
func refresh(host: Control, mode: String, quote: Dictionary, target: Control = null) -> void:
	var step: String = "guide_craft" # 合成和强化的阅读状态各自独立。
	var message: String = "选配方，看齐材料，再合成。新卡记得带上场。"
	match mode:
		"upgrade":
			step = "guide_enhance"
			message = Global.localization.revision_text("ui.guide.journey_research_guide.refresh", "主卡留下，耗材会消耗。先看成功率，再强化。")
			var stars: int = int(quote.get("stars", 0)) # 风险与原有强化结算共用同一规则。
			var after: int = AdventureEnhancementRules.result_star(stars, false, bool(quote.get("use_pot", false)))
			if quote.has("chance") and float(quote.chance) >= 1.0:
				message = Global.localization.revision_text("ui.guide.journey_research_guide.refresh", "本次成功率100%。确认主卡和耗材，再强化。")
			elif after < stars:
				var state: AdventureState = Global.global_game_state.adventure_state # 本次登录的运行态，跨研究所窗口共用。
				if state == null or state.get_instance_id() == _muted_pot_tip_state_id:
					clear()
					return
				message = Global.localization.revision_text("ui.guide.journey_research_guide.refresh", "本次失败会掉%d星。可放入%d个育苗花盆保住星级和耗材。") % [stars - after, int(quote.get("pot_required", 0))]
				var caption: String = Global.localization.text(
					"ui.guide.journey_research_guide.hide_pot_tip", "本次登录不再提示") # 明确隐藏的有效期。
				present(host, "guide_enhance_risk", message, target, _mute_pot_tip.bind(state), caption)
				return
		"promotion":
			step = "guide_promotion"
			message = Global.localization.revision_text("ui.guide.journey_research_guide.refresh", "先比较技能再选书。本阶路线选定后不能更换。")
		"character":
			step = "guide_character"
			message = Global.localization.revision_text("ui.guide.journey_research_guide.refresh", "选角色，再选技能。学习和升级都使用该角色的专属晶石。")
	present(host, step, message, target)

## 收起花盆提示。仅在 [param state] 仍是当前登录档案时记录本次登录的隐藏选择。
func _mute_pot_tip(state: AdventureState) -> void:
	if Global.global_game_state.adventure_state == state:
		_muted_pot_tip_state_id = state.get_instance_id()
	clear()

## 转职二次确认写明本次书目与真实费用，交易仍在原服务里重验。
static func promotion_confirmation(quote: Dictionary) -> String:
	var book: Dictionary = PromotionText.definition(str(quote.get("book_id", ""))) # 不根据按钮标题猜技能。
	return Global.localization.revision_text("ui.guide.journey_research_guide.promotion_confirmation", "消耗「%s」和%d金币。\n本阶路线选定后不能更换，星级不变。") % [str(book.get("title", Global.localization.revision_text("ui.guide.journey_research_guide.promotion_confirmation", "所选转职书"))), int(quote.get("fee", AdventurePromotionCatalog.COST))]
