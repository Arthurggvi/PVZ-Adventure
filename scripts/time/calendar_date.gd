## 纯公历日期协议；不读系统时钟、场景或玩家档案。
extends RefCounted

## [param value] 为空或规范公历 YYYY-MM-DD 时返回 true，保证日期可直接排序。
static func valid_day(value: Variant) -> bool:
	if not value is String:
		return false
	if value.is_empty():
		return true
	var parts: PackedStringArray = value.split("-") # 拒绝非规范日期与无效月份。
	if parts.size() != 3 or value.length() != 10:
		return false
	for part: String in parts: # 三个分量均须是十进制整数。
		if not part.is_valid_int():
			return false
	var year: int = int(parts[0]) # 公历年，拒绝零年。
	var month: int = int(parts[1]) # 公历月，范围 1..12。
	var date: int = int(parts[2]) # 月内日期，按闰年上限校验。
	if year < 1 or month < 1 or month > 12 or value != "%04d-%02d-%02d" % [year, month, date]:
		return false
	var leap: bool = year % 4 == 0 and (year % 100 != 0 or year % 400 == 0) # 公历闰年规则。
	var days: Array[int] = [31, 29 if leap else 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31] # 各月天数。
	return date >= 1 and date <= days[month - 1]
