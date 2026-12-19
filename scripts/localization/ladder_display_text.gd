## 天梯显示投影。商品 ID、积分结算、楼层和奖励记录不参与翻译。
extends RefCounted
class_name LadderDisplayText

## 与背包共享物品名称，金币及简称保持自己的展示键。
static func product_title(offer: Dictionary, short: bool = false) -> String:
	var source: String = str(offer.get("short_title" if short else "title", ""))
	if short or str(offer.get("item", "")).is_empty():
		return Global.localization.revision_text("ladder.shop.%s.%s" % [str(offer.get("id", "")), "short_title" if short else "title"], source)
	return Global.localization.text("item.%s.name" % str(offer.item), source)

## 首领的天梯显示名可能与原图鉴目录不同，不反写物种身份。
static func boss_name(species: int, source: String) -> String:
	return Global.localization.revision_text("ladder.boss.%d.name" % species, source)

static func caption(field: String, source: String) -> String:
	return Global.localization.revision_text("ladder.caption." + field, source)
