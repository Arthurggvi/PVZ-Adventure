## 词条展示投影；品质参数来自 qualities[quality].effects，固定描述来自目录。
extends RefCounted
class_name RiftAssemblyAffix

const GROUPS: Dictionary={
	"damage":["mag_heavy","mag_full_damage","mag_same","mag_mix","first_damage","damage_multiplier","crit","charge","berserker","bath","blood_growth","blood_blade","giant","erosion","sniper","spare_damage","wealth_damage","focus","darkstar","summon_master","summon_floor","slot_position","execution","armor_shards","thorns","backlash"],
	"speed":["mag_speed","mag_full","haste","hit_cooldown","spinup","kill_reset","reload_reset","pea_signal","adrenaline"],
	"ice":["freeze_charge","death_freeze","shatter"],
	"fire":["heat","fuse","ash_faith"],
	"heal":["revive","scavenger","symbiosis","antiheal","lifesteal","regen","blood_contract","will_health"],
	"defense":["bank","shield","block","sturdy","unyielding","shot_armor","adapt","nut_guard","guard_share","rescue","doom"],
	"capacity":["mag_discount","capacity_override","capacity_add","colony"],
	"economy":["death_sun","interest","bounty","treasure","veteran"],
	"link":["mag_spray","mag_side","slot_rewrite","slot_trigger","cycle_echo","gift_replay","blank_fill","capsule_replay","haunt_hit","supper_volley","bounce_legs","ping_pong","repeat_payload","echo_delay","fork_every","blank","return_once","swarm_count","blink","detour","extra_split","infection_count","specimen","capsule","memory","seam","mixed","mirror","multi_fire","twin","lob_support","same_aura","diversity","lone","war_flag","conductor","low_groups","delay_burst","backwater"],
	"death":["mag_death","death_spray","glass","haunt","vengeance","swallow","death_repeat","requiem","vengeance_attacks","will_transfer","breed","reserve"],
	"control":["follow_push","pull","root_trap"],
}
const CATEGORIES: Dictionary={"damage":"伤害","speed":"攻速与冷却","ice":"冰冻","fire":"火焰","heal":"恢复","defense":"防护","capacity":"容量","economy":"收益","link":"弹道与联动","death":"亡语与复生","control":"控制","special":"特殊机制"}

static func describe(catalog: RiftAffixCatalog,item: Dictionary,owner: String) -> Dictionary:
	var id: String=str(item.id)
	var d: Dictionary=catalog.definition_for(id)
	var q: int=int(item.quality)
	var grade: Dictionary=d.qualities[q]
	var effects: Dictionary=grade.effects
	var score: int=int(grade.score)
	var key: String=_category(effects)
	var current: Dictionary=_variable(id,effects)
	var plain: String=str(current.get("plain",d.description))
	if id.begins_with(RiftEventComposite.PREFIX):
		var lines: PackedStringArray=[]
		for part: Dictionary in RiftEventComposite.parts(id):
			var item_detail: Dictionary=describe(catalog,part,owner)
			lines.append(str(item_detail.name)+"："+str(item_detail.plain))
		plain="；".join(lines)
	var effect: String=str(current.get("rich",_fixed_markup(id,plain,key)))
	var targets: PackedStringArray=[]
	for target: String in d.targets:
		if target in ["base","projectile"]: targets.append("基座" if target=="base" else "弹药")
	var count: int=catalog.quality_count(id)
	return {"id":id,"name":str(d.name),"score":score,"rarity":RiftAssemblyTheme.rarity(score),"color":RiftAssemblyTheme.tier(score),"key":key,"category":CATEGORIES[key],"quality":q,"grades":count,"separate_trigger":not current.is_empty(),"grade":"固定品质" if count==1 else "等级 %d / %d"%[q+1,count],"owner":"基座词条" if owner=="base" else ("弹药词条" if owner=="projectile" else "适用："+" / ".join(targets)),"targets":" / ".join(targets),"trigger":str(current.get("trigger",_trigger(id))),"plain":plain,"rich":effect,"summary":str(current.get("summary",CATEGORIES[key])),"min_slots":int(d.get("min_slots",0)),"ordered":bool(d.get("ordered_only",false))}

static func _category(effects: Dictionary) -> String:
	for group: String in GROUPS:
		for key: String in GROUPS[group]:
			if effects.has(key): return group
	return "special"

static func _pct(value: Variant) -> String:
	return ("%0.1f"%(float(value)*100.0)).trim_suffix(".0")+"%"

static func _num(value: Variant) -> String:
	return ("%0.2f"%float(value)).trim_suffix("0").trim_suffix("0").trim_suffix(".")

static func _make(trigger: String,before: String,amount: String,after: String,key: String,summary: String="") -> Dictionary:
	return {"trigger":trigger,"plain":before+amount+after,"rich":before+RiftAssemblyTheme.emphasis(amount,key)+after,"summary":summary if not summary.is_empty() else amount}

## 每个多档词条明确投影当期数值，不将多档位原始文案展示为当前能力。
static func _variable(id: String,e: Dictionary) -> Dictionary:
	match id:
		"first_shot": return _make("本场首颗实际主弹","伤害倍率 ","×"+_num(e.first_damage),"。","damage")
		"freeze_hit": return _make("实际命中","施加冻结值 ",_num(e.freeze_charge),"。","ice")
		"legacy": return _make("自身真实死亡","暂存阳光 ","+"+_num(e.death_sun),"，胜利时随房间奖励结算。","economy")
		"swarm": return _make("每第三颗该弹药主弹首次命中","释放 ",_num(e.swarm_count)+" 颗","追踪小弹。","link")
		"infection": return _make("受击者死亡","向附近最多 ",_num(e.infection_count)+" 名","敌人传播一种可传播负面状态。","link")
		"classic_haste": return _make("常驻","攻击速度 ","+"+_pct(e.haste),"。","speed")
		"classic_crit": return _make("实际主弹伤害","有 ",_pct(e.crit)," 概率造成双倍主伤。","damage")
		"classic_heavy":
			var value: String="+"+_pct(float(e.damage_multiplier)-1.0)
			var cost: String="+"+_num(e.capacity_add)
			return {"trigger":"常驻","plain":"伤害 "+value+"；弹药容量成本 "+cost+"。","rich":"伤害 "+RiftAssemblyTheme.emphasis(value,"damage")+"；容量成本 "+RiftAssemblyTheme.emphasis(cost,"negative")+"。","summary":"伤害 "+value}
		"classic_hit_cooldown": return _make("每次有效命中","母株剩余基础冷却缩短 ",_num(e.hit_cooldown)+" 秒","。","speed")
		"classic_berserker": return _make("每缺失 5% 最大生命","伤害 ","+"+_pct(e.berserker),"。","damage")
		"classic_lifesteal": return _make("实际弹药造成伤害","按实际伤害的 ",_pct(e.lifesteal)," 治疗真实在场母株。","heal")
		"classic_regen": return _make("每秒","恢复最大生命 ",_pct(e.regen),"。","heal")
		"classic_block": return _make("每次受到伤害","固定格挡 ",_num(e.block)," 点。","defense")
		"classic_sturdy": return _make("常驻","最大生命 ","+"+_pct(e.sturdy),"。","defense")
		"classic_thorns": return _make("实际受到伤害","将实伤的 ",_pct(e.thorns)," 反弹给原生攻击者。","damage")
		"classic_nut_guard": return _make("相邻每株坚果","获得 ",_pct(e.nut_guard)," 乘算减伤。","defense")
		"classic_erosion": return _make("每次实伤命中","削减目标减伤 ",_num(float(e.erosion)*100)+" 个百分点","，本场累计侵蚀上限 75%。","damage")
		"classic_bounty": return _make("归属基座的实际弹药击杀","胜利额外结算阳光 ","+"+_num(e.bounty),"。","economy")
		"classic_execution": return _make("实际本体伤害后","普通敌人存活生命降至 ",_pct(e.execution)," 时同击处决，不越过原生免疫、换体与阶段保护。","damage")
	return {}

## 固定品质保留权威完整叙述；仅在数字层做阅读强调，不解析文案以推断玩法。
static func _fixed_markup(id: String,value: String,key: String) -> String:
	match id:
		"lightweight": return RiftAssemblyTheme.emphasis("容量归零","capacity")+"，伤害 "+RiftAssemblyTheme.emphasis("降低20%","negative")+"。"
		"glass": return RiftAssemblyTheme.emphasis("基座容量归零","capacity")+"，"+RiftAssemblyTheme.emphasis("任一有效战斗伤害致死","negative")+"。"
		"classic_blood": return "每颗实际主弹消耗"+RiftAssemblyTheme.emphasis("10%剩余本体生命","negative")+"（最低保留1点），实际支付时本场累计伤害"+RiftAssemblyTheme.emphasis("+20个百分点","damage")+"。"
	var regex:=RegEx.new()
	regex.compile("[+×-]?[0-9]+(?:\\.[0-9]+)?(?:%|秒|点|颗|格|次|段|株|阳光)?")
	var out: String=""
	var cursor: int=0
	for m: RegExMatch in regex.search_all(value):
		out+=value.substr(cursor,m.get_start()-cursor)+RiftAssemblyTheme.emphasis(m.get_string(),key)
		cursor=m.get_end()
	return out+value.substr(cursor)

static func _trigger(id: String) -> String:
	if id in ["revive","classic_will_transfer","classic_will_health","classic_reserve"]: return "自身死亡"
	if id in ["classic_death_repeat","classic_darkstar","vengeance","classic_vengeance_attacks"]: return "友方死亡"
	if id in ["slot_rewrite","slot_position"]: return "物理弹槽"
	if id in ["classic_swallow","classic_requiem","classic_elite","classic_greed"]: return "开战时"
	if id in ["classic_shield","classic_adapt","classic_adrenaline","classic_doom","classic_unyield","classic_bath"]: return "受到伤害 / 生命变化"
	if id in ["blink","detour","shatter","conductor","fuse","memory","follow_push","backlash","antiheal","pull","six_echo","haunt","root","return","slot_trigger"]: return "弹药命中"
	if id in ["classic_multi","classic_twin","classic_spinup","classic_charge","classic_blood","classic_shot_armor","after_sound","repeat_payload","fork","cycle","blank","mixed","delay","mirror","death_spray","time_capsule","classic_contract"]: return "攻击 / 发射"
	if id in ["classic_kill_reset","classic_breed","specimen","dismantle"]: return "击杀 / 击碎"
	if id in ["classic_interest","classic_veteran","classic_treasure"]: return "胜利结算"
	if id in ["classic_colony","classic_pea_signal","classic_lob_support","classic_guard_share","classic_rescue","classic_diversity","classic_war_flag","classic_same_aura","classic_focus"]: return "阵容联动"
	return "效果"
