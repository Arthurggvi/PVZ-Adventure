## 固定测试阵容；直接使用正式库存和战场投影，不替换攻击/命中实现。
extends RefCounted

const Secondary=preload("res://tests/rift/secondary_damage_cases.gd")

static func arm(s: Node) -> bool:
	if s.case_id in Secondary.CASES:return Secondary.arm(s)
	match s.case_id:
		"geometry","mirror":
			var ammo: Array=[["fire_pea",[]],["ice_pea",[]],["fire_pea",[]],["ice_pea",[]]]
			var word: String="repeat_payload" if s.case_id=="geometry" else "mirror"
			for item: Array in [["cattail",Vector2i(0,1)],["threepeater",Vector2i(2,1)],["bloomerang",Vector2i(4,1)]]:
				s.add_base(item[0],[word,"classic_berserker","classic_sturdy"],ammo,item[1])
				if s.case_id=="mirror":
					var donor: String=s.add_base("pea",[],[["fire_pea",[]]],item[1]+Vector2i(0,1))
					s.roles[donor]["donor"]=true
		"chain":
			s.add_base("pea",["classic_bounty","classic_breed","classic_kill_reset"],[["electric",[]]],Vector2i(0,1))
		"blast":
			s.add_base("pea",["classic_bounty","classic_breed","classic_kill_reset","classic_reserve"],[["explosive",[]]],Vector2i(0,1))
			s.add_base("pea",["classic_bounty","classic_breed","classic_kill_reset"],[["cob_cannon",[]]],Vector2i(3,1))
			s.add_base("cactus",["classic_berserker","classic_sturdy","classic_breed"],[["ice_pea",["lightweight"]],["",[]]],Vector2i.ZERO,true)
		"stress":
			var ammo: Array=[["star",["recursion","swarm","haunt","classic_twin","slot_trigger"]],["electric",["classic_twin","memory","conductor","detour","haunt"]],["explosive",["fuse","infection","return","classic_heavy","haunt"]],["cob_cannon",["classic_twin","classic_crit","classic_heavy","detour","lightweight"]]]
			s.add_base("gatling",["magazine_spray","magazine_side","classic_multi","six_echo","death_spray"],ammo,Vector2i(0,1))
			s.add_base("threepeater",["magazine_full","magazine_side","cycle","mixed","death_spray"],ammo,Vector2i(1,2))
			s.add_base("cattail",["repeat_payload","blank","classic_multi","time_capsule","revive"],ammo,Vector2i(2,1))
			s.add_base("lob_probe",["delay","death_spray","after_sound","classic_multi","revive"],ammo,Vector2i(3,1))
			s.add_base("bloomerang",["repeat_payload","after_sound","six_echo","classic_multi","revive"],ammo,Vector2i(4,1))
			for uid: String in s.roles:
				if s.roles[uid].id=="cattail":
					s.check(s.build.try_equip(uid,1,""),"real empty virtual slot")
					s.check(s.build.inventory.apply_event_mods(uid,{"repeat_slot":{"slot":2,"count":8},"socket_affixes":{"1":{"id":"classic_heavy","quality":3}}}),"virtual slot stress modifications")
				elif s.roles[uid].id=="lob_probe":
					s.check(s.build.inventory.apply_event_mods(uid,{"repeat_slot":{"slot":0,"count":8},"attack_interval":0.5}),"event repeat and cadence")
		_:
			return false
	return s.failures==0

static func encounter(case_id: String) -> Array[Dictionary]:
	if case_id in Secondary.CASES:return Secondary.encounter(case_id)
	var result: Array[Dictionary]=[]
	if case_id in ["blast","chain"]:
		for lane: int in ([0,0,3,4] if case_id=="blast" else [0,1]):
			result.append({"species":1,"lane":lane,"offset":-2,"time":0.1,"tier":"base","affixes":[]})
	else:
		for lane: int in 5:
			for index: int in (3 if case_id=="stress" else 1):
				result.append({"species":1,"lane":lane,"offset":-2+index,"time":0.1,"tier":"base","affixes":[]})
	result.append({"species":1,"lane":0,"offset":0,"time":180.0,"tier":"base","affixes":[]})
	return result

static func verify(s: Node) -> void:
	if s.case_id in Secondary.CASES:
		await Secondary.verify(s)
		return
	match s.case_id:
		"geometry","mirror":
			await _geometry(s)
		"chain":
			await _chain(s)
		"blast":
			await _blast(s)
		"stress":
			await _stress(s)

static func _geometry(s: Node) -> void:
	for frame: int in (1200 if s.case_id=="mirror" else 600):
		await s.get_tree().physics_frame
	for uid: String in s.roles:
		if bool(s.roles[uid].get("donor",false)):continue
		var id: String=s.roles[uid].id
		var stat: Dictionary=s.counts[uid]
		print("GEOMETRY_RESULT ",id," ",stat)
		if not s.check(stat.root>=3 and stat.derived>=(1 if s.case_id=="mirror" else 2),"actual "+s.case_id+" emission "+id):
			continue
		match id:
			"cattail":
				s.check(stat.root_track==stat.root,"root tracking fixture")
				s.check(stat.child_track==stat.derived,s.case_id+" inherits current tracking geometry")
			"bloomerang":
				s.check(stat.root_return==stat.root,"root returning fixture")
				s.check(stat.child_return==stat.derived,s.case_id+" inherits current return geometry")
			"threepeater":
				s.check(stat.root_offlane>0 and stat.child_offlane>0,"actual offlane root and child")
				s.check(stat.child_offlane_shift==stat.child_offlane,s.case_id+" inherits current lane shift")

static func _blast(s: Node) -> void:
	var p: RiftAffixProgram=s.rt._effects.program
	for frame: int in 300:
		await s.get_tree().physics_frame
		if s.enemies.has(0) and s.enemies[0].size()==2 and s.enemies.has(4):
			var a: Variant=s.enemies[0][1].get_ref()
			var b: Variant=s.enemies[4][0].get_ref()
			if (not is_instance_valid(a) or a.is_death) and (not is_instance_valid(b) or b.is_death):break
	var a: Variant=s.enemies.get(0,[])[1].get_ref() if s.enemies.get(0,[]).size()>1 else null
	var b: Variant=s.enemies.get(4,[])[0].get_ref() if s.enemies.get(4,[]).size()>0 else null
	var area_deaths: int=0
	for evidence: Dictionary in s.damage_evidence:
		if int(evidence.tags)&CombatHitScope.HitTag.AREA and int(evidence.remaining)<=int(evidence.death_hp):
			area_deaths+=1
	if not s.check((not is_instance_valid(a) or a.is_death) and (not is_instance_valid(b) or b.is_death) and area_deaths>=2,"both real secondary casualties",s.damage_evidence):
		return
	var a_primary: Zombie000Base=s.enemies[0][0].get_ref()
	var b_primary: Zombie000Base=s.enemies[3][0].get_ref()
	s.check(is_instance_valid(a_primary) and not a_primary.is_death and is_instance_valid(b_primary) and not b_primary.is_death,"primary targets survived")
	for frame: int in 12:await s.get_tree().physics_frame
	var ledger: Dictionary=p.classic.rewards.snapshot()
	var clones: int=p.classic.summons._clone_costs.size()
	print("BLAST_ATTRIBUTION ledger=",ledger," clones=",clones)
	s.check(ledger.kills==2 and ledger.bounty==4,"secondary kills credited to source bounty")
	s.check(clones==2,"secondary kills trigger source breed")
	# 实际主弹击杀作为阳性对照；不直接调用词条或伪造回执。
	a_primary.hp_component.curr_hp=a_primary.hp_component.death_hp+1
	b_primary.hp_component.curr_hp=b_primary.hp_component.death_hp+1
	for frame: int in 300:await s.get_tree().physics_frame
	var after: Dictionary=p.classic.rewards.snapshot()
	print("BLAST_CONTROL ledger=",after," clones=",p.classic.summons._clone_costs.size())
	s.check(after.kills>=2 and p.classic.summons._clone_costs.size()==2,"direct kill positive control")
	# 原生死亡触发替补；未部署的独立仙人掌使用真实冻结配方。
	var source: String=""
	for uid: String in s.roles:
		if s.roles[uid].cell==Vector2i(0,1) and not s.roles[uid].bench:source=uid
	var old: Plant000Base=p.living(source)
	if s.check(is_instance_valid(old),"reserve source alive"):
		old.hp_component.Hp_loss_death(false)
		for frame: int in 60:await s.get_tree().physics_frame
		var replacements: int=0
		for uid: String in p.plants:
			if p.loadouts.is_temporary(uid) and p.loadouts._temporary[uid].kind=="reserve" and p.living(uid)!=null:
				replacements+=1
		print("TEMPORARY_RESULT replacements=",replacements," used=",s.build.used_capacity()," limit=",s.build.effective_capacity())
		s.check(replacements==1 and s.build.used_capacity()<=s.build.effective_capacity(),"actual reserve birth and capacity")

static func _stress(s: Node) -> void:
	var p: RiftAffixProgram=s.rt._effects.program
	for i: int in 5400:
		await s.get_tree().physics_frame
		if i%60==59:s.sample()
		if i%900==899:print("STRESS_SAMPLE ",s.sample())
		if s.rt._finished:break
	s.check(p.timeline.elapsed>=89.0 and not s.rt._finished,"90-second sustained native combat")
	for uid: String in s.roles:
		s.check(s.counts[uid].root>=10,"stress base actual roots "+str(s.roles[uid].id),s.counts[uid])
	print("STRESS_PEAK ",s.peak)
	# 停止新原生攻击，观察已存在弹体、延迟事件和队列是否收敛。
	for actor: RiftClassicActor in p.classic.actors.values():
		var attack: AttackComponentBulletBase=actor.attack()
		if attack!=null:attack.disable_component(ComponentNormBase.E_IsEnableFactor.Character)
	for i: int in 1200:
		await s.get_tree().physics_frame
	var drained: Dictionary=s.sample()
	print("STRESS_DRAIN ",drained)
	s.check(int(drained.pending)==0 and int(drained.timeline)==0 and int(drained.bullets)==0,"in-flight payloads and queues drain after cease fire")

static func _chain(s: Node) -> void:
	var p: RiftAffixProgram=s.rt._effects.program
	for frame: int in 450:
		await s.get_tree().physics_frame
		if s.damage_evidence.any(func(e: Dictionary)->bool: return int(e.lane)==1 and (int(e.tags)&CombatHitScope.HitTag.ELECTRIC)!=0 and int(e.remaining)<=int(e.death_hp)):break
	var kill: bool=s.damage_evidence.any(func(e: Dictionary)->bool: return int(e.lane)==1 and (int(e.tags)&CombatHitScope.HitTag.ELECTRIC)!=0 and int(e.remaining)<=int(e.death_hp))
	var primary: Zombie000Base=s.enemies[0][0].get_ref() as Zombie000Base if s.enemies.get(0,[]).size()>0 else null
	if not s.check(kill and is_instance_valid(primary) and not primary.is_death,"real chain collateral kill with live primary",s.damage_evidence):return
	var ledger: Dictionary=p.classic.rewards.snapshot()
	print("CHAIN_ATTRIBUTION ledger=",ledger," clones=",p.classic.summons._clone_costs.size())
	s.check(ledger.kills==1 and ledger.bounty==2,"chain kill credited")
	s.check(p.classic.summons._clone_costs.size()==1,"chain kill triggers breeding")
	primary.hp_component.curr_hp=primary.hp_component.death_hp+1
	for frame: int in 300:await s.get_tree().physics_frame
	print("CHAIN_CONTROL ledger=",p.classic.rewards.snapshot()," clones=",p.classic.summons._clone_costs.size())
	s.check(p.classic.rewards.snapshot().kills>=1 and p.classic.summons._clone_costs.size()==1,"chain direct kill positive control")
