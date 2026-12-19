## Buff 规则及预览数据保持原样；文案由稳定状态 ID 与源文版本解析。
extends RefCounted

static func field(entry: Dictionary, key: String, source: String) -> String:
	var identity: String = str(entry.get("buff_id", ""))
	if identity.is_empty():
		return source
	return Global.localization.revision_text("buff.%s.%s" % [identity, key], source)
