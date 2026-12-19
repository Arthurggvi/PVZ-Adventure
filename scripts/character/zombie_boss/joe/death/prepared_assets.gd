## 本场乔死亡的有限准备租约。揭幕时准备原始素材和只读目录，实际死亡后移交。
extends RefCounted

const ROOT="res://scripts/character/zombie_boss/joe/death/"
const ART="res://assets/adventure/zombies/joe/"
var resources:Dictionary={}
var catalog:Array=[]
var ash:Array[Dictionary]=[]

static func paths()->PackedStringArray:
	var result:=PackedStringArray()
	for name:String in ["open_parent","open_flow","open_distance","open_left_upper","open_left_fore","open_right_upper","open_right_fore"]:
		result.append(ART+name+".png")
	for name:String in ["parent","left_upper","left_fore","right_upper","right_fore"]:
		result.append(ROOT+"body/"+name+"_mask.png")
	result.append_array(PackedStringArray([ROOT+"field/density_atlas.png",ROOT+"audio/local.ogg",ROOT+"audio/final.ogg",ROOT+"director.gd"]))
	return result

func bind(loaded:Array[Resource])->void:
	var wanted:PackedStringArray=paths()
	for resource:Resource in loaded:
		if resource!=null and wanted.has(resource.resource_path):resources[resource.resource_path]=resource
	catalog=read_catalog()
	ash=read_ash()

## 与原灰片目录完全同序、同精度；低档仍在消费端取原步长2。
static func read_catalog()->Array:
	var value:Variant=JSON.parse_string(FileAccess.get_file_as_string(ROOT+"body/catalog.json"))
	return value if value is Array else []

static func read_ash()->Array[Dictionary]:
	var out:Array[Dictionary]=[]
	var value:Variant=JSON.parse_string(FileAccess.get_file_as_string(ROOT+"body/ash_catalog.json"))
	if not value is Array:return out
	for row:Array in value:
		out.append({"layer":row[0],"uv":Vector2(row[1],row[2]),"born":row[3],"rgb":Color8(row[4],row[5],row[6],row[7]),"seed":row[8]})
	return out

func textures()->Array[Texture2D]:
	var out:Array[Texture2D]=[]
	for path:String in paths():
		var texture:Texture2D=resources.get(path) as Texture2D
		if texture!=null:out.append(texture)
	return out
