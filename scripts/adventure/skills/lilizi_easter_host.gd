## 狸狸子彩蛋调度器。仅实际装配后构造；空闲只有一个 Timer 及原生输入/战斗信号。
extends Node
const Event = preload("res://scripts/adventure/skills/lilizi_easter_event.gd")
const Sock = preload("res://scripts/adventure/skills/lilizi_easter_sock.gd")
const Todo = preload("res://scripts/adventure/skills/lilizi_easter_todo.gd")
const POOL: Array[StringName] = [&"strike", &"tax", &"migration", &"console", &"debug", &"chair", &"delete", &"ascii"]
## TNT 替代缺失原版资源的胆汁事件；旧事件不再暴露在正常调度入口。
const CROSSOVER: Array[StringName] = [&"tower", &"harming", &"blaster", &"tnt", &"ejected", &"pow", &"pokeball", &"pentagram"]
const CAST_CHANCE: float = 0.28
const PERIOD_CHANCE: float = 0.22
const SOCK_CHANCE: float = 0.018
const TODO_CHANCE: float = 0.055
var _game: MainGameManager
var _runtime: CharacterSkillRuntime
var _rng := RandomNumberGenerator.new()
var _timer: Timer
var _event: Node
var _last_event: StringName = &""
var _forced_roll: bool = false
var _watch: WeakRef
var _sock: CanvasLayer
var _sock_key: String = ""
var _sock_used: bool = false
var _clicks: int = 0
var _last_click: int = -10000
var _impatient: Control
var _victory_shown: bool = false

func _init(game: MainGameManager, runtime: CharacterSkillRuntime) -> void:
	_game = game
	_runtime = runtime

func _ready() -> void:
	_rng.randomize()
	process_mode = Node.PROCESS_MODE_PAUSABLE
	_timer = Timer.new()
	_timer.one_shot = true
	add_child(_timer)
	_timer.timeout.connect(_on_timer)
	_runtime.cast_committed.connect(_on_cast)
	_game.zombie_manager.signal_zombie_created.connect(_on_zombie)
	_schedule()

func _context() -> CharacterSkillContext:
	if not is_instance_valid(_game) or not is_instance_valid(_runtime): return null
	var source := CharacterSkillContext.new(_game, &"lilizi_undefined", false)
	if not source.is_active() or source._loadout.character_id() != &"lilizi": return null
	return source

func _schedule() -> void:
	_timer.start(_rng.randf_range(24.0, 44.0))

func _on_cast(slot: int, skill: CharacterSkillDefinition) -> void:
	if slot != 0 or skill.id != &"lilizi_undefined": return
	if _rng.randf() < CAST_CHANCE and not is_instance_valid(_event):
		_forced_roll = true
		_timer.start(2.8)

func _on_timer() -> void:
	var source: CharacterSkillContext = _context()
	if source != null and not is_instance_valid(_event) and (_forced_roll or _rng.randf() < PERIOD_CHANCE):
		var pool: Array[StringName] = POOL.duplicate()
		pool.append_array(CROSSOVER)
		pool.erase(_last_event)
		# 没有产光植物时不抽空税务局。
		var producers: bool = false
		for plant: Plant000Base in CharacterSkillTargetQuery.friendly_plants(source):
			if CreateSunComponent.for_plant(plant) != null:
				producers = true
				break
		if not producers: pool.erase(&"tax")
		if CharacterSkillTargetQuery.friendly_plants(source).is_empty():
			pool.erase(&"ejected")
		if source.hostile_targets(false).is_empty():
			pool.erase(&"pokeball")
			pool.erase(&"pentagram")
			pool.erase(&"pow")
		# 删除是稀有的破坏性分支，不与其他效果堆叠。
		if _rng.randf() > 0.24: pool.erase(&"delete")
		if _rng.randf() > 0.40: pool.erase(&"pentagram")
		if not pool.is_empty(): play_event(pool[_rng.randi_range(0, pool.size() - 1)])
	_forced_roll = false
	_schedule()

## 显式 ID 仅供调度器和隔离验收调用；同一时刻最多一个大型彩蛋。
func play_event(id: StringName) -> bool:
	var source: CharacterSkillContext = _context()
	if source == null or (not POOL.has(id) and not CROSSOVER.has(id)) or is_instance_valid(_event): return false
	if CROSSOVER.has(id):
		var script: Script = load("res://scripts/adventure/skills/lilizi_crossover_event.gd")
		if script == null: return false
		_event = script.new(source, id, _rng)
	else:
		_event = Event.new(source, id, _rng)
	_event.name = "LiliziEasterEvent"
	add_child(_event)
	_last_event = id
	return true

func _refresh_sock_phase(source: CharacterSkillContext) -> void:
	var key: String = "%d/%d" % [source.round_index, source.phase.get_instance_id() if source.phase != null else 0]
	if key == _sock_key: return
	_sock_key = key
	_sock_used = false
	_watch = null

## 只抽样监听一只真正的普通敌人，非击杀退场不会制造袜子。
func _on_zombie(zombie: Zombie000Base) -> void:
	if not is_instance_valid(zombie) or not zombie.allows_loot_drops or zombie.is_hypno: return
	if _rng.randf() >= SOCK_CHANCE: return
	var source: CharacterSkillContext = _context()
	if source == null or _runtime.remaining_seconds(0) <= 0.0: return
	_refresh_sock_phase(source)
	if _sock_used or is_instance_valid(_sock) or (_watch != null and is_instance_valid(_watch.get_ref())): return
	_watch = weakref(zombie)
	zombie.signal_character_death.connect(_on_watched_death.bind(_watch, source), CONNECT_ONE_SHOT)

func _on_watched_death(reference: WeakRef, source: CharacterSkillContext) -> void:
	var zombie: Zombie000Base = reference.get_ref() as Zombie000Base
	if not is_instance_valid(zombie) or zombie.retiring_from_battle or not zombie.hp_component.is_death or not zombie.hp_component.death_effects_allowed() or not source.is_active(): return
	_drop_if_current.call_deferred(source, zombie.global_position)

func _drop_if_current(source: CharacterSkillContext, at: Vector2) -> void:
	if source.is_active(): drop_sock(at)

## 本阶段只出现一次；拾取后通过正式技能运行时刷新冷却。
func drop_sock(at: Vector2) -> bool:
	var source: CharacterSkillContext = _context()
	if source == null: return false
	_refresh_sock_phase(source)
	if _sock_used or is_instance_valid(_sock): return false
	_sock_used = true
	var hud_target: Control
	if not _game._character_skill_huds.is_empty():
		var hud: CharacterSkillHud=_game._character_skill_huds[0]
		if is_instance_valid(hud): hud_target=hud._button
	_sock = Sock.new(source, at, _collect_sock.bind(source),hud_target)
	_sock.name = "LostSock"
	add_child(_sock)
	return true

func _collect_sock(source: CharacterSkillContext) -> void:
	_runtime.recharge_lilizi_from_easter_egg(source)
	SoundManager.play_other_SFX(&"points")

## 不拦截原生输入；只在真实冷却中识别对头像/技能按钮的快速连续点击。
func _input(event: InputEvent) -> void:
	var at: Vector2
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		at = event.position
	elif event is InputEventScreenTouch and event.pressed:
		at = event.position
	else:
		return
	if not is_instance_valid(_runtime) or _runtime.remaining_seconds(0) <= 0.0 or _context() == null: return
	if _game._character_skill_huds.is_empty(): return
	var hud: CharacterSkillHud = _game._character_skill_huds[0]
	if not is_instance_valid(hud) or not hud.is_visible_in_tree(): return
	if not _inside(hud._button, at) and not _inside(hud._avatar_button, at): return
	var now: int = Time.get_ticks_msec()
	if now - _last_click < 55: return # 触摸模拟鼠标只计一次。
	_clicks = _clicks + 1 if now - _last_click < 550 else 1
	_last_click = now
	if _clicks >= 5:
		_clicks = 0
		impatient()

func _inside(control: Control, point: Vector2) -> bool:
	return is_instance_valid(control) and control.is_visible_in_tree() and Rect2(Vector2.ZERO, control.size).has_point(control.get_global_transform_with_canvas().affine_inverse() * point)

## 显示假数字，不改变实际冷却或输入可用性。
func impatient() -> bool:
	if _context() == null or _runtime.remaining_seconds(0) <= 0.0 or _game._character_skill_huds.is_empty() or is_instance_valid(_impatient): return false
	var hud: CharacterSkillHud = _game._character_skill_huds[0]
	if not is_instance_valid(hud) or not is_instance_valid(hud._seconds): return false
	var script: Script=load("res://scripts/adventure/skills/lilizi_easter_impatient.gd")
	var panel: Control=script.new(hud._seconds,_runtime.remaining_seconds(0))
	panel.name="ImpatientCounter"
	hud._button.add_child(panel)
	_impatient=panel
	return true

## 仅由真实末轮胜利已完成奖励结算后调用，假血条不能触发第二次胜利。
func show_victory(force: bool = false) -> bool:
	if _victory_shown or not is_instance_valid(_game) or _game.main_game_progress != MainGameManager.E_MainGameProgress.GAME_OVER or (not force and _rng.randf() >= TODO_CHANCE): return false
	_victory_shown = true
	var art: CanvasLayer = Todo.new()
	art.name = "LiliziTodoVictory"
	_game.add_child(art)
	return true
