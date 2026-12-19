## 固定种子三至五书、复合魔典与继承属性对抗。仅纯数据，不改玩法。
extends Node

var failed: int=0
var tested: int=0
var legal: int=0
var merged_count: int=0
var compound_count: int=0
var rng:=RandomNumberGenerator.new()

func _ready() -> void:
	_run.call_deferred()

func check(ok: bool,label: String,detail: Variant=null) -> void:
	if ok:
		return
	failed+=1
	if failed<=20:
		print("FUZZ FAIL ",label," ",detail)

func _raw(records: Array) -> Array:
	var result: Array=[]
	for record: Dictionary in records:
		result.append({"id":record.id,"quality":record.quality})
	return result

func _permute(records: Array) -> Array:
	var result: Array=records.duplicate()
	for index: int in range(result.size()-1,0,-1):
		var other: int=rng.randi_range(0,index)
		var current: Dictionary=result[index]
		result[index]=result[other]
		result[other]=current
	return result

func _records(catalog: RiftAffixCatalog,ids: Array,count: int) -> Array:
	var result: Array=[]
	for i: int in count:
		var id: String=ids[rng.randi_range(0,ids.size()-1)]
		result.append({"id":id,"quality":rng.randi_range(0,catalog.quality_count(id)-1)})
	return result

func _run() -> void:
	rng.seed=20261209
	var build: RiftBuildCatalog=load("res://resources/rift/build/prototype_catalog.tres")
	var catalog: RiftAffixCatalog=build.affix_catalog
	var books: Array[String]=catalog.player_book_ids()
	var pools: Dictionary={"base":[],"projectile":[]}
	for id: String in books:
		for target: String in pools:
			if target in catalog.definitions[id].targets:
				pools[target].append(id)
	for i: int in 18000:
		var kind: String="base" if i%2==0 else "projectile"
		var slots: int=rng.randi_range(0,4) if kind=="base" else 0
		var strategy: String=RiftFireStrategy.IDS[rng.randi_range(0,2)]
		var records: Array=_records(catalog,pools[kind],3+i%3)
		var a: Variant=catalog.resolve(records,kind,slots,strategy)
		var b: Variant=catalog.resolve(_permute(records),kind,slots,strategy)
		tested+=1
		check((a==null)==(b==null),"order-dependent validation",[kind,slots,strategy,records])
		if a!=null and b!=null:
			legal+=1
			check(RiftAffixCatalog.effect_map(a)==RiftAffixCatalog.effect_map(b),"order-dependent effects",records)
			check(RiftAffixCatalog.capacity_for(a,10)==RiftAffixCatalog.capacity_for(b,10),"order-dependent capacity",records)
		# 复合书保留原子性；任意重叠必须经同一目录复核。
		if i%3!=0:
			continue
		var parts: Array=_records(catalog,pools[kind],3+int(i/3)%3)
		if RiftEventComposite.compose(catalog,parts).is_empty():
			continue
		var id: String=RiftEventComposite.identity(parts)
		var original: Variant=catalog.resolve([{"id":id,"quality":0}],kind,slots,strategy)
		if original==null:
			continue
		compound_count+=1
		var donor: Array=parts.duplicate()
		donor.append_array(_records(catalog,pools[kind],2))
		# 每次只合并独立合法书，测试不同外部顺序和高品质。
		for record: Dictionary in donor:
			var incoming: Variant=catalog.resolve([record],kind,slots,strategy)
			if incoming==null:
				continue
			var result: Array=RiftAffixCatalog.merge_effective(original,incoming) if kind=="projectile" else RiftClassicFormation.inherit_base(catalog,original,incoming,slots,strategy)
			merged_count+=1
			check(catalog.resolve(_raw(result),kind,slots,strategy)!=null,"merged effective recipe invalid",_raw(result))
			check(result.any(func(item: Dictionary)->bool: return item.id==id),"receiver compound lost",_raw(result))
	print("EXPANDED_FUZZ_RESULT tested=",tested," legal=",legal," compound=",compound_count," merges=",merged_count," failures=",failed)
	get_tree().quit(int(failed>0))
