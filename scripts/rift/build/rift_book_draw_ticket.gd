## Frozen weighted book draw. Version controls the algorithm, not the mutable content catalogue.
extends RefCounted

const FORMAT: int=1
const MAX_IDENTITIES: int=2048

## Replaying an already-paid draw must not consult the currently available book pool.
static func replay(seed_value: int,scope: String,raw: Variant)->Dictionary:
	if not valid(raw):
		return {}
	return draw(seed_value,scope,raw)

## Compiled pools already satisfy this structural contract; normal drops need no second validation.
static func draw(seed_value: int,scope: String,ticket: Dictionary)->Dictionary:
	var rng: RandomNumberGenerator=RiftRandom.stream(seed_value,"book:"+scope)
	var tier: int=RiftRandom.weighted_index(ticket.weights,rng)
	if tier<0:
		return {}
	var item: Dictionary=_pick(ticket.buckets[tier],rng)
	var grade: Dictionary=_pick(item.qualities,rng)
	return {"id":item.id,"quality":int(grade.quality)}

static func valid(raw: Variant)->bool:
	if not raw is Dictionary or raw.size()!=3 or raw.get("format")!=FORMAT or not raw.get("weights") is Array or not raw.get("buckets") is Array:
		return false
	if not RiftRandom.valid_weights(raw.weights,4) or raw.buckets.size()!=4:
		return false
	for tier: int in 4:
		var bucket: Variant=raw.buckets[tier]
		if not bucket is Array or bucket.size()>MAX_IDENTITIES or (bucket.is_empty() and int(raw.weights[tier])>0):
			return false
		var previous: String=""
		for item: Variant in bucket:
			if not item is Dictionary or item.size()!=3 or not item.get("id") is String or item.id.is_empty() or item.id.length()>1024 or item.id<=previous or not RiftRandom.valid_weight(item.get("weight")) or int(item.weight)<=0:
				return false
			previous=item.id
			if not item.get("qualities") is Array or item.qualities.is_empty() or item.qualities.size()>4:
				return false
			var prior: int=-1
			for grade: Variant in item.qualities:
				if not grade is Dictionary or grade.size()!=2 or not PlantCardInstance.is_nonnegative_integer(grade.get("quality")) or int(grade.quality)<=prior or int(grade.quality)>3 or not RiftRandom.valid_weight(grade.get("weight")) or int(grade.weight)<=0:
					return false
				prior=int(grade.quality)
	return true

## 将 JSON 数值恢复为编译器输出类型，便于完整权重证明的精确比较。
static func canonical(raw: Variant)->Dictionary:
	if not valid(raw):
		return {}
	var weights: Array[int]=[]
	weights.assign(raw.weights)
	var buckets: Array=[[],[],[],[]]
	for tier: int in 4:
		for item: Dictionary in raw.buckets[tier]:
			var grades: Array=[]
			for grade: Dictionary in item.qualities:
				grades.append({"quality":int(grade.quality),"weight":int(grade.weight)})
			buckets[tier].append({"id":str(item.id),"weight":int(item.weight),"qualities":grades})
	return {"format":FORMAT,"weights":weights,"buckets":buckets}

static func _pick(choices: Array,rng: RandomNumberGenerator)->Dictionary:
	var values: Array[int]=[]
	for item: Dictionary in choices:
		values.append(int(item.weight))
	return choices[RiftRandom.weighted_index(values,rng)]
