## 原生二次伤害归因补验。以真实发射建立标记，以原生伤害触发反应，不制造击杀回执。
extends RefCounted

const CASES: Array[String]=["seed","fuse","conductor","pull","death"]

static func arm(s: Node) -> bool:
	var words: Array=["classic_bounty","classic_breed","classic_kill_reset","classic_lifesteal"]
	var ammo: Array=[["pea",[]]]
	match s.case_id:
		"seed": ammo=[["seed",[]]]
		"fuse","conductor","pull": ammo=[["pea",[s.case_id]]]
		"death":
			words.append("magazine_death")
			ammo=[["cob_cannon",[]],["pea",[]]]
	s.add_base("pea",words,ammo,Vector2i(0,1))
	return s.failures==0

static func encounter(case_id: String) -> Array[Dictionary]:
	var result: Array[Dictionary]=[]
	for lane: int in ([0,1] if case_id in ["death","pull"] else [0,0]):
		result.append({"species":1,"lane":lane,"offset":-2,"time":0.1,"tier":"base","affixes":[]})
	result.append({"species":1,"lane":4,"offset":0,"time":180.0,"tier":"base","affixes":[]})
	return result

static func place(s: Node,z: Zombie000Base,group: Array) -> void:
	var board: BoardRuntime=s.rt._game.board
	if s.case_id=="death":
		z.global_position=board.cell_at(Vector2i(z.lane,2)).get_spawn_global_position()
		z.hp_component.curr_hp=z.hp_component.death_hp+10
	elif s.case_id=="pull" and z.lane==1:
		z.hp_component.curr_hp=z.hp_component.death_hp+10
	elif s.case_id!="pull" and group.size()==2:
		z.global_position.x+=board.local_pitch(board.cell_at(Vector2i(z.lane,6))).x*0.7
		z.hp_component.curr_hp=z.hp_component.death_hp+10
	z.hp_component.combat_damage_resolved.connect(s._damage.bind(weakref(z)))

static func verify(s: Node) -> void:
	var program: RiftAffixProgram=s.rt._effects.program
	var uid: String=s.roles.keys()[0]
	var plant: Plant000Base=program.living(uid)
	if not s.check(is_instance_valid(plant),"actual source alive"):
		return
	if s.case_id=="death":
		program.classic.actors[uid].attack().disable_component(ComponentNormBase.E_IsEnableFactor.Character)
	for i: int in 90:
		await s.get_tree().physics_frame
		if s.enemies.has(0) and (s.enemies.has(1) if s.case_id in ["death","pull"] else s.enemies[0].size()==2):
			break
	var primary: Zombie000Base=s.enemies.get(0,[])[0].get_ref() as Zombie000Base if s.enemies.get(0,[]).size()>0 else null
	var neighbor: Zombie000Base=s.enemies.get(1,[])[0].get_ref() as Zombie000Base if s.case_id in ["death","pull"] and s.enemies.get(1,[]).size()>0 else (s.enemies[0][1].get_ref() as Zombie000Base if s.enemies.get(0,[]).size()>1 else null)
	if not s.check(is_instance_valid(primary) and is_instance_valid(neighbor) and not primary.is_death and not neighbor.is_death,"actual target fixture"):
		return
	var neighbor_id: int=neighbor.get_instance_id()
	var primary_id: int=primary.get_instance_id()
	if s.case_id=="death":
		plant.hp_component.Hp_loss_death(false)
	elif s.case_id!="pull":
		var kind: String=s.case_id
		for i: int in 450:
			await s.get_tree().physics_frame
			if program.ammo.mark_snapshot(primary_id).has(kind):
				break
		if not s.check(program.ammo.mark_snapshot(primary_id).has(kind),"actual projectile installed "+kind):
			return
		program.classic.actors[uid].attack().disable_component(ComponentNormBase.E_IsEnableFactor.Character)
		# 独立触发伤害无赏金来源；标记派生仍须归给原弹药持有者。
		var cause: CombatHitScope.DeathCause=CombatHitScope.DeathCause.FIRE if kind=="seed" else CombatHitScope.DeathCause.NORMAL
		var scope: CombatHitScope=CombatHitScope.for_cause(cause)
		scope.hit_tags=CombatHitScope.HitTag.ELECTRIC if kind=="conductor" else (CombatHitScope.HitTag.EXPLOSION if kind=="fuse" else 0)
		var receipt: Dictionary=RiftAmmoImpact.apply_reported(primary,5,BulletRegistry.AttackMode.Norm,scope,{},Callable())
		s.check(int(receipt.get("actual_loss",0))>0 and not program.ammo.mark_snapshot(primary_id).has(kind),"real trigger consumes mark once")
	for i: int in 600:
		await s.get_tree().physics_frame
		if s.damage_evidence.any(func(e: Dictionary)->bool: return int(e.id)==neighbor_id and int(e.remaining)<=int(e.death_hp)):
			break
	var secondary: bool=s.damage_evidence.any(func(e: Dictionary)->bool: return int(e.id)==neighbor_id and int(e.remaining)<=int(e.death_hp))
	s.check(secondary,"real secondary damage killed target",s.damage_evidence)
	for i: int in 30:await s.get_tree().physics_frame
	var ledger: Dictionary=program.classic.rewards.snapshot()
	var clones: int=program.classic.summons._clone_costs.size()
	var expected: int=2 if s.case_id=="death" else 1
	print("SECONDARY_REACTION_RESULT ",s.case_id," ledger=",ledger," clones=",clones," roots=",program.fire.counts.get(uid,0))
	s.check(int(ledger.kills)==expected and int(ledger.bounty)==expected*2,"exact real kill attribution, no duplicate bounty")
	if s.case_id=="death":
		s.check(program.living(uid)==null and clones==0 and int(program.fire.counts.get(uid,0))==0,"death payload does not grant live actor or main shot privileges")
	else:
		s.check(is_instance_valid(primary) and not primary.is_death and clones==1,"living source receives one breed")
	# 重复触发同一个已消费标记不能产生第二次反应，归因不能重新进入主弹生成。
	if s.case_id in ["seed","fuse","conductor"]:
		s.check(not program.ammo.mark_snapshot(primary_id).has(s.case_id),"consumed mark remains absent")
