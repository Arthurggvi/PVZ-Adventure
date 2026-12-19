## 核对正式价格、升级事务、30天养成目标；只使用隔离的内存档案。
extends Node

const START := 1796140800
const DAY := 86400
var checks: int = 0
var failures: int = 0
var now: int = START
var save_ok: bool = true

func _ready() -> void:
	_run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("ECONOMY_FAIL ", label)

func _run() -> void:
	if not OS.get_user_data_dir().contains("ladder-economy-test"):
		get_tree().quit(2)
		return
	var costs: Array[int] = []
	for rank: int in range(7):
		costs.append(CharacterSkillRoster.crystal_cost(rank))
	check(costs == [2,4,8,16,32,64,128], "doubling costs")
	check(CharacterSkillRoster.crystal_cost(-1)==0 and CharacterSkillRoster.crystal_cost(7)==0, "rank boundary")
	var wallet := GlobalGameState.new()
	var state: AdventureState = wallet.adventure_state
	var inventory := AdventureInventoryService.new(state)
	var equipment := PlayerEquipmentService.new(state.equipment)
	var repo := LadderRepository.new(wallet,inventory,func():return true,func():return save_ok,func():return now,func():return now)
	var research := CharacterSkillResearch.new(state,inventory,func():return true,func():return save_ok)
	var role_count: int = 0
	var upgrades: int = 0
	for role: StringName in CharacterSkillRoster.CHARACTERS:
		var crystal: String = CharacterSkillRoster.crystal_id(role)
		if crystal.is_empty():
			check(LadderShopCatalog.product(role).is_empty(), "no crystal for fixed/victory role")
			continue
		role_count += 1
		var granted: String = equipment.grant(role)
		check(not granted.is_empty(), "role ownership "+str(role))
		wallet.ladder_checkpoint = LadderCheckpoint.empty()
		wallet.ladder_checkpoint.points = 6340
		var before: int = inventory.get_item_count(crystal)
		check(LadderShopCatalog.product(role).price==5, "crystal quote")
		check(repo.exchange(role,999) and repo.exchange(role,269), "full exchange in bounded batches")
		check(int(repo.view().points)==0 and inventory.get_item_count(crystal)==before+1268, "full exchange exact")
		var consumed: int = 0
		for spec: Dictionary in CharacterSkillRoster.skills_for(role):
			for i: int in range(research.rank_for(spec),7):
				var offer: Dictionary = research.quote(role,spec.id)
				check(offer.get("ready",false) and int(offer.get("cost",-1))==costs[i], "authoritative quote "+str(spec.id)+" "+str(i))
				var old: int = inventory.get_item_count(crystal)
				var receipt := research.purchase(role,spec.id,i)
				var actual: int = old - inventory.get_item_count(crystal)
				check(receipt.get("ok",false) and int(receipt.get("rank",0))==i+1 and actual==costs[i], "actual purchase "+str(spec.id))
				consumed += actual
				upgrades += 1
			check(not research.quote(role,spec.id).ready and research.quote(role,spec.id).cost==0, "max skill no further debit")
		check(consumed==1268 and inventory.get_item_count(crystal)==before, "graduation exact "+str(role))
	check(role_count==9 and upgrades==306,"all nine characters")
	# Actual supplementary exchange and failure rollback.
	wallet.ladder_checkpoint=LadderCheckpoint.empty()
	wallet.ladder_checkpoint.points=75
	var coins: int=wallet.coin_value
	var pots: int=inventory.get_item_count("seedling_pot")
	check(repo.exchange_offer(&"seedling_pot",1) and int(repo.view().points)==50 and inventory.get_item_count("seedling_pot")==pots+1, "pot 25")
	save_ok=false
	check(not repo.exchange_offer(&"coin_bundle",1) and int(repo.view().points)==50 and wallet.coin_value==coins, "failed coin save rolls back")
	save_ok=true
	check(repo.exchange_offer(&"coin_bundle",1) and int(repo.view().points)==0 and wallet.coin_value==coins+5000, "coin 50")
	# Run the actual ladder settlement rules for 90 attempts, 56 successes and 34 failures.
	var progress:=LadderCheckpoint.empty()
	var wins: int=0
	for attempt_no: int in range(90):
		now=START+DAY*(attempt_no/3)
		var win: bool=((attempt_no+1)*56/90)>(attempt_no*56/90)
		var floor: int=int(progress.highest)+1
		var attempt:=LadderAttemptRules.begin(progress,LadderFloorCatalog.floor_at(floor),now)
		if attempt.is_empty():
			check(false,"schedule begin");break
		var receipt:=LadderAttemptRules.settle(progress,str(attempt.id),"victory" if win else "breach",100000,1000 if win else 500,now)
		if receipt.is_empty():
			check(false,"schedule settle");break
		wins+=int(win)
	check(wins==56 and progress.points==6388 and progress.points>=6340,"30 days modeled 56/90")
	print("ECONOMY_RESULT ",JSON.stringify({"checks":checks,"failed":failures,"roles":role_count,"upgrades":upgrades,"graduation_crystals":1268,"graduation_points":6340,"model_30day_points":progress.points,"wins":wins}))
	get_tree().quit(0 if failures==0 else 1)
