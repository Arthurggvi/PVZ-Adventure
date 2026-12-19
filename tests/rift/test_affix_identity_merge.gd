## 统一有效附魔的对抗回归：真实库存、刻印、换装、读档、临时单位和发射投影。
extends Node

const Fixture=preload("res://tests/rift/event_rework_fixture.gd")
var passed: int=0
var failed: int=0

func _ready() -> void:
	_run.call_deferred()

func check(ok: bool,label: String) -> bool:
	if ok:
		passed+=1
	else:
		failed+=1
	print("IDENTITY ","PASS " if ok else "FAIL ",label)
	return ok

func _books(ids: Array,quality: int=0) -> Array:
	var result: Array=[]
	for id: String in ids:
		result.append({"id":id,"quality":quality})
	return result

func _compound(ids: Array) -> String:
	return RiftEventComposite.identity(_books(ids))

func _resolve(catalog: RiftAffixCatalog,ids: Array) -> Array:
	var result: Variant=catalog.resolve(_books(ids),"projectile")
	return result if result is Array else []

func _valid(catalog: RiftAffixCatalog,records: Array) -> bool:
	var ids: Array=[]
	for entry: Dictionary in records:
		ids.append({"id":entry.id,"quality":entry.quality})
	return catalog.resolve(ids,"projectile")!=null

func _run() -> void:
	var catalog: RiftBuildCatalog=load("res://resources/rift/build/prototype_catalog.tres")
	if not check(catalog!=null and catalog.is_valid(),"production catalog"):
		get_tree().quit(1); return
	var books: RiftAffixCatalog=catalog.affix_catalog
	var compound: String=_compound(["classic_heavy","freeze_hit","classic_crit"])
	var overlapping: String=_compound(["classic_heavy","haunt","classic_twin"])
	var separate: String=_compound(["return","detour","blink"])
	var own: Array=_resolve(books,[compound])
	var ordinary: Array=_resolve(books,["classic_heavy"])
	var overlap: Array=_resolve(books,[overlapping])
	var independent: Array=_resolve(books,[separate])
	if not check(own.size()==1 and ordinary.size()==1 and overlap.size()==1 and independent.size()==1,"legal fixture compounds"):
		get_tree().quit(1); return
	for pair: Array in [[own,ordinary],[ordinary,own],[own,overlap],[overlap,own]]:
		var merged: Array=RiftAffixCatalog.merge_effective(pair[0],pair[1])
		check(merged==pair[0] and _valid(books,merged),"whole receiver book retained for overlapping member")
	var merged: Array=RiftAffixCatalog.merge_effective(own,independent)
	check(merged.size()==2 and _valid(books,merged),"nonoverlapping compounds coexist")
	var high: Array=books.resolve(_books(["classic_heavy"],3),"projectile")
	merged=RiftAffixCatalog.merge_effective(ordinary,high)
	check(merged.size()==1 and int(merged[0].quality)==3 and _valid(books,merged),"same ordinary book upgrades without stacking")
	check(RiftAffixCatalog.merge_effective(high,ordinary)==high,"lower quality cannot downgrade")
	check(RiftAffixCatalog.merge_effective(own,high)==own,"higher member mark cannot split existing composite")
	check(books.resolve(_books([compound,"classic_heavy"]),"projectile")==null and books.resolve(_books(["classic_heavy",compound]),"projectile")==null,"permanent catalog uses identical member identities")
	_equipment(catalog,compound,overlapping)
	print("AFFIX_IDENTITY_RESULT passed=",passed," failed=",failed)
	get_tree().quit(int(failed>0))

func _equipment(catalog: RiftBuildCatalog,compound: String,overlap: String) -> void:
	var build:=RiftBuildState.new(catalog,false,13)
	build.capacity_limit=50
	var base: String=Fixture.card(build,"base","pea",["magazine_discount"],4)
	var cannon: String=Fixture.card(build,"projectile","cob_cannon",[compound])
	var plain: String=Fixture.card(build,"projectile","cob_cannon")
	if not check(not base.is_empty() and not cannon.is_empty() and not plain.is_empty(),"real cards granted"):
		return
	check(build.inventory.apply_event_mods(base,{"socket_affixes":{"0":{"id":"classic_heavy","quality":3},"1":{"id":overlap,"quality":0}}}),"real slot marks")
	check(build.try_equip(base,0,cannon),"equip conflicting composite")
	var loadouts:=RiftBattleLoadouts.new(build)
	var payload: Dictionary=loadouts.projectile_at(base,0,cannon)
	var records: Array=loadouts.records_at(base,0,cannon)
	check(records==payload.affixes and records.size()==1 and _valid(catalog.affix_catalog,records),"one effective recipe for shot and slot")
	check(is_equal_approx(RiftAffixCatalog.multiply_effect(records,"damage_multiplier"),1.4) and build.inventory.socket_capacity(base,0,cannon)==11,"conflicting mark cannot duplicate damage or capacity")
	var params: Dictionary={Bullet000NormBase.E_InitParasAttr.DamageMultiplier:1.0}
	var shot: Dictionary=RiftShotEmitter.capture(params,payload,80.0,loadouts.snapshot(base))
	check(is_equal_approx(float(shot.regular_factor),1.4),"actual cannon capture uses merged factor")
	var clone: String=loadouts.create_temporary(base,"clone",0.5)
	var cloned_ammo: String=loadouts.sockets(clone)[0]
	check(not clone.is_empty() and cloned_ammo!=cannon and loadouts.records_at(clone,0,cloned_ammo)==records,"temporary clone inherits same member rule")
	check(loadouts.cost(clone)==loadouts.cost(base),"temporary capacity freezes actual recipe cost")
	check(build.try_equip(base,1,cannon) and build.sockets(base)[0].is_empty(),"moving ammunition preserves unique ownership")
	check(loadouts.projectile_at(base,1,cannon).affixes==records and build.inventory.socket_capacity(base,1,cannon)==11,"overlapping composite mark suppressed in new slot")
	check(build.try_equip(base,0,plain),"empty marked slot accepts another ammo")
	var plain_payload: Dictionary=loadouts.projectile_at(base,0,plain)
	check(plain_payload.affixes.size()==1 and is_equal_approx(RiftAffixCatalog.multiply_effect(plain_payload.affixes,"damage_multiplier"),2.25) and build.inventory.socket_capacity(base,0,plain)==11,"dormant mark activates on compatible ammo")
	check(build.inventory.card(cannon).affixes==_books([compound]) and build.inventory.card(plain).affixes.is_empty(),"permanent books unchanged")
	var decoded: RiftBuildState=RiftBuildCodec.decode(catalog,JSON.parse_string(JSON.stringify(build.to_dict())))
	if check(decoded!=null,"real build roundtrip with retained marks"):
		var restored:=RiftBattleLoadouts.new(decoded)
		check(decoded.inventory.socket_capacity(base,0,plain)==11 and decoded.inventory.socket_capacity(base,1,cannon)==11 and restored.records_at(base,1,cannon)==records,"reloaded cost and effective records agree")
