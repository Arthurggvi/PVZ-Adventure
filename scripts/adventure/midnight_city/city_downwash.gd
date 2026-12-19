## 不日城雨幕与近地旋翼下洗。压力中心是航线在湿路上的投影，真实机身不参与这些效果。
extends Node2D

## 雨雾的可读性遮罩和本关实际种植面共享同一个投影契约。
const Deck := preload("res://scripts/adventure/midnight_city/city_deck_geometry.gd")

## 近地雾幕限定在压力中心附近，着色器只对这块区域求噪声。
const SPRAY_AREA: Rect2 = Rect2(-445.0, -112.0, 890.0, 214.0)
## 一张收据被卷起到下次出现之间的公路行程，单位为世界像素。
const PAPER_PERIOD: float = 2150.0
## 两股错开的外流在地面滚出不连续的水汽前锋。
const SPRAY_SHADER: Shader = preload("res://shaders/adventure/midnight_city/city_downwash_spray.gdshader")

## 跟随压力中心的低位水汽材质，和竖向雨线分别调光。
var _spray_material: ShaderMaterial = ShaderMaterial.new()
## 局部喷溅的裁切区，移出视口时由画布自动剔除。
var _spray: Polygon2D
## 街面被卷起的一张小收据。
var _paper: PaperSlip
## 当前收据动作周期，用来固定其离地时的位置。
var _paper_cycle: int = -2147483648
## 收据被吹离湿路的位置；升空后独立于移动的压力中心。
var _paper_origin: Vector2
## 抛出方向取决于气流开始时位于车道的哪一侧。
var _paper_side: float = 1.0


## 雨幕在远处，贴地水汽和收据在前；整个节点由关卡在关闭可选特效时隐藏。
func _ready() -> void:
	_spray_material.shader = SPRAY_SHADER
	_bind_deck_mask()
	_spray = _plane(SPRAY_AREA, _spray_material)
	_spray.name = "RoadMist"
	add_child(_spray)
	_paper = PaperSlip.new()
	_paper.name = "WindblownReceipt"
	_paper.visible = false
	add_child(_paper)


## 只更新实际种植面的梯形边界；两种雨雾原有的羽化宽度和内缩量由各自着色器保留。
func _bind_deck_mask() -> void:
	var far_left := Deck.grid_point(0, 0) # 远侧左角，所有坐标均为战斗画布像素。
	var far_right := Deck.grid_point(Deck.COLUMNS, 0) # 远侧右角。
	var near_left := Deck.grid_point(0, Deck.ROWS) # 近侧左角。
	var near_right := Deck.grid_point(Deck.COLUMNS, Deck.ROWS) # 近侧右角。
	_spray_material.set_shader_parameter("board_edges", Vector4(far_left.x, far_right.x, near_left.x, near_right.x))
	_spray_material.set_shader_parameter("board_y", Vector2(far_left.y, near_right.y))


## Same irradiance and current light-data textures as the three-dimensional
## road, vehicles and buildings; no separate district colour animation.
func bind_light_field(field: Texture2D,data: Texture2D) -> void:
	_spray_material.set_shader_parameter("road_irradiance",field)
	_spray_material.set_shader_parameter("scene_light_data",data)

## [param bounds] 为节点局部裁切矩形，[param surface] 为绘制这层雨或水汽的材质；返回新平面。
func _plane(bounds: Rect2, surface: ShaderMaterial) -> Polygon2D:
	var plane: Polygon2D = Polygon2D.new() # 全部光效使用世界位置取样，不读取主屏幕。
	plane.polygon = PackedVector2Array([bounds.position, Vector2(bounds.end.x, bounds.position.y),
		bounds.end, Vector2(bounds.position.x, bounds.end.y)])
	plane.material = surface
	return plane


## [param aircraft_ground] 是机底压力投影在道路上的世界坐标，[param strength] 在0到1间；
## [param distance] 是连续行程，[param spot] 为搜光落点，[param source] 是画外灯头，
## [param energy] 是灯手独立调节的灯强，亮灯之前不会在雨滴上生成白色反照。
func set_wind(aircraft_ground: Vector2, strength: float, distance: float, spot: Vector2, source: Vector2, energy: float, wetness: float = .32) -> void:
	if _spray == null:
		return
	var pressure: float = clampf(strength, 0.0, 1.0) # 材质中的清空雨眼、外吹雨线与喷溅共享压力强度。
	_spray.visible = pressure > 0.012
	if _spray.visible:
		_spray.position = aircraft_ground
		_spray_material.set_shader_parameter("travel", distance)
		_spray_material.set_shader_parameter("footprint", aircraft_ground)
		_spray_material.set_shader_parameter("strength", pressure)
		_spray_material.set_shader_parameter("spot", spot)
		_spray_material.set_shader_parameter("lamp_energy", energy)
		_spray_material.set_shader_parameter("water_available", wetness)
	_update_paper(aircraft_ground, pressure, distance)


## [param footprint] 为起风位置，[param strength] 控制升力，[param distance] 决定每一过街区的短暂起纸时刻。
func _update_paper(footprint: Vector2, strength: float, distance: float) -> void:
	var trip: float = (distance + 610.0) / PAPER_PERIOD # 动作周期只从确定的行程推导，暂停时也停止运动。
	var cycle: int = floori(trip) # 当前跨风单元，在首次出现时锁定路面的起点。
	var age: float = fposmod(trip, 1.0) / 0.32 # 约三分之一的周期有物体，其余留出干净的路面。
	if strength <= 0.21 or age >= 1.0:
		_paper.visible = false
		return
	if _paper_cycle != cycle:
		_paper_cycle = cycle
		_paper_side = 1.0 if footprint.x > 644.0 else -1.0
		_paper_origin = footprint + Vector2(_paper_side * 78.0, 7.0)
	var fade: float = smoothstep(0.0, 0.12, age) * (1.0 - smoothstep(0.74, 1.0, age)) # 收据离地后翻一面，接近地面时消失。
	_paper.visible = true
	_paper.position = _paper_origin + Vector2(_paper_side * (218.0 * age - 43.0 * age * age),
		-71.0 * sin(PI * age) * (0.6 + strength * 0.4) + 12.0 * age)
	_paper.rotation = _paper_side * (age * 5.6 + sin(age * 11.0) * 0.48)
	_paper.scale = Vector2(1.0, maxf(0.16, absf(cos(age * 11.5 + 0.6))))
	_paper.modulate.a = fade * strength * 0.70


## 小收据只有一个翻起的角，采用纸张受湿后的琥珀灰，远小于植物投射物。
class PaperSlip:
	extends Node2D

	## 绘制固定的折纸轮廓；运动交给节点的姿态和宽度。
	func _draw() -> void:
		draw_polygon(PackedVector2Array([Vector2(-6, -2.8), Vector2(2, -2.1), Vector2(6.6, -0.6),
			Vector2(4.0, 2.4), Vector2(-5.4, 1.3)]), PackedColorArray([
			Color("#a99b87"), Color("#cbc4ac"), Color("#8f867c"), Color("#9e9385"), Color("#b7b09e")]))
