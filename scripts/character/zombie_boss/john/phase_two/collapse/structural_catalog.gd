## Authored structure cuts extracted from the actual furnace artwork.
extends RefCounted
const ROOT="res://scripts/character/zombie_boss/john/phase_two/collapse/"
const DATA=preload("res://scripts/character/zombie_boss/john/phase_two/collapse/catalog_data.gd")
const ART_SIZE:=Vector2(1536.,768.)
var records:Array[Dictionary]=[]
var art:Texture2D
var repair:Texture2D
func setup(source:Texture2D)->void:
	art=source
	var data:Array=DATA.ROWS
	for row:Dictionary in data:
		var record:Dictionary=row.duplicate(true)
		record.id=int(row.id)
		record.center=Vector2(float(row.center[0]),float(row.center[1]))
		record.hinge=Vector2(float(row.hinge[0]),float(row.hinge[1]))
		var poly:=PackedVector2Array()
		for point:Array in row.poly:poly.append(Vector2(float(point[0]),float(point[1])))
		record.poly=poly
		var uv:=PackedVector2Array()
		for point:Vector2 in poly:uv.append(point/ART_SIZE)
		record.uv=uv
		record.triangles=Geometry2D.triangulate_polygon(poly)
		assert(record.triangles.size()>=3,"Invalid source polygon: "+str(record.name))
		records.append(record)
	repair=load(ROOT+"repair_map.res") as Texture2D
	assert(repair!=null)
	assert(repair.get_size()==Vector2(768.,384.))
	print("COLLAPSE_CATALOG_READY structures=",records.size()," repair=",repair.get_size())

