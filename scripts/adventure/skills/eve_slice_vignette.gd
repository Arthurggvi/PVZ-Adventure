## 星图绘制的全屏星座暗角。只读本次划切窗口的真实状态，在原生 HUD 后绘制。
extends ColorRect

## 边缘极光、星点和真实计时的细轨共用一次着色。
const EDGE_SHADER: Shader = preload("res://shaders/adventure/eve_slice_constellations.gdshader")
## 未首次命中时只显示细边。此亮度不代表时间已经开始消耗。
const READY_ENERGY: float = 0.23
## 暗角用战斗秒推进，结束时退光不到三分之一秒。
const APPEAR_RATE: float = 6.2
const RELEASE_RATE: float = 4.35

## 每次施放单独持有参数，借用施放和下次本地施放互不污染。
var _ink: ShaderMaterial
## 入树前由本次装备选择边缘画材，原生倒计时和暂停信号保持一致。
var edge_shader: Shader = EDGE_SHADER
## 开幕和退场的包络，受 HUD 遮挡时不做骤亮。
var _presence: float = 0.0
## 当前真实时长映射到的边缘能量，也是验收场景的读数。
var _energy: float = 0.0
## 只在击中实际受击框后短暂增亮。
var _surge: float = 0.0
## 极光流动相位使用战斗时间，绝不读取系统时间。
var _flow: float = 0.0

## 置于相同 HUD 画布的下层，永远不拿指针或键盘焦点。
func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	focus_mode = FOCUS_NONE
	z_as_relative = false
	z_index = -6
	color = Color.WHITE
	_ink = ShaderMaterial.new()
	_ink.shader = edge_shader
	material = _ink
	get_viewport().size_changed.connect(_sync_viewport)
	_sync_viewport()
	hide()

## [param delta] 为战斗秒。[param armed] 为切入完成且仍可出刀。
## [param timing] 表示已实际接触敌人；[param remaining] 是真实剩余和初始时长之比。
## [param unobscured] 为 false 时只隐藏到菜单离开，原技能时钟由宿主推进。
func update_frame(delta: float, armed: bool, timing: bool, remaining: float, unobscured: bool) -> void:
	_presence = move_toward(_presence, 1.0 if armed else 0.0, delta * (APPEAR_RATE if armed else RELEASE_RATE))
	if armed:
		_energy = pow(clampf(remaining, 0.0, 1.0), 0.84) if timing else READY_ENERGY
	_surge = move_toward(_surge, 0.0, delta * 2.55)
	if not unobscured or _presence <= 0.001:
		hide()
		return
	_flow += delta * (0.91 + 0.37 * (1.0 - _energy)) # 临近收束的星流较急，亮度仍由真实时长降低。
	_ink.set_shader_parameter(&"presence", _presence)
	_ink.set_shader_parameter(&"energy", _energy)
	_ink.set_shader_parameter(&"reserve", clampf(remaining, 0.0, 1.0))
	_ink.set_shader_parameter(&"running", 1.0 if timing else 0.0)
	_ink.set_shader_parameter(&"phase", _flow)
	_ink.set_shader_parameter(&"surge", _surge * _surge)
	show()

## [param first] 表示开始倒计时的真实接触。后续接触只给轻量边沿回响。
func strike(first: bool) -> void:
	_surge = maxf(_surge, 1.0 if first else 0.29)

## 普通暂停与失焦时隐藏在菜单下方，恢复时继续使用原来的能量。
func suspend() -> void:
	hide()

## 不再归属本场时立刻收净，避免轮次切换继承边缘极光。
func clear() -> void:
	_presence = 0.0
	_energy = 0.0
	_surge = 0.0
	hide()

## 真正退场后才让宿主回收最后一帧。
func is_settled() -> bool:
	return _presence <= 0.001

## 父窗口本身不占尺寸；全屏范围由当前真实逻辑视口提供。
func _sync_viewport() -> void:
	size = get_viewport_rect().size
	_ink.set_shader_parameter(&"view_size", size)
