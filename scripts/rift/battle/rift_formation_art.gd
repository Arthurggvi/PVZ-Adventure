## 房间独占的纯静态美术；切场已经准备 PackedScene 依赖，按帧装配节点。
extends RefCounted

## 共享静态视觉快照入口，不复制角色行为。
const VisualSnapshot = preload("res://scripts/adventure/plant_art/visual_snapshot.gd")

const BUDGET_US: int=2000
const MAX_PER_FRAME: int=4
var _root: Node2D
var _templates: Dictionary[int,Node2D]={}
var _pending: Array[int]=[]
var _cursor: int=0

## 仅收集真实库存物种，未部署的重复卡不重复进入准备队列。
func begin_warm(game: MainGameManager,build: RiftBuildState,auto_lily: bool) -> bool:
	clear()
	if not is_instance_valid(game) or not game.is_inside_tree(): return false
	_root=Node2D.new()
	_root.name="RiftFormationArtTemplates"
	_root.hide()
	_root.process_mode=Node.PROCESS_MODE_DISABLED
	game.canvas_layer_ui.add_child(_root)
	var species_set: Dictionary={}
	for uid: String in build.base_ids(): species_set[int(build.base_definition(uid).species)]=true
	if auto_lily: species_set[int(CharacterRegistry.PlantType.P017LilyPad)]=true
	_pending.assign(species_set.keys())
	return true

## 每个真实帧最多消耗指定预算，单个 Godot 场景实例化不可中断，至少处理一个。
## -1 为失败，0 为仍有待处理，1 为全队列完成。调用方持有原生遮幕就绪锁。
func step() -> int:
	if not is_instance_valid(_root) or not _root.is_inside_tree(): return -1
	var start: int=Time.get_ticks_usec()
	var count: int=0
	while _cursor<_pending.size() and count<MAX_PER_FRAME and (count==0 or Time.get_ticks_usec()-start<BUDGET_US):
		var species: int=_pending[_cursor]
		var reference: ResourceCardReference=ResourceCardReference.create(ResourceCardReference.CardType.Plant,species)
		var card: Card=AllCards.get_template(reference)
		if card==null or card.character_static.get_child_count()==0:
			clear()
			return -1
		var source: Node2D=card.character_static.get_child(0) as Node2D
		var art: Node2D=VisualSnapshot.capture(source) if source!=null else null
		if art==null:
			clear()
			return -1
		art.position=Vector2.ZERO
		art.scale=Vector2.ONE
		_root.add_child(art)
		_templates[species]=art
		_cursor+=1
		count+=1
	if _cursor==_pending.size():
		_pending.clear()
		_cursor=0
		return 1
	return 0

func copy(species: int) -> Node2D:
	var template: Node2D=_templates.get(species)
	return VisualSnapshot.capture(template) if is_instance_valid(template) else null

## 开战或离场立即交还房间所有权；源卡临时模板仍由 AllCards 按帧释放。
func clear() -> void:
	_pending.clear()
	_cursor=0
	_templates.clear()
	if is_instance_valid(_root): _root.queue_free()
	_root=null
