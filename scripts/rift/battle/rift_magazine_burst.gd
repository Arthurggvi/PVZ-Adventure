## 多弹槽的真实派生载荷。复用当前主弹冻结几何、槽位倍率及单场安全队列。
extends RefCounted

const Slots = preload("res://scripts/rift/battle/rift_slot_program.gd")

## [param first] 本次原生攻击组首颗成功离手。喷涌每颗主弹、侧翼每组一次。
static func on_release(program: RiftAffixProgram,shot: Dictionary,base: Dictionary,projection: Dictionary,first: bool) -> void:
	var values: Dictionary = projection.magazine
	if not values.has("mag_spray") and (not first or not values.has("mag_side")):
		return
	var raw: Array = projection.raw
	var slot: int = int(shot.socket_index)
	if slot<0 or slot>=raw.size():
		return
	var origin: int=int(projection.origins[slot])
	if origin<0:
		return
	var others: Array[int] = RiftAffixCatalog.Magazine.filled(raw)
	others.erase(origin) # 排除真实供弹槽，而不是虚拟发射位。
	if others.is_empty():
		return
	var uid: String = str(base.uid)
	var ordinal: int = int(program.fire.counts.get(uid,0))
	if values.has("mag_spray") and origin==slot:
		var rng: RandomNumberGenerator=RiftRandom.stream(program.build.combat_seed,"mag-spray:%s:%d"%[uid,ordinal])
		for index: int in others:
			var child: Dictionary=_payload(program,shot,base,projection,index,ordinal,float(values.mag_spray))
			if child.is_empty():
				continue
			child.parameters[Bullet000NormBase.E_InitParasAttr.Direction]=Vector2.RIGHT.rotated(rng.randf_range(-PI/6.0,PI/6.0))
			child.parameters[Bullet000NormBase.E_InitParasAttr.IsActivateLane]=false
			program.emit_shot(child)
	if first and values.has("mag_side"):
		_side(program,shot,base,projection,others,ordinal)

## [param slot] 真正存在的装填身份；不复制主弹程序、首发资格或发射计数。
static func _payload(program: RiftAffixProgram,shot: Dictionary,base: Dictionary,projection: Dictionary,slot: int,ordinal: int,rate: float) -> Dictionary:
	var uid: String=str(base.uid)
	var ammo: Dictionary=preload("res://scripts/rift/battle/rift_event_payload.gd").project(program.loadouts,uid,str(projection.raw[slot]),slot,ordinal)
	if ammo.is_empty():
		return {}
	var child: Dictionary=Slots.payload(shot,ammo,base)
	child.lobbed=false # 扇面及侧翼是独立定向弹，不继承投手锁定目标。
	child.damage_mode=int(child.ammo_damage_mode) if bool(child.explicit_armor_mode) else BulletRegistry.AttackMode.Norm
	child.parameters.erase(Bullet000NormBase.E_InitParasAttr.EnemyGloPos)
	RiftShotGeometry.clear_route(child)
	Slots.scale(child,rate*Slots.rate(RiftAffixCatalog.effect_map(ammo.affixes),slot,projection,slot))
	return child

## 两路从真实弹口进入相邻攻击行；边行只有一条合法方向，不重复使用同一弹槽。
static func _side(program: RiftAffixProgram,shot: Dictionary,base: Dictionary,projection: Dictionary,others: Array[int],ordinal: int) -> void:
	var plant: Plant000Base=program.living(str(base.uid))
	if plant==null:
		return
	var rng: RandomNumberGenerator=RiftRandom.stream(program.build.combat_seed,"mag-side:%s:%d"%[str(base.uid),ordinal])
	var manager: ZombieManager=program.game.zombie_manager
	var lanes: Array[int]=[]
	for lane: int in [plant.lane-1,plant.lane+1]:
		if manager.is_lane_open(lane):
			lanes.append(lane)
	if lanes.size()==2 and rng.randi_range(0,1)==1:
		lanes.reverse()
	var origin_lane: int=int(shot.parameters.get(Bullet000NormBase.E_InitParasAttr.BulletLane,plant.lane))
	if origin_lane<0 or origin_lane>=manager.all_zombie_rows.size():
		origin_lane=plant.lane
	var source_y: float=manager.all_zombie_rows[origin_lane].zombie_create_position.global_position.y
	for lane: int in lanes:
		if others.is_empty():
			break
		var index: int=others.pop_at(rng.randi_range(0,others.size()-1))
		var child: Dictionary=_payload(program,shot,base,projection,index,ordinal,1.0)
		if child.is_empty():
			continue
		child.parameters[Bullet000NormBase.E_InitParasAttr.Direction]=Vector2.RIGHT
		child.parameters[Bullet000NormBase.E_InitParasAttr.BulletLane]=lane
		child.parameters[Bullet000NormBase.E_InitParasAttr.IsActivateLane]=true
		child["lane_shift"]=manager.all_zombie_rows[lane].zombie_create_position.global_position.y-source_y+float(shot.get("lane_shift",0.0))
		program.emit_shot(child)

## 殉爆使用真实死亡地点及每个实装槽的基础弹药数值，不额外发射或引发主弹词条。
static func death(program: RiftAffixProgram,plant: Plant000Base,uid: String,equipped: Array[Dictionary],factor: float) -> void:
	if factor<=0.0 or equipped.is_empty():
		return
	var cell: PlantCell=plant.plant_cell
	var extent: Vector2=program.game.board.local_pitch(cell)*3.0
	var center: Vector2=cell.get_global_rect().get_center()
	var base_records: Array=program.records(uid)
	for ammo: Dictionary in equipped:
		program.submit({"ammo_event":"blast","point":center,"extent":extent,"lane":plant.lane,"rows":3,"damage":maxi(1,roundi(float(ammo.damage)*factor)),"statuses":31,"excluded":[],"contact":null,"cause":CombatHitScope.DeathCause.NORMAL,"heavy":str(ammo.get("skin",""))=="cob_cannon","attribution":RiftAmmoImpact.freeze_source(uid,str(ammo.uid),weakref(plant),RiftClassicAffixRules.impact(RiftAffixCatalog.effect_map(base_records+ammo.affixes)))})
