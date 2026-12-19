## 正式战斗验收的只读事件与少量代表帧；不替换技能时钟、伤害或出生流程。
extends RefCounted

## 只读数据核验与有限观察阈值，不修改生产节点。
const Checks = preload("res://tests/adventure/furnace_combat_checks.gd")
## 植物确实绑定的原熔炉共享光材质。
const ACTOR_SHADER: String = "res://shaders/adventure/wonderland/john_furnace_actor.gdshader"
## 原片关键时段对应的自然绘制阈值，实际采样时刻另行保存。
const SHOTS: Dictionary = {&"stellar": [.8, 2.08, 4.0, 8.0, 14.0, 21.9, 22.08, 22.30, 26.8], &"summon": [.55, .75, .96, 1.65, 1.75, 2.10, 2.45, 3.2, 5.4], &"boundary": [1.55, 4.0, 8.0, 15.8, 16.55, 16.85, 17.5, 19.9], &"voltage": [.70, .96, 1.30, 1.65, 1.92, 2.45, 4.3, 5.45]}
## 本次真实角色，退出前由入口明确解除引用。
var boss: ZB000Base
## 实际战场，只读注册对象及HUD余额。
var game: MainGameManager
## 原生表现控制器，所有时刻来自其elapsed。
var presentation: Node2D
## 非空才允许少量GPU读回，性能验收必须为空。
var shots_dir: String = ""
## 当前已保存代表帧序号。
var _shot: int = 0
## 最多九项后台PNG任务，结束时完整join。
var _writes: Array[Dictionary] = []
## 每个阈值仅采一次，正常帧只比较数字。
var _sample_index: int = 0
## 已登记的初始或已落地巨人身份；不持有节点强引用。
var _landed: Dictionary[int, bool] = {}
## 当前单招名字，用于检查代表帧是否完整。
var _action: StringName = &"idle"
## 有界数值证据，不持有纹理或演员副本。
var report: Dictionary = {"events": [], "shots": [], "samples": [], "landings": []}

## [param actor]通过原生工厂登记；[param battle]、[param controller]、[param directory]只提供观察对象。
func configure(actor: ZB000Base, battle: MainGameManager, controller: Node2D, directory: String) -> void:
	boss = actor; game = battle; presentation = controller; shots_dir = directory
	if not shots_dir.is_empty(): assert(DirAccess.make_dir_recursive_absolute(shots_dir) == OK)
	report.initial = snapshot()
	for giant: Dictionary in report.initial.giants: _landed[int(giant.id)] = true # 既有演员不冒充本招落地。

## 返回真实余额、血量、减伤与原生巨人名单；不生成假状态供录像使用。
func snapshot() -> Dictionary:
	var native_giants: Array[Dictionary] = [] # 只读管理器实际持有的巨人，不数表现节点。
	for zombie: Zombie000Base in game.zombie_manager.all_zombies_1d: # 已死或即将离场者不计在场。
		if not is_instance_valid(zombie) or zombie.is_death or zombie.is_queued_for_deletion(): continue
		if zombie.zombie_type == CharacterRegistry.ZombieType.Z024Gargantuar:
			native_giants.append(_giant(zombie))
	var combat: Node = boss.get_node_or_null(^"JoeCombat") # 生产适配器提供实际结算计数。
	var support: Node = game.zombie_manager.get_node_or_null(^"FurnaceBossReinforcements") # 同场唯一真实援军控制器。
	var audio: Node = game.zombie_manager.get_node_or_null(^"FurnaceBossAudio") # 真实混音租约，只在既有关键帧取证。
	return {"sun": game.card_manager.card_slot_battle.sun_value, "boss_hp": boss.hp_component.curr_hp, "boss_max_hp": boss.hp_component.max_hp,
		"boss_multiplier": boss.hp_component.damage_reduction.final_multiplier(), "boss_feet": [boss.global_position.x, boss.global_position.y],
		"registered_bosses": game.zombie_manager.get_living_bosses().size(), "giants": native_giants,
		"combat": combat.call("combat_report") if combat != null else {}, "support": support.call("report") if support != null else {},
		"audio": audio.call("audio_snapshot") if audio != null else {}}

## [param actor]的身份、组件和真实受击区只在有限快照中读取。
func _giant(actor: Zombie000Base) -> Dictionary:
	var tree: AnimationTree = actor.get_node_or_null(^"AnimationTree") as AnimationTree # 原生状态机，不写active。
	var hurt: HurtBoxComponent = actor.hurt_box_component # 原生碰撞层与可检测资格。
	var detection: Area2D = hurt.get_node_or_null(^"HurtBoxDetection") as Area2D # 植物索敌实际使用的受击区。
	return {"id": actor.get_instance_id(), "lane": actor.lane, "tier": String(actor.adventure_tier_id), "hp": actor.hp_component.curr_hp,
		"max_hp": actor.hp_component.max_hp, "feet": [actor.global_position.x, actor.global_position.y], "processing": actor.can_process(),
		"idle": actor.is_idle, "attacking": actor.is_attack, "animation_active": tree != null and tree.active,
		"attack": _component(actor.attack_component), "move": _component(actor.move_component), "hurt": _component(hurt),
		"detect": _component(actor.attack_component.detect_component), "hurt_monitorable": hurt.hurt_box_real.monitorable,
		"detection_monitorable": detection != null and detection.monitorable}

## 返回[param component]的真实启用结果与本次Prepare原因是否已解除。
func _component(component: ComponentNormBase) -> Dictionary:
	return {"enabled": component != null and component.is_enabling, "prepare_clear": component != null and bool(component.is_enable_factors.get(ComponentNormBase.E_IsEnableFactor.Prepare, true))}

## [param action]沿原生elapsed观察；仅跨过固定阈值时访问演员树。
func sample(action: StringName) -> void:
	_action = action
	var times: Array = Checks.SAMPLES.get(action, []) # 本招至多四个额外机制快照。
	var elapsed: float = float(presentation.get("elapsed")) # 不推进或写回产品时钟。
	while _sample_index < times.size() and elapsed >= float(times[_sample_index]):
		report.samples.append({"requested": times[_sample_index], "actual": elapsed, "frame": Engine.get_frames_drawn(), "state": snapshot()})
		_sample_index += 1

## [param cue]由原动作发出；订阅在战斗适配之后，因此快照是同帧真实结算后的状态。
func cue(cue: StringName) -> void:
	var event: Dictionary = {"cue": String(cue), "elapsed": presentation.get("elapsed"), "frame": Engine.get_frames_drawn(), "state": snapshot()} # 仅关键帧采样。
	report.events.append(event)
	if String(cue).begins_with("summon_land_"):
		for giant: Dictionary in event.state.giants: # 同一cue仅认新恢复处理的实际实例。
			if bool(giant.processing) and not _landed.has(int(giant.id)):
				_landed[int(giant.id)] = true
				report.landings.append({"cue": String(cue), "elapsed": event.elapsed, "actor": giant.duplicate(true)})
	print("FURNACE_COMBAT_CUE ", cue, " elapsed=", event.elapsed)

## 在自然frame_post_draw后调用；图片编码交工作线程，实际GPU读回仍明记耗时。
func after_draw(action: StringName) -> void:
	_action = action
	if shots_dir.is_empty() or not SHOTS.has(action): return
	var times: Array = SHOTS[action] # 本招最多九个阈值。
	var elapsed: float = float(presentation.get("elapsed")) # 不给控制器回写或seek。
	if _shot >= times.size() or elapsed < float(times[_shot]): return
	var started: int = Time.get_ticks_usec() # GPU读回属于截图开销，不计游戏无捕获性能。
	var frame: Image = presentation.get_viewport().get_texture().get_image() # 已绘制的实际战斗画面。
	var read_us: int = Time.get_ticks_usec() - started # 只报告本帧读回成本。
	while _shot < times.size() and elapsed >= float(times[_shot]): # 跨越阈值时保存同一实际帧并如实注明时刻。
		var name: String = "%s_%02d_%.2f.png" % [action, _shot, float(times[_shot])] # 文件名保留原阈值。
		var result: Dictionary = {"error": OK} # 工作线程独占结果，join后读取。
		var task: int = WorkerThreadPool.add_task(_write.bind(frame, shots_dir.path_join(name), result), false, "Combat evidence PNG") # 后台只处理CPU图像。
		_writes.append({"task": task, "result": result})
		var shot: Dictionary = {"file": name, "requested": times[_shot], "actual": elapsed, "frame": Engine.get_frames_drawn(), "readback_us": read_us} # 记录实际绘制帧而非计划帧。
		if action == &"voltage" and (is_equal_approx(float(times[_shot]), 1.30) or is_equal_approx(float(times[_shot]), 1.92)):
			shot.target_lighting = _target_lighting() # 同一frame_post_draw读取已提交的共享光，不在cue前猜测。
			shot.fx_layers = _layers(presentation.get("_fx") as Node) # 只读实际效果实例及父链，不改变深度。
		report.shots.append(shot)
		_shot += 1

## 仅在两张电压代表帧记录真实目标裁片和共享光参数；不写材质或强制发布。
func _target_lighting() -> Array[Dictionary]:
	var results: Array[Dictionary] = [] # 最多五个原目标，不重新索敌。
	var context: RefCounted = presentation.call("context_for_action") as RefCounted # 生产控制器公开的同一上下文。
	var points: PackedVector2Array = context.get("data").get("targets", PackedVector2Array()) # 与链条和命中一致的目标数量。
	for index: int in points.size(): # 只在指定图片之后扫描有限五株。
		var plant: Plant000Base = context.call("target_at", index) as Plant000Base # 已死亡目标不换株补证据。
		var row: Dictionary = {"index": index, "id": plant.get_instance_id() if plant != null else 0, "lit_parts": 0, "materials": []} # 无目标也保留记录。
		var seen: Dictionary[int, bool] = {} # 共享材质每株只读一次全部光参数。
		if plant != null:
			row.modulate = _color(plant.modulate); row.body_modulate = _color(plant.body.modulate); row.show_status_tints = plant.body.show_status_tints
			row.layers = _layers(plant); row.body_layers = _layers(plant.body) # 根与实际绘制身体均保存，区分CanvasLayer与局部z。
			for node: Node in plant.body.find_children("*", "Sprite2D", true, false): # 原生光绑定使用同一裁片树。
				var sprite: Sprite2D = node as Sprite2D # 只读实际绘制者的材质。
				var material: ShaderMaterial = sprite.material as ShaderMaterial # 自有材质不得算作共享光已绑定。
				if material == null or material.shader == null or material.shader.resource_path != ACTOR_SHADER: continue
				row.lit_parts = int(row.lit_parts) + 1
				if seen.has(material.get_instance_id()): continue
				seen[material.get_instance_id()] = true
				row.materials.append({"id": material.get_instance_id(), "shader": ACTOR_SHADER, "sprite_layers": _layers(sprite), "use_parent_material": sprite.use_parent_material, "sprite_modulate": _color(sprite.modulate), "furnace_skill_count": material.get_shader_parameter("furnace_skill_count"), "sources": _vectors(material.get_shader_parameter("furnace_skill_sources")), "tints": _vectors(material.get_shader_parameter("furnace_skill_tints"))})
		results.append(row)
	return results

## 将共享shader的[param values]四分量参数显式转成JSON数字，空值如实保留。
func _vectors(values: Variant) -> Array:
	var result: Array = [] # 序号与共享材质槽位相同。
	if values == null: return result
	for value: Variant in values: # uniform vec4[]原样记录，不推导或补零。
		if value is Vector4: result.append([value.x, value.y, value.z, value.w])
		elif value is Color: result.append(_color(value))
		else: result.append(str(value))
	return result

## [param color]的实际RGBA，不经图片采样或颜色估计。
func _color(color: Color) -> Array[float]:
	return [color.r, color.g, color.b, color.a]

## 返回[param start]向根追溯的实际画布/z层；不依据截图猜测或修改绘制顺序。
func _layers(start: Node) -> Array[Dictionary]:
	var result: Array[Dictionary] = [] # 有限祖先链，仅在两张诊断帧读取。
	var node: Node = start # 当前真实祖先。
	while node != null:
		var layer: Dictionary = {"path": str(node.get_path()), "type": node.get_class()} # 路径帮助定位实际生成层。
		if node is CanvasLayer: layer.canvas_layer = (node as CanvasLayer).layer
		if node is CanvasItem:
			layer.z_index = (node as CanvasItem).z_index; layer.z_as_relative = (node as CanvasItem).z_as_relative
		result.append(layer); node = node.get_parent()
	return result

## 只写独立CPU[param frame]至[param path]，结果交由[param result]在join后读取。
static func _write(frame: Image, path: String, result: Dictionary) -> void:
	result.error = frame.save_png(path)

## 结束时保存真实结算快照；动作已经结束后才等待剩余PNG工作。
func finish() -> void:
	report.final = snapshot()
	for write: Dictionary in _writes: # 有界图片写入完整join，避免进程退出丢最后几帧。
		WorkerThreadPool.wait_for_task_completion(int(write.task))
		assert(int(write.result.error) == OK)
	_writes.clear()
	var times: Array = SHOTS.get(_action, []) if not shots_dir.is_empty() else [] # 非截图运行不要求代表帧。
	report.shot_coverage = {"requested": times.size(), "saved": _shot, "missing": times.slice(_shot), "complete": _shot == times.size()}

## [param action]只核验已记录证据，失败原因交入口落盘，不直接改场上状态。
func validate(action: StringName) -> PackedStringArray:
	var errors: PackedStringArray = Checks.evaluate(action, report) # 有界错误列表，不隐藏未观察到的窗口。
	report.validation_errors = errors
	return errors

## 入口完成最终数据复制后释放强引用，不阻止真实演员退出。
func release() -> void:
	boss = null; game = null; presentation = null
	_landed.clear()
