## 出战卡冻结的火龙草词条；颜色以最高阶火焰为准，低阶机制仍保留。
extends RefCounted

## [param rules] 是已选事件集合；原版两格，烈焰与冥炎分别追加两格。
static func columns(rules: Dictionary[String, bool]) -> int:
	return 2 + (2 if rules.has("snapdragon_range") else 0) + (2 if rules.has("snapdragon_hades") else 0)

## [param rules] 决定火焰视觉的调色板；普通原生火焰为0。
static func palette(rules: Dictionary[String, bool]) -> int:
	if rules.has("snapdragon_hades"):
		return 4
	if rules.has("snapdragon_blood"):
		return 3
	if rules.has("snapdragon_ruin"):
		return 2
	return 1 if rules.has("snapdragon_purple") else 0
