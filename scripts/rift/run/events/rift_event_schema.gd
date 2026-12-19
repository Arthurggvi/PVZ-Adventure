## 事件动作的有限数据契约；新增机制须实现并登记，不接受任意脚本或隐式操作。
extends RefCounted
class_name RiftEventSchema

## [param effect] 配置动作，[param target] 选项所需身份，[param puzzle] 事件谜题。
static func valid(effect: Variant,target: String,puzzle: String) -> bool:
	if not effect is Dictionary or not effect.get("op") is String:
		return false
	if effect.op=="compound":
		return target=="" and effect.get("count") in [3,4,5]
	if RiftEventMutations.OPS.has(str(effect.op)):
		return RiftEventMutations.valid(effect,target)
	match str(effect.op):
		"sun":
			return _integer(effect.get("percent"),-500,500)
		"cards":
			return effect.get("kind") in ["","base","projectile"] and _integer(effect.get("count"),1,4)
		"books","pick_stars":
			return _integer(effect.get("count"),1,4)
		"pick_books","exchange_books":
			return (effect.op!="exchange_books" or target=="book") and _integer(effect.get("count"),2,4) and _integer(effect.get("take"),1,int(effect.count))
		"discount_card","sell","star","quality":
			if not _integer(effect.get("percent"),0,100):
				return false
			match str(effect.op):
				"sell": return target=="card"
				"star": return target=="star"
				"quality": return effect.get("installed") is bool and target==("affix" if effect.installed else "book")
			return true
		"consume","clone","strategy","extract":
			return target=={"consume":"base","clone":"card","strategy":"strategy","extract":"affix"}[effect.op]
		"replace":
			return effect.get("kind") in ["base","projectile"] and effect.get("enchant") is bool and target==("fresh_base" if effect.kind=="base" else "bare_projectile") and (effect.kind!="base" or effect.get("same")==true)
		"capacity","restore","sacrifice":
			return _integer(effect.get("amount"),1,3)
		"income","loan":
			return _integer(effect.get("percent"),1,200) and _integer(effect.get("count"),1,6) and (effect.op!="loan" or _integer(effect.get("payment"),1,100))
		"suspend":
			return target=="trial" and _integer(effect.get("count"),1,2)
		"puzzle":
			return puzzle=="clock" and _integer(effect.get("percent"),1,100) or puzzle=="boxes" and _integer(effect.get("cards"),1,4) and _integer(effect.get("books"),1,4)
	return false

## [param value] 精确整数，[param lo]、[param hi] 闭区间。
static func _integer(value: Variant,lo: int,hi: int) -> bool:
	return (value is int or value is float) and is_finite(value) and float(value)==floorf(float(value)) and float(value)>=lo and float(value)<=hi
