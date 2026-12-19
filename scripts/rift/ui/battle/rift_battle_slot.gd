## 快装环座，投放和撤下依旧走正式构筑；颜色只预告合法性。
extends RiftBattleToken
class_name RiftBattleSlot

## 目标永久本体。
var base_uid: String = ""
## 稳定槽序号。
var socket: int = 0
## 当前构筑只读／事务权威。
var build: RiftBuildState
## 隔离其他窗口拖放的身份。
var drag_scope: int = 0
## 与背包共用的嵌入式弹槽材质。
var recess: Texture2D
## 当前实物候选，零为静置，正负分别表示接受和超限。
var _candidate: int = 0
## [param base] 基座，[param index] 槽位，[param ammo] 弹药。原生投放只发意图。
signal equip_intent(base: String, index: int, ammo: String)
## [param ammo] 弹药，[param index] 槽位，[param quote] 实际只读容量候选。
signal candidate(ammo: String, index: int, quote: Dictionary)
## [param index] 候选槽移出或原生拖放结束。
signal candidate_left(index: int)

## [param state] 新候选色；相同状态保持当前绘制。
func mark_candidate(state: int) -> void:
	if _candidate != state:
		_candidate = state
		queue_redraw()

## 圆形实体槽内只出现弹药或加号，焦点与候选共用嵌边。
func _draw() -> void:
	var center: Vector2 = size * 0.5 # 点击区与凹槽始终同心。
	var radius: float = minf(center.x, center.y) - 2.0 # 留出阴影和焦点线宽。
	var art: Texture2D = data.get("icon") as Texture2D # 已装的弹药立绘。
	var lit: bool = bool(data.get("selected", false)) or is_hovered() or has_focus() # 每个真实物件的显式状态。
	var brass := Color("c9ab78") # 统一的铜边受光色。
	draw_circle(center + Vector2(0, 1.6), radius + 1.1, Color("0a130de8"), true, -1, true)
	if recess != null:
		draw_texture_rect(recess, Rect2(center - Vector2.ONE * radius, Vector2.ONE * radius * 2), false,
			Color(0.86, 0.86, 0.78, 0.94 if art != null or lit else 0.72))
	else:
		draw_circle(center, radius, Color("283328"), true, -1, true)
	var ink: Color = Color(brass, 0.86 if lit or art != null else 0.47) # 空置圆槽的光略低。
	if _candidate != 0:
		ink = RiftBattleSkin.POSITIVE if _candidate > 0 else RiftBattleSkin.NEGATIVE
	draw_arc(center, radius - 0.9, 0, TAU, 36, ink, 1.7 if _candidate != 0 else 1.1, true)
	if art != null:
		RiftBattleSkin.picture(self, Rect2(center - Vector2(14, 14), Vector2(28, 28)), art,
			Color.WHITE if not _dragging else Color(1, 1, 1, 0.38))
	else:
		draw_line(center - Vector2(4, 0), center + Vector2(4, 0), ink, 1.2, true)
		draw_line(center - Vector2(0, 4), center + Vector2(0, 4), ink, 1.2, true)
	if lit and _candidate == 0:
		draw_arc(center, radius + 0.6, deg_to_rad(72), deg_to_rad(108), 8, brass, 1.6, true)

## [param _at] 本地位置，[param value] 原生拖放数据；以当前正式构筑为准。
func _can_drop_data(_at: Vector2, value: Variant) -> bool:
	if disabled or build == null or not value is Dictionary or int(value.get("rift_scope", -1)) != drag_scope:
		return false
	if not str(value.get("kind", "")) in ["ammo", "slot"]:
		return false
	var ammo: String = str(value.get("uid", "")) # 拖的是独立弹药身份。
	var quote: Dictionary = build.preview_equip(base_uid, socket, ammo) # 落点反馈以真实规则一次投影。
	candidate.emit(ammo, socket, quote)
	return bool(quote.get("allowed", false))

## [param _at] 实际落点，[param value] 合法候选；中途改变的构筑仍由运行时复核。
func _drop_data(_at: Vector2, value: Variant) -> void:
	equip_intent.emit(base_uid, socket, str(value.uid))


## 真实拖动离开此槽时，把候选读数交还给托盘。
func _ready() -> void:
	super()
	mouse_exited.connect(_drag_left)

## 只有原生拖放中的离开才应撤销当前预判。
func _drag_left() -> void:
	if _candidate != 0 and get_viewport().gui_is_dragging():
		candidate_left.emit(socket)
