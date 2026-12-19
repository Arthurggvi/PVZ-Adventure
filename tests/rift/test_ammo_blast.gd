## 新弹药目录、固定品质与几何契约回归；不依赖正式玩家存档。
extends Node

const Blast = preload("res://scripts/rift/battle/rift_ammo_blast.gd")
var passed: int = 0
var failed: int = 0

func _ready() -> void:
	_run.call_deferred()

func check(ok: bool,label: String) -> void:
	if ok:
		passed+=1
		print("BLAST PASS ",label)
	else:
		failed+=1
		printerr("BLAST FAIL ",label)

func _run() -> void:
	var catalog: RiftBuildCatalog=load("res://resources/rift/build/prototype_catalog.tres")
	if catalog==null or not catalog.is_valid():
		check(false,"formal catalog valid")
		_finish()
		return
	check(catalog.projectiles.size()==20,"20 ammo species")
	var explosive: Dictionary=catalog.projectiles.explosive
	var cannon: Dictionary=catalog.projectiles.cob_cannon
	var e: Dictionary=RiftAmmoRules.find(explosive.effects,"blast")
	var c: Dictionary=RiftAmmoRules.find(cannon.effects,"blast")
	check(explosive.capacity==5 and explosive.damage==20 and e.damage==180 and e.width==2 and e.rows==1 and e.primary==0,"explosive 20+180, 2x1")
	check(cannon.capacity==10 and cannon.damage==400 and c.damage==400 and c.width==3 and c.rows==3 and c.primary==1,"cannon 400 once, 3x3")
	check(Blast.extent_for(Vector2(80,65),e)==Vector2(160,65) and Blast.extent_for(Vector2(80,65),c)==Vector2(240,195),"non-square board pitches")
	var payload: Dictionary = cannon.duplicate(true)
	payload.affixes=[]
	var shot: Dictionary = RiftShotEmitter.capture({},payload,80.0,catalog.bases.pea)
	shot.scale=0.65
	check(RiftAmmoRules.flight_scale(shot)==1.0,"cannon derived projectile cannot shrink")
	var ordinary: Dictionary=explosive.duplicate(true)
	ordinary.affixes=[]
	var ordinary_shot: Dictionary=RiftShotEmitter.capture({},ordinary,80.0,catalog.bases.pea)
	ordinary_shot.scale=0.65
	check(is_equal_approx(RiftAmmoRules.flight_scale(ordinary_shot),0.65),"ordinary derived scale unchanged")
	var profile: RiftLootProfile=catalog.loot.duplicate(true)
	profile.rarity_weights=[0,0,0,1]
	profile.affix_weights=[1,1,1,1,1,1]
	var pool: RiftCardRollPool=RiftCardRollPool.compile(catalog,profile,[{"kind":"projectile","definition":"cob_cannon"}])
	check(pool!=null,"legendary roll pool")
	if pool!=null:
		var limits: Dictionary={}
		var legal: bool=true
		for i: int in 180:
			var record: Dictionary=pool.roll(i,"cannon")
			legal=legal and record.get("score",-1)==100 and not RiftCardRecord.resolve(catalog,"P1",record,false).is_empty()
			limits[int(record.get("affix_limit",-1))]=true
		check(legal and limits.size()==6,"180 draws: fixed score and all six affix capacities")
		var record: Dictionary=pool.roll(0,"cannon")
		record.score=99
		check(RiftCardRecord.resolve(catalog,"P1",record,false).is_empty(),"tampered score rejected")
	profile.rarity_weights=[0,1,0,0]
	check(RiftCardRollPool.compile(catalog,profile,[{"kind":"projectile","definition":"cob_cannon"}])==null,"cannon cannot enter rare pool")
	check(RiftRarity.instance_score(explosive,0,0)==44 and RiftRarity.instance_score(explosive,0,5)==94,"explosive normal rarity curve")
	check(RiftCardFacts.ammo(explosive).contains("180") and RiftCardFacts.ammo(cannon).contains("400") and not RiftCardFacts.ammo(cannon).contains("基础伤害"),"accurate card descriptions")
	check(RiftAssemblyMechanics.rows("projectile",explosive).size()==1 and RiftAssemblyMechanics.rows("projectile",cannon).size()==1,"structured card blast rows")
	_finish()

func _finish() -> void:
	print("RIFT_BLAST_RESULT passed=",passed," failed=",failed)
	get_tree().quit(int(failed>0))
