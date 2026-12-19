## 米露的水彩信笺。保留原生掀盖、蜡裂和抽纸的三维投影，在同一纸张空间展开画翼并落款。
extends "res://scripts/adventure/skills/rainy_postman_letter_art.gd"

## 水粉图集和画笔。
const Paint := preload("res://scripts/adventure/skills/city_life/miro_paint.gd")
## 短音和高光。
const Fx := preload("res://scripts/adventure/skills/city_life/field.gd")
## 开蜡时只蘸一次颜料。
var _inked := false

## 在原始纸张纹理准备好后启用画材的远近过滤。
func _ready() -> void:
	super()
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS

## [param progress] 沿用原作的开信进度；在第一笔落款时发声。
func paint(progress: float) -> void:
	super(progress)
	if not _inked and progress >= 0.30:
		_inked = true
		Fx.sound(self, "bristle", -5.0, 1.21)

## 不更换当前纸面变换。在 [param pos] 附近把图格 [param cell] 以 [param size]、[param angle] 和 [param alpha] 绘入信件局部空间。
## [param pivot] 是原画格内的铰点，负宽度镜像另一边。
func _print_art(cell: int, pos: Vector2, size: Vector2, angle: float, alpha: float, pivot: Vector2 = Vector2(256, 256)) -> void:
	if alpha < 0.005:
		return
	var origin := Vector2(cell % 3, floori(cell / 3.0)) * 512.0 # 图集内的逻辑格首点。
	var region: Rect2 = Fx.FRAMES[cell] # 实际带保护边的取样区域。
	var points := PackedVector2Array() # 随角度转动的四边。
	var uvs := PackedVector2Array() # 与纸面投影无关的图集坐标。
	for corner: Vector2 in QUAD_UV: # 逐角装配，避免清除父层的信封变换。
		var pixel := region.position + corner * region.size # 图集绝对像素。
		points.append(pos + ((pixel - origin - pivot) * size / 512.0).rotated(angle))
		uvs.append(pixel / Paint.SHEET.get_size())
	draw_primitive(points, PackedColorArray([Color(Color.WHITE, _opacity * alpha)]), uvs, Paint.SHEET)

## [param lift]、[param pinch] 与 [param ink] 取自开蜡、抽纸及落款时点。两翼跟随信封自身的转向。
func _draw_halo(lift: float, pinch: float, ink: float) -> void:
	draw_texture_rect(_glow, Rect2(-370, -286, 740, 477), false, Color(Paint.INDIGO, 0.74 * _opacity))
	draw_texture_rect(_glow, Rect2(-308, -245 - 94 * lift, 616, 422), false, Color(Paint.PEARL, (0.27 + 0.28 * ink) * _opacity))
	var arc := smoothstep(0.06, 0.63, _time) # 画环随纸张翻起。
	_print_art(5, Vector2(6, -46), Vector2(562, 412) * (0.73 + arc * 0.25), -1.6 + arc * 2.91, 0.78 * arc)
	for side: int in [-1, 1]: # 在封口内侧下方装上羽翼，两根铰点投影与背纸重合。
		var pos := _project(Vector3(side * (HALF_WIDTH - 31), 9, -13)) # 连接处被信封遮住。
		var beat := 0.63 + 0.36 * sin(0.21 + _time * 12.42) - 0.29 * lift # 印章碎裂时向上振翅。
		var span := 142.0 + 55 * lift + 22 * pinch # 纸张抽出时展开。
		_print_art(3, pos, Vector2(side, 0.94) * span, side * beat, 1.0, Paint.ROOT)

## 贴在兜面上的水彩远山和近景绣球随四个实际角点转动；不跨过信口折痕。
func _draw_address() -> void:
	var points := PackedVector2Array() # 内缘小幅缩进，下方留出真实航空条纹。
	var uvs := PackedVector2Array() # 仅从画材信封中取无印章的山脊。
	var colors := PackedColorArray() # 从纸色渐变到山脊的蓝紫。
	for corner: Vector2 in QUAD_UV: # 顶边完全透明避免出现剪贴痕迹。
		points.append(_project(Vector3(284 * corner.x - 142, 4 + 59 * corner.y, 16)))
		uvs.append((Vector2(1084, 327) + corner * Vector2(393, 63)) / Paint.SHEET.get_size())
		colors.append(Color(Color.WHITE, corner.y * _opacity))
	draw_primitive(points, colors, uvs, Paint.SHEET)
	_print_art(4, _project(Vector3(-103, 26, 18)), Vector2(65, 58), -0.13, 0.98)
	_print_art(4, _project(Vector3(110, 26, 17)), Vector2(39, 36), 0.7, 0.87)

## [param lift] 对准弯曲画纸的右页，颜料随 [param ink] 晕开，最后由真笔尖提笔。
func _draw_leaf_stamp(lift: float, ink: float) -> void:
	var at := _project(_leaf(0.52, 0.41, lift)) # 印花锚点贴在真实信纸上。
	_print_art(4, at, Vector2(75, 73) * (0.66 + ink * 0.34), -0.51 + 0.80 * ink, ink)
	var u := smoothstep(0.57, 0.89, _time) # 从花枝根部画到花心，再抬笔。
	var tip := at + Vector2(-23 + 47 * u, 27 - sin(u * 2.24) * 38) # 保持笔尖在花束内。
	_print_art(1, tip, Vector2.ONE * 141, 0.47 + u * 0.32, Fx.gate(_time, 0.55, 0.67, 0.82, 0.97), Paint.TIP)

## [param lift] 和 [param ink] 让碎蜡退开后，星点和颜料顺着翼尖抛出。
func _draw_splinters(lift: float, ink: float) -> void:
	var t := smoothstep(0.31, 0.97, _time) # 只在抽出画纸后飞散。
	for i: int in 13: # 同一批短笔迹不覆盖中央画纸。
		var ray := Vector2.from_angle(i * 2.399 + 0.34 * t) # 错开多个发散方向。
		var pos := Vector2(0, -53 * lift) + ray * Vector2(241, 168) * (0.76 + t * 0.54) # 沿着两翼外侧飞行。
		var power := _opacity * sin(t * PI) * (0.79 + 0.21 * ink) # 退场不残留。
		if power > 0.01:
			Fx.glint(self, pos, (7 + i % 4 * 4) * power, Color(Paint.PEARL, power), i + t)
