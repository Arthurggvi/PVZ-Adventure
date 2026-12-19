## Authored structure cuts extracted from the actual furnace artwork.
extends RefCounted
const ROOT="res://tests/adventure/john_phase2_preview/collapse/"
const ART_SIZE:=Vector2(1536.,768.)
var records:Array[Dictionary]=[]
var art:Texture2D
var repair:ImageTexture
func setup(source:Texture2D)->void:
	art=source
	var file:=FileAccess.open(ROOT+"catalog.json",FileAccess.READ)
	assert(file!=null)
	var data:Variant=JSON.parse_string(file.get_as_text())
	assert(data is Array)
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
	var image:=Image.new()
	assert(image.load_png_from_buffer(FileAccess.get_file_as_bytes(ROOT+"repair_map.png"))==OK)
	repair=ImageTexture.create_from_image(image)
	assert(repair.get_size()==Vector2(768.,384.))
	print("COLLAPSE_CATALOG_READY structures=",records.size()," repair=",repair.get_size())

