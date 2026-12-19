## Deterministic, visual-only city population. One batch per spatial chunk,
## no per-person scene tree, physics body, process loop or navigation.
extends RefCounted
const Life := preload("res://scripts/adventure/midnight_city/living_city_layout.gd")
var _ped: ShaderMaterial
var _glass: ShaderMaterial
var _tread: ShaderMaterial
var _rider: ShaderMaterial
var _train: ShaderMaterial
var _world: Node
var _meshes: Dictionary
var _batches: Array[MultiMeshInstance3D]=[]
var _clock: float=0.0
var _population: int=0
var _escalator_count: int=0
func configure(world: Node,meshes: Dictionary,ped: ShaderMaterial,glass: ShaderMaterial,tread: ShaderMaterial,train: ShaderMaterial) -> void:
	_world=world
	_meshes=meshes
	_ped=ped
	_glass=glass
	_tread=tread
	_rider=ped.duplicate() as ShaderMaterial
	_rider.set_shader_parameter("escalator_mode",true)
	_train=train
func _v3(a: Array) -> Vector3:
	return Vector3(float(a[0]),float(a[1]),float(a[2]))
func _batch(parent: Node3D,name: String,mesh: Mesh,material: ShaderMaterial,n: int) -> MultiMeshInstance3D:
	var mm:=MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.use_custom_data=true
	mm.mesh=mesh
	mm.instance_count=n
	var batch:=MultiMeshInstance3D.new()
	batch.name=name
	batch.multimesh=mm
	batch.material_override=material
	batch.layers=2
	batch.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(batch)
	_batches.append(batch)
	return batch
func build_population(part: Node3D) -> void:
	var chunks: Dictionary={}
	for group: Dictionary in Life.GROUPS:
		var center: Array=group["center"]
		var chunk:=floori((float(center[0])+900.0)/180.0)
		if not chunks.has(chunk):
			chunks[chunk]=[]
		chunks[chunk].append_array(group["people"])
	for chunk: Variant in chunks:
		var people: Array=chunks[chunk]
		var batch:=_batch(part,"CityResidents_%d"%int(chunk),_meshes["living_pedestrian"],_ped,people.size())
		var mm:=batch.multimesh
		var box:=AABB()
		var first:=true
		for i: int in range(people.size()):
			var q: Dictionary=people[i]
			var p:=_v3(q["p"])
			var speed:=float(q["speed"])
			var path:=absf(float(q["end"])-float(q["start"])) if absf(speed)>.03 else 0.0
			if path>.001:
				p.x=float(q["start"])
			var size:=float(q["scale"])
			mm.set_instance_transform(i,Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*size),p))
			mm.set_instance_custom_data(i,Color(float(q["phase"]),clampf(path/64.0,0,1),.5+speed/5.0,float(q["style"])/5.0))
			var bounds:=AABB(p-Vector3(.6,.1,.6),Vector3(path+1.2,2.2,1.2))
			box=bounds if first else box.merge(bounds)
			first=false
		mm.custom_aabb=box
		batch.custom_aabb=box
		batch.set_meta("life_path_bounds",box)
		_population+=people.size()
func build_escalators(part: Node3D,frame_material: ShaderMaterial) -> void:
	for entry: Dictionary in Life.ESCALATORS:
		var p:=_v3(entry["p"])
		var sc:=_v3(entry["s"])
		var structure: MeshInstance3D=_world._spawn("living_escalator",part,p,sc,frame_material,2)
		structure.name="PublicEscalator_%d"%int(entry["owner"])
		# GPU tread movement is local to the actual podium scale.
		var batch:=_batch(part,"MovingTreads_%d"%int(entry["owner"]),_meshes["living_escalator_tread"],_tread,48)
		var mm:=batch.multimesh
		for i: int in range(48):
			var lane:=i/24
			var x: float=-2.0 if lane==0 else 2.0
			mm.set_instance_transform(i,Transform3D(Basis.IDENTITY.scaled(sc),p+Vector3(x*sc.x,0,0)))
			mm.set_instance_custom_data(i,Color(float(i%24)/24.0,float(lane),0,1))
		var box:=AABB(p+Vector3(-3.0,0,-5.0)*sc,Vector3(6.0,13.0,15.0)*sc)
		mm.custom_aabb=box
		batch.custom_aabb=box
		batch.set_meta("life_path_bounds",box)
		var riders:=_batch(part,"EscalatorRiders_%d"%int(entry["owner"]),_meshes["living_pedestrian"],_rider,6)
		var rm:=riders.multimesh
		for i: int in range(6):
			var lane:=i/3
			var x: float=-2.0 if lane==0 else 2.0
			rm.set_instance_transform(i,Transform3D(Basis.IDENTITY.scaled(sc),p+Vector3(x*sc.x,0,0)))
			rm.set_instance_custom_data(i,Color(float(i%3)/3.0+.08,float(lane),.5,float((i+int(entry["owner"]))%5)/5.0))
		var rider_box:=box.grow(1.8)
		rm.custom_aabb=rider_box
		riders.custom_aabb=rider_box
		riders.set_meta("life_path_bounds",rider_box)
		_population+=6
		_escalator_count+=2
func advance(clock: float) -> void:
	_clock=clock
	_ped.set_shader_parameter("city_clock",clock)
	_tread.set_shader_parameter("city_clock",clock)
	_rider.set_shader_parameter("city_clock",clock)
	_train.set_shader_parameter("urban_life_clock",clock)
func set_reduced(value: bool) -> void:
	_rider.set_shader_parameter("reduced_quality",value)

func diagnostics() -> Dictionary:
	return {"population_period":_population/3,"batches":_batches.size(),"escalators":_escalator_count/3,"clock":_clock}
