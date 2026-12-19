## Register the captured native pose to the actual landing pose at mechanical landmarks.
## The source topology/texture stays intact until the feet contact the bridge.
extends RefCounted
const LAND:Array[Vector2]=[Vector2(.42,.45),Vector2(.48,.59),Vector2(.23,.30),Vector2(.75,.34),
 Vector2(.08,.52),Vector2(.65,.93),Vector2(.47,.70),Vector2(.24,.60),Vector2(.23,.93),
 Vector2(.84,.79),Vector2(.89,.91),Vector2(.26,.16),Vector2(.72,.13)]
const AIR:Array[Vector2]=[Vector2(.45,.18),Vector2(.49,.31),Vector2(.29,.14),Vector2(.73,.13),
 Vector2(.06,.17),Vector2(.94,.17),Vector2(.50,.43),Vector2(.27,.43),Vector2(.26,.59),
 Vector2(.55,.64),Vector2(.56,.92),Vector2(.38,.08),Vector2(.67,.08)]
const STAND:Array[Vector2]=[Vector2(.39,.26),Vector2(.44,.45),Vector2(.20,.29),Vector2(.77,.29),
 Vector2(.09,.59),Vector2(.83,.66),Vector2(.50,.64),Vector2(.29,.77),Vector2(.24,.94),
 Vector2(.62,.81),Vector2(.69,.94),Vector2(.27,.10),Vector2(.71,.08)]
var source:MeshInstance2D
var original:PackedVector2Array
var target:PackedVector2Array
var source_uv:PackedVector2Array
var _base:Transform2D
var valid:bool=false
var _from:=PackedVector2Array()
var _to:=PackedVector2Array()
var _amount:float=0.
var _cursor:int=0
var _deltas:=PackedVector2Array()
var _uploaded_amount:float=0.
func bind(live:MeshInstance2D,snapshot:MeshInstance2D,land:MeshInstance2D,airborne:bool)->void:
	if not is_instance_valid(live) or not is_instance_valid(snapshot) or live.mesh==null:return
	if live.get("vertices")==null or live.get("clip_name")==null:return
	var clip:String=live.get("clip_name")
	if not airborne and clip not in ["idle","stomp_stand"]:return
	source=snapshot;_base=source.transform
	# The snapshot was just constructed from the live CPU arrays, so use that
	# exact original geometry rather than reading the freshly uploaded mesh back.
	var arr:Array=live.call("snapshot_arrays") if live.has_method("snapshot_arrays") else source.mesh.surface_get_arrays(0)
	original=arr[Mesh.ARRAY_VERTEX];source_uv=arr[Mesh.ARRAY_TEX_UV]
	if original.is_empty():return
	var from:Array[Vector2]=AIR if airborne else STAND
	var a:=PackedVector2Array();var b:=PackedVector2Array()
	for i:int in range(from.size()):
		a.append(live.anchor(from[i])-live.position)
		b.append(land.anchor(LAND[i])-land.position)
	_from=a;_to=b
	target=original.duplicate()
	_deltas.resize(a.size())
	for j:int in a.size():_deltas[j]=b[j]-a[j]
	_cursor=0;valid=true

## The source holds its exact original silhouette until the authored morph starts.
## Finish landmark interpolation in slices during that zero-weight window.
func _build_target(limit:int)->void:
	var end:int=mini(original.size(),_cursor+limit)
	while _cursor<end:
		var p:Vector2=original[_cursor];var offset:=Vector2.ZERO;var total:float=0.
		for j:int in _from.size():
			var w:float=1./pow(maxf(8.,p.distance_to(_from[j])),3.)
			offset+=_deltas[j]*w;total+=w
		target[_cursor]+=offset/maxf(total,.00000001)
		_cursor+=1
func sample(amount:float,root_drop:float,roll:float)->void:
	if not valid or not is_instance_valid(source):return
	_amount=amount
	if _cursor<original.size():
		_build_target(original.size() if amount>0. else ceili(original.size()/5.))
	if amount!=_uploaded_amount:
		var points:PackedVector2Array=original.duplicate()
		for i:int in points.size():points[i]=points[i].lerp(target[i],amount)
		source.mesh.surface_update_vertex_region(0,0,points.to_byte_array())
		_uploaded_amount=amount
	source.transform=_base
	source.position+=Vector2(-14.*amount,root_drop)
	source.rotation+=roll


func point(index:int)->Vector2:
	if not valid or index<0 or index>=_from.size():return Vector2.ZERO
	return source.to_global(_from[index].lerp(_to[index],_amount))
