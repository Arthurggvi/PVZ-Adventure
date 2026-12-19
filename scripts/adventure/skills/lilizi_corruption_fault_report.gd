## 只在异常真正执行时采集前后差异，不进入持续战斗扫描。
extends RefCounted
const MARK_LIMIT: int=24
var context: CharacterSkillContext
var before: Dictionary={}
var marks: Array[Dictionary]=[]
var fault: int
var name: String
var slot: int

func _init(source: CharacterSkillContext, id: int, caption: String, index: int) -> void:
	context=source
	fault=id
	name=caption
	slot=index

func capture() -> void:
	for actor: Character000Base in _actors():
		before[actor.get_instance_id()]=actor.global_position

func _actors() -> Array[Character000Base]:
	var list: Array[Character000Base]=[]
	list.assign(CharacterSkillTargetQuery.friendly_plants(context))
	list.append_array(context.hostile_targets(false,false,false))
	return list

func point(at: Vector2, mode: StringName, label: String="", to: Vector2=Vector2.INF) -> void:
	if marks.size()>=MARK_LIMIT or not at.is_finite(): return
	marks.append({"p":at,"mode":mode,"label":label,"to":to,"screen":false})

func screen_point(at: Vector2, mode: StringName, label: String="") -> void:
	if marks.size()<MARK_LIMIT and at.is_finite():
		marks.append({"p":at,"mode":mode,"label":label,"to":Vector2.INF,"screen":true})

## 新增、换位与移除基于真实运行时成员ID，重复编译仍可准确区分旧/新对象。
func diff(mode: StringName, include_removed: bool=false) -> void:
	var after: Dictionary={}
	for actor: Character000Base in _actors():
		var id: int=actor.get_instance_id()
		after[id]=actor.global_position
		if not before.has(id): point(actor.global_position,mode)
		elif before[id].distance_to(actor.global_position)>0.1: point(before[id],&"move","",actor.global_position)
	if include_removed:
		for id: int in before:
			if not after.has(id): point(before[id],&"erase","404")
	before.clear()

func direction(changed: Array[Dictionary]) -> void:
	for item: Dictionary in changed: point(item.p,&"direction","",item.to)

func resources(changed: Array[Node], mode: StringName) -> void:
	for item: Node in changed:
		if not is_instance_valid(item): continue
		if item is BodyCharacter and item.get_parent() is Character000Base:
			point(item.get_parent().global_position,mode)
		elif item is CanvasItem:
			screen_point(item.get_global_transform_with_canvas().origin,mode)

func affected(actors: Array[Character000Base], mode: StringName, label: String="") -> void:
	for actor: Character000Base in actors:
		if marks.size()>=MARK_LIMIT: break
		if is_instance_valid(actor) and not actor.is_death: point(actor.global_position,mode,label)
