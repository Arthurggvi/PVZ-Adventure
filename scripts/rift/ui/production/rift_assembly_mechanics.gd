## 结构化原生能力。只显示目录中明确存在的数值，不估算实际战斗伤害。
extends RefCounted
class_name RiftAssemblyMechanics

static func add(rows: Array,key: String,title: String,detail: String="") -> void:
	rows.append({"key":key,"title":title,"detail":detail})

static func rows(kind: String,d: Dictionary) -> Array:
	var result: Array=[]
	if d.is_empty(): return result
	var mods: Dictionary=d.get("event_mods",{})
	if mods.has("repeat_slot"):
		add(result,"link","重编弹仓",("%d号槽额外取弹%d次"%[int(mods.repeat_slot.slot)+1,int(mods.repeat_slot.count)])+("（暂不生效）" if bool(d.get("slot_override",false)) else ""))
	if mods.has("chaos"):
		add(result,"link","混沌弹药","每次实际发射随机弹种")
	if mods.has("mirror_root"):
		add(result,"link","共享培养",str(mods.mirror_root))
	if mods.has("socket_affixes"):
		add(result,"link","弹槽刻印","%d 个已刻印槽"%mods.socket_affixes.size())
	if kind=="base":
		if bool(d.get("ash",false)):
			add(result,"fire","一次性基座","战斗中可部署")
		elif not d.get("emission_sites",[]).is_empty():
			add(result,"control","投掷攻击" if d.get("trajectory")=="lob" else "直射攻击","使用已装配弹药")
			var topology: String={"lanes":"多路发射","tracking":"追踪弹道","returning":"回旋弹道"}.get(d.get("topology",""),"")
			if not topology.is_empty(): add(result,"link",topology)
		if bool(d.get("pierce",false)): add(result,"damage","原生穿透")
		if d.has("range_cells"): add(result,"control","原生射程","%.1f 格"%float(d.range_cells))
		if d.has("blast_radius"): add(result,"fire","爆炸覆盖","%d × %d 格"%[2*int(d.blast_radius)+1,2*int(d.blast_radius)+1])
		if bool(d.get("permanent_crater",false)): add(result,"special","永久弹坑")
		if d.has("effective_attack_interval"):
			add(result,"speed","基础攻击间隔","%.2f 秒（固定）"%float(d.effective_attack_interval))
		elif d.has("attack_interval"):
			add(result,"speed","基础攻击间隔","%.2f 秒"%float(d.attack_interval))
		if d.has("native_damage"): add(result,"damage","基础能力伤害",str(int(d.native_damage)))
		if d.has("native_interval"): add(result,"speed","基础能力间隔","%.2f 秒"%float(d.native_interval))
		if d.has("freeze_seconds"): add(result,"ice","基础冻结","%.1f 秒"%float(d.freeze_seconds))
		if d.has("damage_factor"): add(result,"damage","基础弹药伤害倍率","×%.2f"%float(d.damage_factor))
		if d.has("utility"):
			var u: Dictionary=d.utility
			match str(u.kind):
				"sun":
					add(result,"economy","阳光生产","每 %.1f 秒 +%d · 单场上限 %d"%[float(u.interval),int(u.value),int(u.cap)])
					if u.has("maturity"): add(result,"economy","成熟后","%.1f 秒后每次 +%d"%[float(u.maturity),int(u.mature_value)])
				"heal": add(result,"heal","相邻植物治疗","每秒恢复最大生命 %.0f%%"%(float(u.fraction)*100))
				"area_guard": add(result,"defense","范围保护","自身与相邻植物减伤 %.0f%%"%(float(u.fraction)*100))
				"torch": add(result,"fire","直射主弹强化","经过时伤害 +%.0f%%"%(float(u.fraction)*100))
		return result
	if bool(d.get("pierce",false)): add(result,"damage","穿透")
	if d.has("range_cells"): add(result,"control","射程","%.1f 格"%float(d.range_cells))
	if int(d.get("split_count",0))>0: add(result,"link","分裂","%d 枚 · 伤害 %.0f%% · 射程 %.1f 格"%[int(d.split_count),float(d.split_factor)*100,float(d.split_range_cells)])
	for e: Dictionary in d.get("effects",[]):
		match str(e.kind):
			"slow": add(result,"ice","减速","%.1f 秒"%float(e.seconds))
			"fire": add(result,"fire","火焰属性","解除目标冰冻")
			"splash": add(result,"damage","溅射","基础伤害 %d"%int(e.damage))
			"blast": add(result,"fire","范围爆炸","%s × %d 格 · %s%d 伤害"%[String.num(float(e.width),1),int(e.rows),"额外 " if int(e.primary)==0 else "每目标 ",int(e.damage)])
			"armor": add(result,"damage","防具伤害","×%.1f"%float(e.factor))
			"butter": add(result,"control","黄油控制","%.1f 秒"%float(e.seconds))
			"chain": add(result,"link","连锁","最多 %d 次 · 每跳 %.0f%% 伤害 · 范围 %.1f 格"%[int(e.count),float(e.decay)*100,float(e.radius)])
			"slime": add(result,"control","黏液","%.1f 秒 · 移速 %.0f%%"%[float(e.seconds),float(e.move)*100])
			"parasite": add(result,"link","寄生","%.1f 秒 · 感染者死亡或本弹击杀 · %.1f 格内最多 %d 个目标 · %d 代"%[float(e.seconds),float(e.radius),int(e.count),int(e.generations)])
			"sunder": add(result,"damage","裂甲","%.1f 秒 · 承伤 +%.0f%%"%[float(e.seconds),(float(e.factor)-1.0)*100])
			"seed": add(result,"fire","易燃标记","%.1f 秒 · 火焰引爆 %d / 死亡爆炸 %d · %.1f 格"%[float(e.seconds),int(e.damage),int(e.death_damage),float(e.radius)])
			"leech": add(result,"heal","同排治疗","生命比例最低的受伤植物 · 实伤 %.0f%%"%(float(e.fraction)*100))
			"push": add(result,"control","击退","基础 %.2f 格"%float(e.cells))
	return result
