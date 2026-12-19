## 单枚尾迹的真实采样记录；没有独立 Node、Tween 或 draw 回调。
extends RefCounted

const SAMPLE_LIMIT: int = 12
const SAMPLE_INTERVAL: float = 1.0/60.0
const MAX_SAMPLES: int = 24
const SAMPLE_STEP: float = 1.0/45.0
const MAX_LENGTH: float = 170.0

var _bullet: WeakRef
var _body: WeakRef
var _ink: ShaderMaterial
var _kind: StringName
var _palette: PackedColorArray
var _age: float = 0.0
var _sample_wait: float = 0.0
var _points := PackedVector2Array()
var _last_position: Vector2
var _retire_age: float = -1.0
var _opacity: float = 1.0
var _celestial: bool = false
var _ornate: bool = false
var _sample_limit: int
var _phase: float
var depth: int
var color_index: int
var position: Vector2
var _data_active: bool = false
var _budgeted: bool = false

func configure(kind: StringName, generation: int, palette_index: int, identity: int, point: Vector2, z: int) -> void:
	_kind = kind
	_celestial = kind in [&"morning",&"kaguya",&"star_dark",&"star_light"]
	_ornate = _celestial or kind == &"hell"
	_sample_limit = 20 if kind in [&"morning",&"kaguya",&"hell"] else (14 if _celestial else SAMPLE_LIMIT)
	_phase = float(identity%131)*0.37
	_palette = RepeaterVisualPalette.colors(kind,palette_index)
	color_index=posmod(palette_index,5) if kind in [&"star_dark",&"star_light"] else 0
	_opacity = 0.74 if generation > 1 else 1.0
	position = point
	_last_position = point
	_points.append(point)
	depth = z-1
	_budgeted = _ornate or kind == &"hades"
	if _budgeted:
		RepeaterVisualBudget.enter(&"trail")

func dispose() -> void:
	if _budgeted:
		_budgeted = false
		RepeaterVisualBudget.leave(&"trail")

func bind_native(bullet: Node2D, body: Node2D, ink: ShaderMaterial) -> void:
	_bullet = weakref(bullet)
	_body = weakref(body)
	_ink = ink

func bind_data() -> void:
	_data_active = true

func move_data(point: Vector2, delta: float) -> void:
	if not _data_active:
		return
	_age += delta
	position = point
	_sample(delta)

func retire_data() -> void:
	_data_active = false
	if _retire_age < 0.0:
		_retire_age = 0.0

func advance(delta: float) -> bool:
	if _data_active:
		return true # 数据弹的真实物理步提供时间与位置。
	_age += delta
	if _ink != null and _kind != &"hades":
		_ink.set_shader_parameter(&"effect_seconds",_age)
	if _retire_age < 0.0:
		var bullet: Node2D = _bullet.get_ref() as Node2D if _bullet != null else null
		var body: Node2D = _body.get_ref() as Node2D if _body != null else null
		if not is_instance_valid(bullet) or not is_instance_valid(body) or bullet.is_queued_for_deletion() or not bullet.is_visible_in_tree():
			_retire_age = 0.0
		else:
			position = body.global_position
			_sample(delta)
	if _retire_age >= 0.0:
		_retire_age += delta
		return _retire_age < (0.47 if _kind == &"hades" else 0.22)
	return true

func _sample(delta: float) -> void:
	if _kind == &"hades":
		_sample_wait += delta
		var count: int = mini(MAX_SAMPLES,floori(_sample_wait/SAMPLE_STEP))
		for i: int in range(count):
			_points.append(_last_position.lerp(position,float(i+1)/maxi(1,count)))
			if _points.size() > MAX_SAMPLES:
				_points.remove_at(0)
		_sample_wait = fposmod(_sample_wait,SAMPLE_STEP)
		while _points.size() > 2 and _points[0].distance_to(position)>MAX_LENGTH:
			_points.remove_at(0)
	else:
		var first: float = _sample_wait
		var count: int = maxi(0,floori((delta-first)/SAMPLE_INTERVAL)+1)
		if count>=_sample_limit:
			_points.clear()
		for i: int in range(maxi(0,count-_sample_limit),count):
			_points.append(_last_position.lerp(position,clampf((first+float(i)*SAMPLE_INTERVAL)/maxf(delta,0.0001),0,1)))
			if _points.size()>_sample_limit:
				_points.remove_at(0)
		_sample_wait=clampf(first+float(count)*SAMPLE_INTERVAL-delta,0,SAMPLE_INTERVAL)
	_last_position=position

func alpha() -> float:
	if _retire_age < 0.0:
		return _opacity
	return _opacity*(1.0-RepeaterVisualPalette.smooth(_retire_age/(0.47 if _kind==&"hades" else 0.22)))
