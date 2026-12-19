## 八种战场彩蛋共用一个短生命周期事件。仅被选中才创建一个画布与必要的原生行为租约。
extends Node

const Actions = preload("res://scripts/adventure/skills/lilizi_easter_actions.gd")
const Tax = preload("res://scripts/adventure/skills/lilizi_easter_tax.gd")
const Canvas = preload("res://scripts/adventure/skills/lilizi_easter_canvas.gd")
const Entities = preload("res://scripts/adventure/skills/lilizi_corruption_entities.gd")
const DURATIONS: Dictionary = {&"strike": 6.0, &"tax": 18.0, &"migration": 9.0, &"console": 4.8, &"debug": 7.0, &"chair": 3.48, &"delete": 2.6, &"ascii": 7.0}
var context: CharacterSkillContext
var kind: StringName
var rng: RandomNumberGenerator
var elapsed: float = 0.0
var duration: float
var lines: Array[String] = []
var selected: Array[WeakRef] = []
var delete_extra: bool = false
var affected: int = 0
var effects: Array[Dictionary] = [] # 有界短寿命、只读演出回执。
var _serial: int = 0
var _action: RefCounted
var _tax: RefCounted
var _canvas: CanvasLayer
var _leases: Array[Dictionary] = []
var _commands: Array[int] = []
var _chair: Node2D # 仅触发椅子事件时加载世界空间演出。
var _tick: float = 0.0
var _step: int = 0
var _active: bool = true

func _init(source: CharacterSkillContext, event_id: StringName, random: RandomNumberGenerator) -> void:
	context = source
	kind = event_id
	rng = random
	duration = float(DURATIONS.get(kind, 0.0))
	_action = Actions.new(context, rng, record)

func _ready() -> void:
	if duration <= 0.0 or not context.is_active():
		queue_free()
		return
	match kind:
		&"strike":
			_begin_strike()
			_sound(&"tap")
		&"tax":
			_tax = Tax.new(context, self)
			affected = _tax.install()
			if affected == 0:
				lines.append("NO TAXPAYERS FOUND")
			else:
				lines.append("SUNFLOWER TAX OFFICE")
				affected = _tax.collect()
				_sound(&"coin")
		&"migration":
			affected = _action.migrate()
			if affected>0: _sound(&"seedlift")
		&"console":
			var pool: Array[int] = [0, 1, 2, 3, 4, 5]
			for _i: int in range(3): _commands.append(pool.pop_at(rng.randi_range(0, pool.size() - 1)))
		&"chair":
			var script: Script = load("res://scripts/adventure/skills/lilizi_chair_drift.gd")
			_chair = script.new(context, rng)
			_chair.name = "ChairDrift"
			add_child(_chair)
			duration = _chair.DURATION
			return # 专属世界坐标舞台替代旧通用屏幕画布。
		&"delete":
			selected = _action.select_delete(rng.randf() < 0.72)
			delete_extra = rng.randf() < 0.18
			_sound(&"seedlift")
	_canvas = Canvas.new(self)
	add_child(_canvas)
	if kind in [&"console",&"debug",&"ascii"]: _sound(&"bleep")

## 只有实际命中/搬迁/扣费/删除调用此接口；表现不会消耗游戏随机数。
func record(id: StringName,data: Dictionary) -> void:
	_serial+=1
	data.kind=id
	data.born=elapsed
	data.seed=_serial*73
	if effects.size()>=36: effects.pop_front()
	effects.append(data)

## 利用原有SFX总线；单次事件仅按真实阶段触发少量音效。
func _sound(key: StringName) -> void:
	SoundManager.play_other_SFX(key)

func _begin_strike() -> void:
	var actors: Array[Character000Base] = []
	actors.assign(CharacterSkillTargetQuery.friendly_plants(context))
	actors.append_array(context.hostile_targets(false, false, false))
	for actor: Character000Base in actors:
		if actor is Zombie000Base and not Entities.ZOMBIES.has(int(actor.zombie_type)): continue
		actor.set_clockmaker_slowdown(get_instance_id(), 0.045)
		_leases.append({"ref": weakref(actor), "plant": actor is Plant000Base})
	_action.retreat()

func _release_strike(side: int = -1) -> void:
	for lease: Dictionary in _leases:
		if side >= 0 and bool(lease.plant) != (side == 1): continue
		var actor: Character000Base = lease.ref.get_ref() as Character000Base
		if is_instance_valid(actor): actor.set_clockmaker_slowdown(get_instance_id(), 1.0)

## [param delta] 为正常战斗秒；事件画布只在短演出窗口更新。
func _process(delta: float) -> void:
	if not _active: return
	if not context.is_active():
		shutdown()
		queue_free()
		return
	elapsed += delta
	if is_instance_valid(_chair):
		_chair.advance(elapsed, delta)
		affected = _chair.affected
	_tick += delta
	if _tick >= 0.12:
		_tick = fmod(_tick, 0.12)
		_advance()
	for i: int in range(effects.size()-1,-1,-1):
		if elapsed-float(effects[i].born)>1.16: effects.remove_at(i)
	if is_instance_valid(_canvas): _canvas.frame()
	if elapsed >= duration:
		shutdown()
		queue_free()

func _advance() -> void:
	match kind:
		&"strike":
			if _step == 0 and elapsed >= 3.0:
				_step = 1
				var plants_first: bool = rng.randf() < 0.5
				_release_strike(1 if plants_first else 0)
				lines.append("PLANTS CHANGED THEIR MIND" if plants_first else "ZOMBIES CHANGED THEIR MIND")
				_sound(&"chime")
		&"tax":
			if elapsed >= float(_step + 1) * 2.0:
				_step += 1
				var debit: int = _tax.collect()
				affected += debit
				if debit>0: _sound(&"coin")
		&"migration":
			if _step < 3 and elapsed >= float(_step + 1) * 2.2:
				_step += 1
				var moved: int = _action.migrate()
				affected += moved
				if moved>0: _sound(&"seedlift")
		&"console":
			if _step < _commands.size() and elapsed >= 0.55 + float(_step) * 0.94:
				lines.append(_action.console_command(_commands[_step]))
				_step += 1
				_sound(&"tap2" if _step<3 else &"buzzer")
		&"delete":
			if _step == 0 and elapsed >= 1.25:
				_step = 1
				affected = _action.delete_selected(selected, delete_extra)
				_sound(&"shovel")
				var camera: MainGameCamera=get_viewport().get_camera_2d() as MainGameCamera
				if camera!=null and affected>0: camera.shake_once(Vector2(3,2),0.14)
	if is_instance_valid(_canvas): _canvas.refresh()

func shutdown() -> void:
	if not _active: return
	_active = false
	if is_instance_valid(_chair): _chair.shutdown()
	_release_strike()
	_leases.clear()
	if _tax != null: _tax.shutdown()
	_tax = null
	set_process(false)

func _exit_tree() -> void:
	shutdown()
