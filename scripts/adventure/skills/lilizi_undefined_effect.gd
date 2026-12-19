## 狸狸子的固定主动：独立于装备和档案的战斗错乱事务。
extends CharacterSkillEffect

## 战斗域资源仅在真实装配该技能时加载。
const Runtime = preload("res://scripts/adventure/skills/lilizi_corruption_runtime.gd")
## Cut-in 下层的故障扫描，随原有接触回调显示编译结果。
const Art = preload("res://scripts/adventure/skills/lilizi_corruption_art.gd")

## [param context] 必须仍处于狸狸子真实出战的有效战斗。
func can_execute(context: CharacterSkillContext) -> bool:
	return context != null and context.is_active() and context.skill_id == &"lilizi_undefined" \
		and AdventureSession.character_skill_loadout_for(context.game.game_para).character_id() == &"lilizi"

## [param context] 当前战场，[param resolve] 为技能运行时的唯一提交回调。
func begin(context: CharacterSkillContext, resolve: Callable) -> bool:
	if not can_execute(context):
		return false
	var art := Art.new() # 独立画布，不改变全局渲染或暂停设置。
	context.game.add_child(art)
	var timeline: Tween = art.create_tween() # 跟随真实战斗时钟和暂停。
	timeline.tween_interval(0.85)
	timeline.tween_callback(_contact.bind(context, resolve, art))
	return true

## [param context] 必须仍有效，否则通过 [param resolve] 取消此前起手预约。
## [param art] 只接收实际提交结果，用于扫描和终端报文。
func _contact(context: CharacterSkillContext, resolve: Callable, art: Art) -> void:
	var committed: bool = false # 起手失效或提交失败时没有扫描。
	if can_execute(context):
		committed = bool(resolve.call(execute.bind(context)))
	else:
		resolve.call(Callable())
	if is_instance_valid(art):
		art.show_result(committed)

## 真实接触时提交；旧故障源在重编译前同步撤销。
func execute(context: CharacterSkillContext) -> bool:
	if not can_execute(context):
		return false
	var existing: Node = context.game.get_node_or_null("LiliziCorruption") # 本场只允许一个权威运行时。
	if is_instance_valid(existing):
		return existing.compile_world() # 同阶段继续累积，而不是重置已有异常。
	var runtime: Node = Runtime.new(context.game) # 所有随机数据只在此节点生存。
	runtime.name = "LiliziCorruption"
	context.game.add_child(runtime)
	if not runtime.compile_world():
		runtime.queue_free()
		return false
	return true
