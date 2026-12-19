## 有界战场准备租约：入场原始资源交给唯一动作批次，死亡专属资源只保留到真实死亡。
extends RefCounted
const Preparation=preload("res://scripts/character/zombie_boss/john/john_action_preparation.gd")
const Catalog=preload("res://scripts/character/zombie_boss/john/energy_event_catalog.gd")
const ROOT="res://assets/adventure/zombies/john/"
const DEATH="res://scripts/character/zombie_boss/john/death/"
var _entry:Array[Resource]=[]
var _death:Dictionary={}
var _catalog:Catalog

static func entry_paths()->PackedStringArray:
	var result:=PackedStringArray()
	for name:String in Preparation.IDLE_FILES:result.append(ROOT+name)
	for name:String in Preparation.FILES[&"stomp"]:result.append(ROOT+name)
	return result

static func death_paths()->PackedStringArray:
	return PackedStringArray([ROOT+"land.webp",ROOT+"stand_mask.webp",ROOT+"stomp.ogg",DEATH+"ash_field.res",DEATH+"death_sound.res"])

static func paths()->PackedStringArray:
	var result:PackedStringArray=entry_paths()
	result.append_array(death_paths())
	return result

## 仅持有真正加载完成的Resource，不解压动作轨或复制GPU纹理。
func bind(resources:Array[Resource])->void:
	var entry:PackedStringArray=entry_paths()
	var death:PackedStringArray=death_paths()
	for resource:Resource in resources:
		if entry.has(resource.resource_path):_entry.append(resource)
		if death.has(resource.resource_path):_death[resource.resource_path]=resource
	_catalog=Catalog.new()

## 移交后由原动作批次拥有资源。取消/未生成时随当前战场释放。
func take_entry()->Array[Resource]:
	var result:Array[Resource]=_entry
	_entry=[]
	return result

func take_death()->Dictionary:
	var result:Dictionary=_death
	_death={}
	return result

func take_catalog()->Catalog:
	var result:Catalog=_catalog
	_catalog=null
	return result
