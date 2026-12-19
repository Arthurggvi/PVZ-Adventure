## 纯值发射几何契约：跨基座复制独立组合射程、明确防具模式、清除过期上下文。
extends Node
var passed: int=0
var failed: int=0

func _ready() -> void:
	_run.call_deferred()

func check(ok: bool,label: String) -> void:
	if ok:passed+=1
	else:failed+=1
	print("ROUTE_CONTRACT ","PASS " if ok else "FAIL ",label)

func _ammo(catalog: RiftBuildCatalog,id: String) -> Dictionary:
	var result: Dictionary=catalog.projectiles[id].duplicate(true)
	result.affixes=[]
	result.uid=id
	return result

func _run() -> void:
	var catalog: RiftBuildCatalog=load("res://resources/rift/build/prototype_catalog.tres")
	var old_base: Dictionary=catalog.bases.fume.duplicate(true)
	old_base.uid="donor"
	var new_base: Dictionary=catalog.bases.bloomerang.duplicate(true)
	new_base.uid="receiver"
	var params: Dictionary={Bullet000NormBase.E_InitParasAttr.Position:Vector2(200,200),Bullet000NormBase.E_InitParasAttr.Direction:Vector2.RIGHT,Bullet000NormBase.E_InitParasAttr.EnemyGloPos:Vector2(500,200)}
	var old: Dictionary=RiftShotEmitter.capture(params,_ammo(catalog,"cob_cannon"),80.0,old_base)
	var release: Dictionary=RiftShotEmitter.capture(params,_ammo(catalog,"spore"),80.0,new_base)
	RiftShotGeometry.project(release,{"return_distance":600.0})
	old.program={"bounce_legs":4,"swarm_count":4,"slot_trigger":0.6}
	old.spent={"hit":true}
	old.factor=2.0
	var copy: Dictionary=RiftAffixFireCopies.at_release(old,release)
	check(release.return_distance==200.0 and copy.return_distance==600.0 and copy.range_px==0.0,"current raw return span not clipped by last short ammo")
	check(copy.damage==400 and copy.skin=="cob_cannon" and copy.damage_mode==BulletRegistry.AttackMode.Penetration,"copied cannon preserves explicit armor mode")
	check(copy.factor==old.regular_factor and not copy.has("program") and not copy.has("spent") and copy.source==RiftShotEmitter.Source.AFFIX,"no root damage or generation privilege restored")
	var reversed: Dictionary=RiftAffixFireCopies.at_release(release,old)
	check(not reversed.has("return_span") and not reversed.has("return_distance") and reversed.range_px==200.0,"no stale returning route on linear receiver")
	var ordinary: Dictionary=RiftShotEmitter.capture(params,_ammo(catalog,"pea"),80.0,new_base)
	var to_fume: Dictionary=RiftAffixFireCopies.at_release(ordinary,old)
	check(to_fume.damage_mode==int(old_base.armor_mode) and to_fume.range_px==280.0,"receiver armor mode and range are authoritative")
	var lob_base: Dictionary=catalog.bases.lob_probe.duplicate(true)
	lob_base.uid="lob"
	var lob: Dictionary=RiftShotEmitter.capture(params,_ammo(catalog,"pea"),80.0,lob_base)
	lob.aim_world=Vector2(510,220)
	var replay: Dictionary=RiftAffixShot.replay(lob)
	var copied_lob: Dictionary=RiftAffixFireCopies.at_release(old,lob)
	check(replay.lobbed and copied_lob.lobbed and copied_lob.parameters[Bullet000NormBase.E_InitParasAttr.EnemyGloPos]==Vector2(510,220),"lobbed replay and copy preserve actual frozen landing")
	check(not copied_lob.has("track_target") and not copied_lob.has("return_span"),"lob does not inherit stale trajectory")
	var secondary: Dictionary=RiftAmmoImpact.secondary_source(old)
	check(secondary.size()==5 and secondary.impact_kind=="secondary" and not secondary.has("program") and not secondary.has("effects") and not secondary.has("parameters"),"secondary receipt has only passive attribution")
	print("ROUTE_CONTRACT_RESULT passed=",passed," failed=",failed)
	get_tree().quit(int(failed>0))
