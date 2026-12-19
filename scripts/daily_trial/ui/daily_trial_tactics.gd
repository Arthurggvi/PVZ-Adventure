## 试炼打法的原画格子示意。只呈现当前提示，展开期间才推进局部箭头。
extends Control

## 按试炼身份登记实战要领。每条依次为动作、按需说明、图记、棋盘布局。
const GUIDES := {
	"black_general": [
		["先拆令旗", "令旗给场上僵尸和黑将军提供格挡。打掉旗，再集中火力。", &"flag", &"target"],
		["后两列保核心", "冲锋停在第 2 列外。产阳和主力输出放在靠房子的两列。", &"charge", &"safe_two"],
		["先稳住来敌路", "二阶段全明星来得更快，还会派出冲锋残影。见到蓄力先守住被瞄准的那一路。", &"target", &"lane"],
	],
	"white_duke": [
		["优先拆墓碑", "墓碑满血落地，也可能占在植物格。优先清理墓碑，压住反复复生的三阶援军。", &"grave", &"target"],
		["前三列留主力", "靠房子的前三列不会被白爵士的墓碑选中。优先把关键植物放在这里。", &"leaf", &"safe_three"],
		["免伤结束再打", "狂热让援军加速 4 秒，前 1.5 秒免伤。先用阻挡撑过去，再交爆发。", &"shield", &"wait"],
	],
	"ming_lantern": [
		["先打掉灯条", "灯条有 2000 生命。看到灯条落下，先在自爆或被浪引爆前集火打掉。", &"lamp", &"target"],
		["两边留退路", "海啸首浪推走植物，还会折返回来。左右留出空格，别把主力堵死在边沿。", &"wave", &"wave"],
		["主力分开摆", "锚击和震荡有范围。把产阳与输出分开，避免一起被冻住 6 秒。", &"ice", &"spread"],
	],
	"cailleach": [
		["别挤在一片", "极光一落就是 3×3。分开摆主力，别让一组极光同时压住全队。", &"ice", &"spread"],
		["留阳光补位", "冰封或完全悲寒的植物可能被「安息吧」直接移除。留阳光与卡槽补空位。", &"leaf", &"target"],
		["等现身再爆发", "二阶段暴雪中的白色剪影免伤。看见本体重新现身再交爆发。", &"shield", &"wait"],
	],
	"savior": [
		["用路灯花护阵", "优先照到主要产阳与输出。熄灯祷告会打未被路灯花照到的植物。", &"lamp", &"light"],
		["光柱先打碎", "出现白色光柱先集火打碎它。别挪走被锁定的植物，否则会令光柱提前发作。", &"target", &"target"],
		["半血准备三路", "半血后救主分成三个各有 5 万生命的本体和分身。保留多路输出，别只守中路。", &"charge", &"split"],
	],
	"sky_duke": [
		["先打仲裁者", "仲裁者给身后的援军减伤。先集火仲裁者，再清被光场保护的敌人。", &"plane", &"target"],
		["见运输舰就拆", "运输舰会定点悬停，连续放出战斗机。趁它停住时优先打掉。", &"carrier", &"target"],
		["分散躲俯冲", "二阶段每 2 秒来一架自毁战斗机。分开摆主力，留阳光补被炸空的格子。", &"warning", &"spread"],
	],
	"john": [
		["主力分开摆", "撕裂重力会砸死落点植物，并伤到周围 3×3。分开摆主要产阳和输出。", &"target", &"spread"],
		["恒星来先缓种", "恒星会扫过同行植物。等它过去再补这一路，先靠其他路的输出撑住。", &"charge", &"sweep"],
		["狂暴后再打", "不足半血时约翰解除限制，转阶段期间不能受击。等他重新出招，再交爆发。", &"shield", &"wait"],
	],
}
## 小棋盘按七列三路读图，颜色与风险、预留位置相对应。
const COLUMNS := 7
## 纵向只画三个示意行，不声称本关实际行数。
const LANES := 3
## 机制造成的风险用朱砂色，蓝绿色指向应保留的植物位。
const DANGER := Color("ac5137")
## 安全位置及转移方向。
const SAFE := Color("577765")
## 暖色浅底上的棋盘线。
const GRID := Color("7c5c4685")
## 当前棋盘布局。
var _pattern: StringName = &"target"
## 当前危险或应对图记。
var _symbol: StringName = &"target"
## 箭头提示的周期相位，范围为 0 至 1。
var _phase := 0.0

## [param trial_id] 是独立试炼身份，[param description] 是新首领尚无手绘时可展开的正式情报。
static func for_trial(trial_id: String, description: String) -> Array:
	var rows: Array = GUIDES.get(trial_id, [
		["先搭好防线", "首领入场前有准备时间。先分开摆下产阳和关键输出。", &"leaf", &"spread"],
		["查看首领机制", description, &"book", &"target"],
	]).duplicate(true)
	for index: int in rows.size():
		rows[index][0] = DailyTrialDisplayText.field(trial_id, "tactic.%d.title" % index, str(rows[index][0]))
		rows[index][1] = DailyTrialDisplayText.field(trial_id, "tactic.%d.body" % index, str(rows[index][1]))
	return rows

## 示意图不参与指针拾取。
func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process(false)

## 显示 [param pattern] 的棋盘和 [param symbol] 的机制；只在变化时重开箭头。
func present(pattern: StringName, symbol: StringName) -> void:
	if _pattern == pattern and _symbol == symbol:
		return
	_pattern = pattern
	_symbol = symbol
	_phase = 0.0
	queue_redraw()

## [param enabled] 仅在打法页可见并且设置允许动效时为真。
func set_motion(enabled: bool) -> void:
	set_process(enabled)

## [param delta] 为渲染帧秒数，仅推进本页小棋盘。
func _process(delta: float) -> void:
	_phase = fposmod(_phase + delta / 1.55, 1.0)
	queue_redraw()

## 把危险区域、应保留的位置与箭头画成一张独立棋盘。
func _draw() -> void:
	var grid := Rect2(Vector2(21, 13), size - Vector2(42, 26)) # 留出图记与笔触内边距。
	var cell := grid.size / Vector2(COLUMNS, LANES) # 原画中的单格尺寸。
	var middle := grid.get_center().y # 主轨的基准纵坐标。
	var center := grid.position + Vector2(4.5, 1.5) * cell # 大多数技能瞄准的示意落点。
	var begin := Vector2(grid.position.x + cell.x * 1.4, middle) # 默认集火从靠家一侧发起。
	var finish := center - Vector2(25, 0) # 箭头不压住机制图记。
	var arrow_color := SAFE # 默认是应对方向。
	draw_rect(grid, Color("f1ddb0"))
	for lane: int in LANES: # 指定路的劣化区域与留空格。
		for column: int in COLUMNS: # x=0 的列靠近房子。
			var tint := _cell_tint(column, lane) # 只画有意义的可行动区域。
			if tint.a > 0.0:
				draw_rect(Rect2(grid.position + Vector2(column, lane) * cell, cell).grow(-2), tint)
	for division: int in range(COLUMNS + 1): # 从家门朝战场末端绘制列线。
		var x := grid.position.x + cell.x * division # 当前列线像素坐标。
		draw_line(Vector2(x, grid.position.y), Vector2(x, grid.end.y), GRID)
	for division: int in range(LANES + 1): # 战棋路之间的横线。
		var y := grid.position.y + cell.y * division # 当前横线像素坐标。
		draw_line(Vector2(grid.position.x, y), Vector2(grid.end.x, y), GRID)
	match _pattern:
		&"safe_two", &"lane":
			begin = Vector2(grid.end.x - 26, middle)
			finish = Vector2(grid.position.x + cell.x * 2.0 + 12, middle)
			arrow_color = DANGER
			draw_symbol(self, &"leaf", grid.position + Vector2(0.7, 1.5) * cell, 24, SAFE)
		&"safe_three":
			draw_symbol(self, &"leaf", grid.position + Vector2(1.2, 1.5) * cell, 24, SAFE)
			for lane: int in LANES: # 墓碑可在保护列外出现，不用冲锋箭头表示。
				var at := grid.position + Vector2(4.0 + lane, lane + 0.5) * cell # 示意三个不同的落点。
				draw_symbol(self, &"grave", at, 24, DANGER)
			return
		&"sweep":
			begin = Vector2(grid.end.x - 26, middle)
			finish = Vector2(grid.position.x + 26, middle)
			arrow_color = DANGER
			for lane: int in [0, 2]: # 恒星扫过一整路，应急输出放在旁路。
				draw_symbol(self, &"leaf", grid.position + Vector2(1.4, lane + 0.5) * cell, 24, SAFE)
		&"light":
			var lamp := grid.position + Vector2(3.5, 1.5) * cell # 光圈只表达照亮关系，格数不代表实战距离。
			var radius := 43.0 + sin(_phase * TAU) * 4.0 # 微弱的光圈呼吸，灯的位置始终固定。
			draw_circle(lamp, radius, Color("c48c383b"), true, -1, true)
			draw_circle(lamp, radius, Color("a675409a"), false, 2.0, true)
			draw_symbol(self, &"lamp", lamp, 28, SAFE)
			for offset: float in [-31.0, 31.0]: # 成对主力置于灯光范围内。
				draw_symbol(self, &"leaf", lamp + Vector2(offset, 8), 15, SAFE)
			return
		&"wave":
			begin = Vector2(grid.end.x - 27, middle - 13)
			finish = Vector2(grid.position.x + 33, middle - 13)
			arrow_color = DANGER
			_draw_arrow(finish + Vector2(0, 31), begin + Vector2(0, 31), DANGER)
		&"spread":
			finish = grid.position + Vector2(1.5, 0.5) * cell
			begin = center - Vector2(22, 0)
			draw_symbol(self, &"leaf", grid.position + Vector2(0.7, 2.5) * cell, 23, SAFE)
			draw_symbol(self, &"leaf", grid.position + Vector2(6.35, 0.5) * cell, 23, SAFE)
		&"wait":
			draw_arc(center, 27.0, -PI / 2.0, -PI / 2.0 + TAU * (1.0 - _phase), 38, DANGER, 2.6, true)
			if _phase < 0.56 and is_processing():
				arrow_color.a = 0.27
		&"split":
			for lane: int in LANES: # 三身分行显示，各路都要准备输出。
				var at := grid.position + Vector2(4.5, lane + 0.5) * cell # 对应一身的位置。
				draw_symbol(self, _symbol, at, 24, DANGER)
			_draw_arrow(begin, finish, SAFE)
			return
	_draw_arrow(begin, finish, arrow_color)
	if _pattern in [&"target", &"spread", &"wait"]:
		draw_circle(center, 25, Color("81472f26"), true, -1, true)
		draw_symbol(self, _symbol, center, 31, DANGER)

## 用 [param column]、[param lane] 给出格子的风险或空位提示；透明表示普通格。
func _cell_tint(column: int, lane: int) -> Color:
	if _pattern == &"safe_two" or _pattern == &"safe_three":
		var protected := 3 if _pattern == &"safe_three" else 2 # 靠房子受保护的列数。
		return Color("6a9a7f60") if column < protected else (Color("b95b3c36") if lane == 1 else Color.TRANSPARENT)
	if _pattern == &"spread":
		return Color("b95b3c55") if column in [3, 4, 5] else Color("6a9a7f34")
	if _pattern in [&"lane", &"wave"]:
		return Color("b95b3c47") if lane == 1 else Color.TRANSPARENT
	if _pattern == &"sweep":
		return Color("b95b3c55") if lane == 1 else Color("6a9a7f38")
	if _pattern == &"split" and column == 4:
		return Color("b95b3c55")
	if _pattern == &"target" and column == 4 and lane == 1:
		return Color("b95b3c70")
	return Color.TRANSPARENT

## 从 [param from] 到 [param to] 绘制静态方向和一枚沿轨移动的提示光斑。
func _draw_arrow(from: Vector2, to: Vector2, color: Color) -> void:
	var direction := (to - from).normalized() # 箭头主轴。
	var wing := direction.orthogonal() * 6.0 # 末端两笔的侧向宽度。
	var heel := to - direction * 12.0 # 箭头羽尖根部。
	draw_line(from, to, color, 2.0, true)
	draw_polyline(PackedVector2Array([heel + wing, to, heel - wing]), color, 2.1, true)
	if is_processing():
		var trace := color.lightened(0.32) # 循环两端淡去，避免光斑跳回出发点。
		trace.a *= sin(PI * _phase)
		draw_circle(from.lerp(to, _phase), 4.3, trace, true, -1, true)

## 在 [param item] 的绘制回调中，用 [param color] 在 [param at] 绘制 [param kind] 示意图记。
## [param span] 为期望边长，图记以 24 像素笔画为设计基准。
static func draw_symbol(item: CanvasItem, kind: StringName, at: Vector2, span: float, color: Color) -> void:
	item.draw_set_transform(at, 0, Vector2.ONE * (span / 24.0))
	match kind:
		&"flag":
			item.draw_line(Vector2(-8, -11), Vector2(-8, 11), color, 2.0, true)
			item.draw_colored_polygon(PackedVector2Array([Vector2(-7, -10), Vector2(10, -7), Vector2(4, -1), Vector2(-7, 0)]), color)
		&"grave":
			item.draw_colored_polygon(PackedVector2Array([Vector2(-8, 9), Vector2(-8, -4), Vector2(-5, -9),
				Vector2(5, -9), Vector2(8, -4), Vector2(8, 9)]), color)
			item.draw_line(Vector2(-11, 10), Vector2(11, 10), color, 2.0, true)
			item.draw_line(Vector2(0, -6), Vector2(0, 3), Color("ead2a4"), 1.5, true)
			item.draw_line(Vector2(-3, -3), Vector2(3, -3), Color("ead2a4"), 1.5, true)
		&"lamp":
			item.draw_line(Vector2(0, -9), Vector2(0, 11), color, 3.0, true)
			item.draw_circle(Vector2(0, -7), 5, color, false, 2, true)
			item.draw_line(Vector2(-10, -7), Vector2(-7, -7), color, 1.5, true)
			item.draw_line(Vector2(7, -7), Vector2(10, -7), color, 1.5, true)
		&"charge", &"wave":
			item.draw_polyline(PackedVector2Array([Vector2(9, -5), Vector2(-9, -5), Vector2(-4, -10)]), color, 2.3, true)
			item.draw_polyline(PackedVector2Array([Vector2(-9, 5), Vector2(9, 5), Vector2(4, 10)]), color, 2.3, true)
		&"shield":
			item.draw_colored_polygon(PackedVector2Array([Vector2(-9, -7), Vector2(0, -11), Vector2(9, -7),
				Vector2(7, 4), Vector2(0, 11), Vector2(-7, 4)]), color)
			item.draw_line(Vector2(0, -6), Vector2(0, 5), Color("ead2a4"), 1.5, true)
		&"plane":
			item.draw_colored_polygon(PackedVector2Array([Vector2(-11, 0), Vector2(-6, -2), Vector2(-2, -2),
				Vector2(2, -10), Vector2(5, -10), Vector2(4, -2), Vector2(8, -2), Vector2(10, -5), Vector2(12, -5),
				Vector2(11, 0), Vector2(12, 5), Vector2(10, 5), Vector2(8, 2), Vector2(4, 2),
				Vector2(5, 10), Vector2(2, 10), Vector2(-2, 2), Vector2(-6, 2)]), color)
		&"carrier":
			item.draw_colored_polygon(PackedVector2Array([Vector2(-12, -3), Vector2(-7, -7), Vector2(8, -7),
				Vector2(12, -3), Vector2(12, 2), Vector2(7, 5), Vector2(-7, 5), Vector2(-12, 2)]), color)
			item.draw_line(Vector2(-5, 7), Vector2(5, 7), color, 2.0, true)
			item.draw_line(Vector2(-6, -2), Vector2(6, -2), Color("ead2a4"), 1.5, true)
		&"ice":
			for axis: int in 3: # 三轴六芒冰裂。
				var ray := Vector2.from_angle(PI * axis / 3.0) * 11.0 # 穿过中心的主枝。
				item.draw_line(-ray, ray, color, 2.0, true)
		&"leaf":
			item.draw_colored_polygon(PackedVector2Array([Vector2(-8, 6), Vector2(-6, -3), Vector2(0, -8),
				Vector2(9, -9), Vector2(7, 1), Vector2(1, 7)]), color)
			item.draw_line(Vector2(-9, 10), Vector2(5, -4), color.darkened(0.22), 1.4, true)
		&"clock":
			item.draw_circle(Vector2.ZERO, 9, color, false, 2.0, true)
			item.draw_polyline(PackedVector2Array([Vector2(0, -6), Vector2.ZERO, Vector2(4, 2)]), color, 2.0, true)
		&"heart":
			item.draw_colored_polygon(PackedVector2Array([Vector2(0, -5), Vector2(-5, -9), Vector2(-10, -6),
				Vector2(-10, 0), Vector2(0, 10), Vector2(10, 0), Vector2(10, -6), Vector2(5, -9)]), color)
		&"warning":
			item.draw_polyline(PackedVector2Array([Vector2(-11, 9), Vector2(0, -10), Vector2(11, 9),
				Vector2(-11, 9)]), color, 2.0, true)
			item.draw_line(Vector2(0, -3), Vector2(0, 2), color, 1.9, true)
			item.draw_circle(Vector2(0, 5), 1.1, color, true, -1, true)
		&"book":
			item.draw_rect(Rect2(-8, -9, 16, 18), color, false, 2.0)
			item.draw_line(Vector2(-4, -5), Vector2(4, -5), color, 1.4, true)
			item.draw_line(Vector2(-4, 0), Vector2(3, 0), color, 1.4, true)
		_:
			item.draw_circle(Vector2.ZERO, 9, color, false, 1.7, true)
			item.draw_circle(Vector2.ZERO, 3, color, true, -1, true)
	item.draw_set_transform(Vector2.ZERO)
