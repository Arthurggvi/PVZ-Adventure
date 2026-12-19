## 标准火豆的五个原始裁片共用网格。同步出生且同色的弹共用材质，每个时相每帧只提交一次。
extends Node2D

## 姿态网格由实际火豆场景装配。
@export var pose_mesh: ArrayMesh
## 原始图集由实际火豆场景装配。
@export var pose_atlas: Texture2D
## 时相材质由实际火豆场景装配。
@export var pose_ink: ShaderMaterial
## 由整弹入树时选择表现；保留分件的战斗只将此节点当普通弹身容器。
@export var draws_pose: bool = false

## 原始动画上火舌切换纹理的时刻，以游戏动画秒为单位。
const FLAME_KEYS: Array[float] = [0.0,0.166656999459267,0.333322985639572,0.49999,0.666656984558105,0.833323015441895,0.99999,1.166658298090692,1.333316701909308,1.499985,1.666653297890695,1.833311701909308,1.99998]
## 与火舌离散时间一一对应的原图编号。
const FLAME_IDS: Array[int] = [0,1,2,0,1,2,0,1,2,0,1,2,0]

## 只供当前游戏显示帧出生的弹互相找到同色材质。弱引用不跨战场持有资源。
static var _birth_frame: int = -1
## 颜色到同帧出生时钟的弱引用。存活的弹持有自己的时钟。
static var _new_clocks: Dictionary[Color, WeakRef] = {}
## 已冻结的同相位材质只读，仍在运行的弹不再改变其显示。
static var _held_clocks: Dictionary[Color, WeakRef] = {}
## 热态与原画组各自拥有完全相同的相位共享规则，避免一枚火豆改变同批未强化火豆。
static var _hot_new_clocks: Dictionary[Color, WeakRef] = {}
static var _hot_held_clocks: Dictionary[Color, WeakRef] = {}
var _heated: bool = false
## 入树前冻结原生火舌色；普通未强化弹保持透明色阶。
var _initial_tint: Color = Color.TRANSPARENT

## [param tint] 与 [param heated] 来自已经冻结的离手标记，首次装配直接进入正确共享组。
func configure_initial_surface(tint: Color, heated: bool) -> void:
	_initial_tint = tint
	_heated = heated
## 原生动画秒。即使单颗在中途冻结，恢复也从上次自己的相位继续。
var phase: float = 0.0
## 原生播放的第一帧显示零时刻，下一帧开始累计。
var _first_tick: bool = true
## 共享材质与上次已提交的相位。
var _clock: PoseClock

## 时钟只持有自身材质。依赖该材质的末颗火豆消失后即释放。
class PoseClock extends RefCounted:
	## 单一相位、单一火舌颜色的共享参数；贴图和网格始终共用。
	var ink: ShaderMaterial
	## 当前材质对应的动画秒。
	var phase: float = 0.0
	## 火舌调色板的原始颜色；透明表示沿用原画。
	var tint: Color
	## 冻结材质只读，恢复后首次推进会重新加入可写时钟。
	var held: bool = false
	## 最近一次推进的引擎显示帧。
	var sampled_frame: int = -1


## 把 [param value] 对应的原生可见和纹理离散切换编码给浮点网格，避免 GPU 端边界舍入。
static func discrete_state(value: float) -> int:
	var sparks: int = 0 # 最低三位分别控制三个火花。
	if value >= 1.333316701909308:
		sparks |= 1
	if value >= 0.666656984558105 and value < 1.79166501760483:
		sparks |= 2
	if value <= 1.125:
		sparks |= 4
	var key: int = clampi(floori(value * 6.0), 0, 11) # 修正源动画小数关键帧造成的边界偏差。
	if value >= FLAME_KEYS[key + 1]:
		key += 1
	if value < FLAME_KEYS[key]:
		key = maxi(0, key - 1)
	return sparks | (FLAME_IDS[key] << 3)


## 同一显示帧、相位零且同色的弹共享材质，单独暂停或手动求值可自然分开。
func _ready() -> void:
	if not draws_pose:
		set_process(false)
		return
	# GPU 顶点越过单位网格，给画布保守的原动画包围盒，避免中心刚离开视口时裁掉可见尾焰。
	RenderingServer.canvas_item_set_custom_rect(get_canvas_item(), true, Rect2(-96.0, -96.0, 192.0, 192.0))
	_select_clock(_initial_tint, 0.0, not can_process())


## 将一条可复用的网格绘制命令保存在原有弹身画布，不另建飞行节点。
func _draw() -> void:
	if draws_pose:
		draw_mesh(pose_mesh, pose_atlas)


## [param tint] 只改变火舌，原身体整体调色仍由父节点继承。
func set_flame_tint(tint: Color) -> void:
	if _clock.tint != tint:
		_select_clock(tint, phase, _clock.held)


## 真实过火只切换一次热态组，不重置相位、暂停或原有色阶。
func set_torchwood_surface_heat() -> bool:
	if not draws_pose or _clock == null:
		return false
	if not _heated:
		_heated = true
		_select_clock(_clock.tint, phase, _clock.held)
	return true

## [param tint] 为原火舌颜色，[param value] 为当前动画秒。[param held] 冻结材质直到该弹重新处理游戏秒。
func _select_clock(tint: Color, value: float, held: bool = false) -> void:
	var frame: int = Engine.get_process_frames() # 此帧的出生组可以共享第一次提交。
	if _birth_frame != frame:
		_new_clocks.clear()
		_held_clocks.clear()
		_hot_new_clocks.clear()
		_hot_held_clocks.clear()
		_birth_frame = frame
	var clocks: Dictionary[Color, WeakRef] = (_hot_held_clocks if held else _hot_new_clocks) if _heated else (_held_clocks if held else _new_clocks) # 热态和冻结组独立。
	var weak: WeakRef = clocks.get(tint) # 仅在该帧首次装配、分色或解冻时查询。
	var shared: PoseClock = weak.get_ref() as PoseClock if weak != null else null # 旧组的最后一枚可已退场。
	if shared != null and shared.phase == value:
		_clock = shared
	else:
		_clock = PoseClock.new()
		_clock.tint = tint
		_clock.held = held
		_clock.ink = pose_ink.duplicate() as ShaderMaterial
		_clock.ink.set_shader_parameter(&"flame_color", tint)
		_clock.ink.set_shader_parameter(&"torchwood_heat", _heated)
		_write_phase(value)
		clocks[tint] = weakref(_clock)
	material = _clock.ink


## [param value] 是本弹原生动画秒。手动 seek 仅修改当前时相相同的本弹。
func set_phase(value: float) -> void:
	phase = fposmod(value, 2.0)
	_select_clock(_clock.tint, phase, true)


## 将 [param value] 送给整个同相位组。按原生浮点时刻选择火舌与可见火花。
func _write_phase(value: float) -> void:
	_clock.phase = value
	_clock.ink.set_shader_parameter(&"shot_state", Vector4(value, 0.0, discrete_state(value), 0.0))


## [param delta] 是本弹所在时钟的游戏秒，继承暂停与战斗倍速。
func _process(delta: float) -> void:
	if _first_tick:
		_first_tick = false
		return
	var frame: int = Engine.get_process_frames() # 同组本帧首个弹体更新材质。
	var prior: float = phase # 用本弹旧时相识别中途单独暂停、手动 seek 或不同时间尺度。
	phase = fposmod(phase + delta * 1.5, 2.0)
	if _clock.held:
		_select_clock(_clock.tint, phase)
		_clock.sampled_frame = frame
		return
	if _clock.sampled_frame == frame and _clock.phase == phase:
		return
	if _clock.phase != prior or _clock.sampled_frame == frame:
		_select_clock(_clock.tint, phase)
	else:
		_write_phase(phase)
	_clock.sampled_frame = frame


## 收到 [param what] 的暂停或禁用通知时定格此弹自身帧，即使同批其他弹仍在推进。
func _notification(what: int) -> void:
	if (what == NOTIFICATION_PAUSED or what == NOTIFICATION_DISABLED) and _clock != null and not _clock.held:
		_select_clock(_clock.tint, phase, true)
