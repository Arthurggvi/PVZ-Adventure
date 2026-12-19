## 数据驱动的事件独占能力。纯计划只计算确定对象与数值，正式执行统一经Run候选。
extends RefCounted
class_name RiftEventMutations

const OPS: Dictionary={"gear":"event_gear","clock":"event_clock","graft":"event_graft","recycle":"event_recycle","chaos":"event_chaos","wager":"event_stake","socket_marks":"event_nail","mirror_cards":"event_mirror","reverse_trial":"event_trial","stasis":"","rewinds":"","branch_passes":""}

static func valid(effect: Dictionary,target: String) -> bool:
	var op: String=str(effect.get("op",""))
	if not OPS.has(op) or str(OPS[op])!=target:
		return false
	match op:
		"gear": return effect.get("count") in [3,5,8]
		"clock": return effect.get("mode") in ["swap","mean","inherit"]
		"graft": return effect.get("delta") in [-1,0,1]
		"recycle": return effect.get("amount") in [2,3,4]
		"chaos": return effect.get("mode") in [-1,0,1]
		"wager": return effect.get("multiplier") in [-1,1,3,9]
		"socket_marks": return effect.get("count") in [2,3,4]
		"mirror_cards": return effect.get("count") in [1,2,3]
		"reverse_trial": return effect.get("mode") in ["one","erase","two"]
		"stasis": return effect.get("seconds") in [1,1.5,2]
		"rewinds","branch_passes": return effect.get("count") in [2,3,4]
	return false

static func prepare(state: RiftRunState,effect: Dictionary,args: Dictionary,choice: String="") -> Dictionary:
	var op: String=str(effect.op)
	var build: RiftBuildState=state.build
	var uid: String=str(args.get("target",""))
	var donor: String=str(args.get("donor",""))
	var card: Dictionary=build.inventory.card(uid)
	var mods: Dictionary=card.get("event_mods",{})
	var plan: Dictionary={"op":"event_mutation","kind":op,"target":uid,"donor":donor}
	match op:
		"gear":
			if RiftAffixCatalog.Magazine.overrides_slots(RiftAffixCatalog.effect_map(build.affixes(uid))):
				return {}
			plan["changes"]={"repeat_slot":{"slot":int(args.slot),"count":int(effect.count)}}
		"clock":
			if RiftAffixCatalog.Magazine.fixed_interval(RiftAffixCatalog.effect_map(build.affixes(uid)))>0.0 or RiftAffixCatalog.Magazine.fixed_interval(RiftAffixCatalog.effect_map(build.affixes(donor)))>0.0:
				return {}
			var other: Dictionary=build.inventory.card(donor)
			var first: float=RiftEventCardMods.interval(build.catalog,card)
			var second: float=RiftEventCardMods.interval(build.catalog,other)
			var a: float=second
			var b: float=first
			if effect.mode=="mean":
				a=(first+second)*0.5
				b=a
			elif effect.mode=="inherit":
				a=minf(first,second)
				b=a
			# 任一基座最高攻速+50%；继承分支快者不降低速度。
			plan["changes"]={"attack_interval":maxf(first/1.5,a)}
			plan["donor_changes"]={"attack_interval":maxf(second/1.5,b)}
		"graft":
			var grafts: Array=mods.get("grafts",[]).duplicate(true)
			grafts.append({"definition":str(build.inventory.card(donor).definition),"index":int(args.effect)})
			plan["changes"]={"grafts":grafts,"capacity_delta":int(mods.get("capacity_delta",0))+int(effect.delta)}
		"recycle":
			plan["changes"]={"capacity_delta":int(mods.get("capacity_delta",0))-mini(build.inventory.capacity(uid),int(effect.amount))}
		"chaos":
			plan["mode"]=int(effect.mode)
			if int(effect.mode)>=0:
				plan["changes"]={"chaos":int(effect.mode)}
		"wager":
			plan["cash"]=int(args.stake)*int(effect.multiplier)
		"socket_marks":
			var records: Array=card.affixes.duplicate(true)
			plan["book"]=records.pop_at(int(args.affix))
			plan["records"]=records
			plan["count"]=int(effect.count)
		"mirror_cards":
			plan["count"]=int(effect.count)
		"reverse_trial":
			plan["trial"]=int(args.trial)
			plan["second"]=int(args.second_trial)
			plan["mode"]=str(effect.mode)
		"stasis":
			if not RiftEventPuzzle.correct(state,choice):
				return {"op":"wrong"}
			if not state.data.event_perks.stasis.is_empty():
				return {}
			plan["seconds"]=float(effect.seconds)
		"branch_passes":
			plan["count"]=int(effect.count)
		"rewinds":
			if int(state.data.lives)>=RiftRunRules.INITIAL_LIVES:
				return {}
			plan["count"]=int(effect.count)
		_:
			return {}
	# 预检持久化规则；实际消费仍只发生于确认事务。
	if plan.has("changes"):
		var merged: Dictionary=mods.duplicate(true)
		merged.merge(plan.changes,true)
		if RiftEventCardMods.normalize(build.catalog,card,merged)==null:
			return {}
	return plan

static func execute(state: RiftRunState,plan: Dictionary,receipt: Array) -> bool:
	var build: RiftBuildState=state.build
	var uid: String=plan.target
	var donor: String=plan.donor
	match str(plan.kind):
		"gear","clock","graft","recycle","chaos":
			if plan.kind=="chaos" and int(plan.mode)<0:
				if not RiftCommerceInventory.consume(build,uid):
					return false
				receipt.append("弹药已失去。")
				return true
			if not build.inventory.apply_event_mods(uid,plan.changes):
				return false
			if plan.kind=="clock" and not build.inventory.apply_event_mods(donor,plan.donor_changes):
				return false
			if plan.kind in ["graft","recycle"] and not RiftCommerceInventory.consume(build,donor):
				return false
			receipt.append("永久改造已生效。")
		"socket_marks":
			if not build.inventory.replace_affixes(uid,plan.records):
				return false
			state.data.event.pending={"kind":"socket_marks","book":plan.book,"left":int(plan.count)}
			receipt.append("选择要铭刻的物理弹槽。")
		"mirror_cards":
			if not RiftEventMirrors.create(build,uid,int(plan.count)):
				return false
			receipt.append("已生成 %d 个共享培养镜像。"%int(plan.count))
		"reverse_trial":
			var edits: Dictionary=state.data.event_perks.trial_edits
			edits[str(plan.trial)]="reverse"
			if plan.mode!="one":
				edits[str(plan.second)]="erase" if plan.mode=="erase" else "reverse"
			receipt.append("试炼规则已永久改写。")
		"stasis":
			state.data.event_perks.stasis={"left":3,"seconds":float(plan.seconds)}
			receipt.append("接下来三场非首领战，每8秒停止敌军行动%s秒。"%String.num(float(plan.seconds),1))
		"rewinds":
			state.data.event_perks.rewinds+=int(plan.count)
			receipt.append("回溯权限 +%d"%int(plan.count))
		"branch_passes":
			state.data.event_perks.branch_passes+=int(plan.count)
			receipt.append("支路通行权 +%d"%int(plan.count))
		"wager":
			pass # 现金已由原候选执行器入账。
		_:
			return false
	return true
