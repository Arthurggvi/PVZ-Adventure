## One immutable deterministic event table per cinematic. Keep original RNG
## order so every arc, spark, ribbon and debris sample remains identical.
extends RefCounted
var ribbons:Array[PackedFloat32Array]=[]
var events:Array[PackedFloat32Array]=[]
var debris:Array[PackedFloat32Array]=[]
# Bins contain only potentially alive original IDs, in their original draw order.
const BIN_SECONDS:float=.125
const BIN_COUNT:int=176
var ribbon_bins:Array[PackedInt32Array]=[]
var event_bins:Array[PackedInt32Array]=[]
var surface_bins:Array[PackedInt32Array]=[]
var ribbon_width_random:PackedFloat64Array=PackedFloat64Array()
func _init()->void:
	var rng:=RandomNumberGenerator.new();rng.seed=290711
	for i:int in 535:
		ribbons.append(PackedFloat32Array([rng.randf_range(.65,17.8),rng.randf_range(.14,.72),rng.randf_range(-PI,PI),rng.randf_range(.12,.88),rng.randf_range(.018,.12),rng.randf_range(-1.3,1.3),rng.randf_range(.4,1.4)]))
	for i:int in 960:
		events.append(PackedFloat32Array([rng.randf_range(.25,14.48),rng.randf_range(.075,.30),rng.randf(),rng.randf_range(.45,1.4),rng.randf_range(-PI,PI)]))
	for i:int in 155:
		debris.append(PackedFloat32Array([rng.randf_range(0,.25),rng.randf_range(-1,1),rng.randf_range(270,1650),rng.randf_range(130,800),rng.randf_range(.5,2.3),rng.randf_range(2,8)]))
	_index(ribbons,ribbon_bins,1.,1.,ribbons.size())
	_index(events,event_bins,1.,1.,events.size())
	_index(events,surface_bins,1.24,1.65,250)
	# Each original ribbon already reseeded independently before its 12 width samples.
	ribbon_width_random.resize(ribbons.size()*12)
	for i:int in ribbons.size():
		rng.seed=1783+i*379
		for j:int in 12:ribbon_width_random[i*12+j]=rng.randf_range(.6,1.25)

func _index(data:Array[PackedFloat32Array],bins:Array[PackedInt32Array],birth_scale:float,life_scale:float,count:int)->void:
	bins.resize(BIN_COUNT)
	for bin:int in BIN_COUNT:bins[bin]=PackedInt32Array()
	for id:int in count:
		var row:PackedFloat32Array=data[id]
		var first:int=clampi(floori(float(row[0])*birth_scale/BIN_SECONDS),0,BIN_COUNT-1)
		var last:int=clampi(floori((float(row[0])*birth_scale+float(row[1])*life_scale)/BIN_SECONDS),0,BIN_COUNT-1)
		for bin:int in range(first,last+1):
			var ids:PackedInt32Array=bins[bin]
			ids.append(id);bins[bin]=ids

## Candidate filtering only; the original continuous time test still runs per ID.
func candidates(bins:Array[PackedInt32Array],time:float)->PackedInt32Array:
	var bin:int=floori(time/BIN_SECONDS)
	return bins[bin] if bin>=0 and bin<BIN_COUNT else PackedInt32Array()
