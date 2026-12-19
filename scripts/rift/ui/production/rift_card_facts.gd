## 基座与弹药的纯展示投影：只解释现有定义，绝不模拟最终伤害。
extends RefCounted
class_name RiftCardFacts

## [param definition] 当前权威弹药定义；基础伤害未计星级/词条/目标防御。
static func ammo(definition: Dictionary) -> String:
	var blast: Dictionary = RiftAmmoRules.find(definition.get("effects",[]),"blast")
	var primary: bool = not blast.is_empty() and int(blast.primary)==1
	var lines: PackedStringArray=[] if primary else ["基础伤害 %d"%int(definition.damage)]
	if bool(definition.get("pierce",false)):
		lines.append("可穿透")
	if definition.has("range_cells"):
		lines.append("射程 %.1f 格"%float(definition.range_cells))
	if int(definition.get("split_count",0))>0:
		lines.append("分裂 %d 枚 · 基础伤害 %.0f%%"%[int(definition.split_count),float(definition.split_factor)*100.0])
	for effect: Dictionary in definition.get("effects",[]):
		var label: String=_effect(effect)
		if not label.is_empty():
			lines.append(label)
	return "\n".join(lines)

## [param definition] 只显示目录内明确指定的基座参数；不读取原生植物场景。
static func base(definition: Dictionary) -> String:
	var lines: PackedStringArray=[]
	if bool(definition.get("ash",false)):
		lines.append("一次性基座 · 战斗中可部署")
	elif not definition.get("emission_sites",[]).is_empty():
		lines.append("投掷攻击" if definition.get("trajectory")=="lob" else "直射攻击")
		if definition.has("topology"):
			lines.append(str({"lanes":"多路发射","tracking":"追踪弹道","returning":"回旋弹道"}.get(definition.topology,"")))
	if definition.has("effective_attack_interval"):
		lines.append("固定攻击间隔 %.1f 秒"%float(definition.effective_attack_interval))
	elif definition.has("attack_interval"):
		lines.append("基础攻击间隔 %.1f 秒"%float(definition.attack_interval))
	if definition.has("native_damage"):
		lines.append("基础能力伤害 %d"%int(definition.native_damage))
	if definition.has("native_interval"):
		lines.append("基础能力间隔 %.1f 秒"%float(definition.native_interval))
	if definition.has("freeze_seconds"):
		lines.append("基础冻结 %.1f 秒"%float(definition.freeze_seconds))
	if definition.has("damage_factor"):
		lines.append("基础弹药伤害倍率 ×%.1f"%float(definition.damage_factor))
	if definition.has("utility"):
		var rule: Dictionary=definition.utility
		match str(rule.kind):
			"sun":
				lines.append("每 %.1f 秒生产 %d 阳光 · 单场上限 %d"%[float(rule.interval),int(rule.value),int(rule.cap)])
				if rule.has("maturity"):
					lines.append("%.1f 秒后每次生产 %d 阳光"%[float(rule.maturity),int(rule.mature_value)])
			"heal":
				lines.append("每秒治疗相邻植物最大生命的 %.0f%%"%(float(rule.fraction)*100.0))
			"area_guard":
				lines.append("自身及相邻植物减伤 %.0f%%"%(float(rule.fraction)*100.0))
			"torch":
				lines.append("强化经过的直射主弹 · 伤害 +%.0f%%"%(float(rule.fraction)*100.0))
	return "\n".join(lines)

## [param effect] 已校验效果记录。文案与实际命中机制一一对应。
static func _effect(effect: Dictionary) -> String:
	match str(effect.kind):
		"slow": return "减速 %.1f 秒"%float(effect.seconds)
		"fire": return "火焰属性 · 解除目标冰冻"
		"splash": return "基础溅射伤害 %d"%int(effect.damage)
		"blast": return "%s × %d 格爆炸 · %s%d 伤害"%[String.num(float(effect.width),1),int(effect.rows),"额外 " if int(effect.primary)==0 else "每目标 ",int(effect.damage)]
		"armor": return "对防具伤害 ×%.1f"%float(effect.factor)
		"butter": return "黄油控制 %.1f 秒"%float(effect.seconds)
		"chain": return "额外连锁最多 %d 次 · 每跳伤害保留 %.0f%%"%[int(effect.count),float(effect.decay)*100.0]
		"slime": return "黏液 %.1f 秒 · 移速降至 %.0f%%"%[float(effect.seconds),float(effect.move)*100.0]
		"parasite": return "寄生 %.1f 秒 · 感染者死亡或本弹击杀时传播至最多 %d 个目标"%[float(effect.seconds),int(effect.count)]
		"sunder": return "承伤 +%.0f%% · %.1f 秒"%[(float(effect.factor)-1.0)*100.0,float(effect.seconds)]
		"seed": return "易燃 %.1f 秒 · 火焰 %d / 死亡 %d"%[float(effect.seconds),int(effect.damage),int(effect.death_damage)]
		"leech": return "按实际伤害的 %.0f%% 治疗同排生命比例最低的受伤植物"%(float(effect.fraction)*100.0)
		"push": return "基础击退 %.2f 格"%float(effect.cells)
	return ""
