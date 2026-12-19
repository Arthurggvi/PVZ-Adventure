## 不日城街口的高架铁路。桥和画廊用同一临街坐标，列车在桥上的独立轨道中运动。
extends Node2D

## 每隔两个画廊出现一段高架，其余街区能看见完整天际线。
const BLOCK_LENGTH: float = 3680.0
## 在世界零行程时从该横坐标起桥；跨度完全落在两座画廊之间。
const BRIDGE_START: float = 3172.0
## 两座边墩之间的水平投影宽度。
const BRIDGE_WIDTH: float = 910.0
## 同一临街平面的行程投影速度。
const STREET_PARALLAX: float = preload("res://scripts/adventure/midnight_city/city_projection.gd").STREET_SCALE
## 相机可见的世界宽度。
const VIEW_WIDTH: float = 1422.0
## 桥前缘左端的钢轨高度。
const TRACK_Y: float = 140.0
## 钢轨沿街向远处斜升，每个横向世界单位抬高的比例。
const TRACK_SLOPE: float = -0.046
## 单节列车车体长度，单位为世界像素。
const CAR_LENGTH: float = 175.0
## 两节车体之间可见的风挡联接器长度。
const COUPLER_LENGTH: float = 6.0
## 四节地下铁的车身、驾驶端和三处连接合计长度。
const TRAIN_LENGTH: float = CAR_LENGTH * 4.0 + COUPLER_LENGTH * 3.0
## 四节车厢的车窗从临街室内原画取样，使用本关已经加载的纹理。
const FACADE_ART: Texture2D = preload("res://assets/adventure/midnight_city/cinema/boulevard.webp")

## 高架实体按相邻整数街区放置，避免离屏回卷影响可见桥墩。
var _bridges: Array[ElevatedSpan] = []
## 最近一次输入的行程，供按世界坐标查询遮光。
var _travel: float = 0.0


## 一次创建相邻桥跨和共用的小面积灯晕。
func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var ramp: Gradient = Gradient.new() # 收紧的灯芯在高架下形成局部积光。
	ramp.offsets = PackedFloat32Array([0.0, 0.13, 0.36, 0.70, 1.0])
	ramp.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0.72), Color(1, 1, 1, 0.24), Color(1, 1, 1, 0.035), Color(1, 1, 1, 0)])
	var glow: GradientTexture2D = GradientTexture2D.new() # 两跨桥的灯具共用一个径向渐变。
	glow.width = 64
	glow.height = 64
	glow.fill = GradientTexture2D.FILL_RADIAL
	glow.fill_from = Vector2(0.5, 0.5)
	glow.fill_to = Vector2(1.0, 0.5)
	glow.gradient = ramp
	for slot: int in range(2): # 右移时一跨离开后，下一个整数街区沿同一轨迹进入。
		var bridge: ElevatedSpan = ElevatedSpan.new() # 每个实例的静态钢构、列车和灯具只生成一次。
		bridge.name = "ElevatedRailway%d" % slot
		bridge.glow = glow
		add_child(bridge)
		_bridges.append(bridge)
	set_travel(_travel)


## [param distance] 为道路累计行程；定位或暂停时不依赖额外时钟。
func set_travel(distance: float) -> void:
	_travel = distance
	var phase: float = fposmod(BRIDGE_START + distance * STREET_PARALLAX, BLOCK_LENGTH) # 公共街道坐标中的右侧高架。
	for slot: int in range(_bridges.size()): # 固定副本只在完全离屏后回卷。
		var bridge: ElevatedSpan = _bridges[slot] # 当前整数街区的实体。
		bridge.position.x = phase + float(slot - 1) * BLOCK_LENGTH
		bridge.visible = bridge.position.x <= VIEW_WIDTH + 40.0 and bridge.position.x + BRIDGE_WIDTH >= -40.0
		if bridge.visible:
			bridge.advance_train(distance)


## [param world_x] 为车台、演员或飞行器的世界横坐标。返回0至1的高架遮光量，
## 两端随桥厚柔和进出，桥下横梁与实际灯位明暗交替。
func shade_at(world_x: float) -> float:
	var x: float = fposmod(world_x - BRIDGE_START - _travel * STREET_PARALLAX + 34.0, BLOCK_LENGTH) - 34.0 # 桥左沿前后均保留柔和过渡区。
	var coverage: float = smoothstep(-34.0, 40.0, x) * (1.0 - smoothstep(BRIDGE_WIDTH - 42.0, BRIDGE_WIDTH + 32.0, x)) # 端部只部分盖住天空。
	var rib_distance: float = absf(fposmod(x - 32.0 + 56.0, 112.0) - 56.0) # 最近横梁到该采光点的距离。
	var rib: float = 1.0 - smoothstep(8.0, 35.0, rib_distance) # 承重横梁遮光比开放格栅强。
	var lamp_distance: float = absf(fposmod(x - 88.0 + 112.0, 224.0) - 112.0) # 暖灯间距与实体灯排一致。
	var lit: float = 1.0 - smoothstep(0.0, 46.0, lamp_distance) # 光池缓和钢构下的黑度。
	return coverage * (0.70 + 0.19 * rib - 0.19 * lit)


## 真实剖面的固定桥跨，用世界轴对齐的窗口给移动列车裁掉离开线路的部分。
class ElevatedSpan:
	extends Node2D

	## 桥下暖灯共享的径向网图。
	var glow: Texture2D
	## 车厢静态内容只移动位置，避免逐帧重画金属和车窗。
	var _train: SubwayCars
	## 桥下灯排的调制亮度与车厢经过的相位相连。
	var _lamps: SpacingLights

	## 后桥墩、列车、近侧钢梁依次落位，让列车穿过真实钢构。
	func _ready() -> void:
		var rear: SteelStructure = SteelStructure.new() # 节点后方的支柱和横向连接托件。
		rear.name = "RivetedPiers"
		add_child(rear)
		var opening: Control = Control.new() # 只裁车厢，轨道和支架仍可伸向两端路缘。
		opening.name = "TrackOpening"
		opening.mouse_filter = Control.MOUSE_FILTER_IGNORE
		opening.clip_contents = true
		opening.size = Vector2(BRIDGE_WIDTH, TRACK_Y + 8.0)
		add_child(opening)
		_train = SubwayCars.new()
		_train.rotation = atan(TRACK_SLOPE)
		opening.add_child(_train)
		var front: SteelStructure = SteelStructure.new() # 近侧轨枕遮住行驶的轮对下缘。
		front.name = "RivetedGirders"
		front.front = true
		add_child(front)
		_lamps = SpacingLights.new()
		_lamps.glow = glow
		add_child(_lamps)

	## [param distance] 为公路行程；与高架相加后，列车向与玩家相反的车流方向疾驶。
	func advance_train(distance: float) -> void:
		var nose: float = fposmod(distance * 0.53 + 210.0, BRIDGE_WIDTH + TRAIN_LENGTH + 360.0) # 一个跨次含有全车完全离桥的净空时间。
		var tail: float = nose - TRAIN_LENGTH # 车尾位置允许进入桥外，窗口会遮挡伸出线路的车体。
		_train.position = Vector2(tail, TRACK_Y + tail * TRACK_SLOPE - 54.0)
		_lamps.modulate.a = 0.90 + sin(nose * 0.032) * 0.10


## 后排钢柱与近侧双腹板通过前后两次静态绘制夹住列车所在的线路面。
class SteelStructure:
	extends Node2D

	## true 画前缘钢梁与防护栏；false 画后排和入地桥墩。
	var front: bool = false

	## 斜向线路在[param x]世界横坐标处的轨顶高度。
	func _rail(x: float) -> float:
		return TRACK_Y + x * TRACK_SLOPE

	## 只在入树时建立静态的梁柱、铆钉和护栏。
	func _draw() -> void:
		if front:
			_draw_girders()
			return
		for pier_x: float in [38.0, 419.0, 861.0]: # 三座细墩全部落在后侧人行道。
			var top: float = _rail(pier_x) + 31.0 # 中隔钢梁下方的支承高度。
			var foot: float = 388.0 # 固定道路边缘，透视只改变轨顶和远端柱长。
			# 后排柱和斜撑露出前排工字钢的宽度，让画面能读出桥底厚度。
			draw_line(Vector2(pier_x + 26, top - 15), Vector2(pier_x + 30, foot - 12), Color("#252635"), 8, true)
			draw_line(Vector2(pier_x + 28, top + 16), Vector2(pier_x + 4, top + 49), Color("#34313b"), 5, true)
			draw_polygon(PackedVector2Array([Vector2(pier_x - 9, top), Vector2(pier_x + 10, top),
				Vector2(pier_x + 7, foot - 9), Vector2(pier_x - 8, foot - 9)]),
				PackedColorArray([Color("#473a43"), Color("#191b25"), Color("#151820"), Color("#36303a")]))
			draw_line(Vector2(pier_x - 7, top + 3), Vector2(pier_x - 6, foot - 9), Color("#685254"), 1.7, true)
			draw_line(Vector2(pier_x + 5, top + 3), Vector2(pier_x + 4, foot - 9), Color("#2e303e"), 2, true)
			draw_line(Vector2(pier_x - 32, top + 1), Vector2(pier_x - 5, top + 33), Color("#34313c"), 6, true)
			draw_line(Vector2(pier_x + 35, top - 2), Vector2(pier_x + 5, top + 33), Color("#37313a"), 6, true)
			draw_rect(Rect2(pier_x - 19, foot - 9, 38, 7), Color("#34313b"))
			draw_rect(Rect2(pier_x - 21, foot - 3, 43, 4), Color("#1d1f26"))
		# 后缘与前缘通过成组横枕连接；负斜度让街口跨线的方向一眼可见。
		draw_line(Vector2(20, _rail(20) - 15), Vector2(BRIDGE_WIDTH + 18, _rail(BRIDGE_WIDTH) - 15), Color("#332d39"), 8, true)
		for joint: int in range(16): # 横枕按铁路方向等距布置。
			var x: float = 11.0 + 58.0 * float(joint) # 当前轨枕的临街投影位置。
			draw_line(Vector2(x, _rail(x) + 6), Vector2(x + 20, _rail(x + 20) - 16), Color("#47404a"), 4, true)

	## 近侧工字钢留出镂空格构，静态铆钉和窄暖高光表现细部厚度。
	func _draw_girders() -> void:
		var end: Vector2 = Vector2(BRIDGE_WIDTH, _rail(BRIDGE_WIDTH)) # 与斜向轨顶重合的右端。
		var start: Vector2 = Vector2(0, TRACK_Y) # 近端钢梁边界。
		draw_polygon(PackedVector2Array([start, end, end + Vector2(0, 10), start + Vector2(0, 10)]),
			PackedColorArray([Color("#6b5656"), Color("#44424b"), Color("#242530"), Color("#2f2932")]))
		draw_polygon(PackedVector2Array([start + Vector2(0, 31), end + Vector2(0, 31),
			end + Vector2(0, 37), start + Vector2(0, 37)]),
			PackedColorArray([Color("#51434b"), Color("#393641"), Color("#1a1b25"), Color("#29242b")]))
		for bay: int in range(16): # 腹板之间交替斜撑，保留可以透过灯窗的空间。
			var a: float = BRIDGE_WIDTH * float(bay) / 16.0 # 这一跨从此开始。
			var b: float = BRIDGE_WIDTH * float(bay + 1) / 16.0 # 下一吊点横坐标。
			var odd: bool = bay % 2 == 1 # 交替的斜撑在相邻节点对接。
			var p: Vector2 = Vector2(a, _rail(a) + (31.0 if odd else 8.0)) # 构件左端。
			var q: Vector2 = Vector2(b, _rail(b) + (8.0 if odd else 31.0)) # 构件右端。
			draw_line(p, q, Color("#342f38"), 5, true)
			draw_line(p - Vector2(0, 1.6), q - Vector2(0, 1.6), Color("#665057"), 1, true)
			draw_line(Vector2(a, _rail(a) - 12), Vector2(a, _rail(a) + 2), Color("#49434c"), 2, true)
			draw_circle(Vector2(a + 4, _rail(a) + 5), 1.2, Color("#a98b80"), true, -1, true)
		draw_line(start - Vector2(0, 12), end - Vector2(0, 12), Color("#62555a"), 1.4, true)
		draw_line(start - Vector2(0, 2), end - Vector2(0, 2), Color("#a79b95"), 1.8, true)
		draw_line(start + Vector2(0, 10), end + Vector2(0, 10), Color("#151722"), 3, true)


## 钨丝灯露在高架的底缘，光池以暖色散入钢梁之间。
class SpacingLights:
	extends Node2D

	## 共享柔光原画。
	var glow: Texture2D

	## 灯具间距、色温与shade_at里使用的照明位置对应。
	func _draw() -> void:
		for lamp: int in range(4): # 四只灯将一整跨分成几次掠过的节拍。
			var x: float = 88.0 + 224.0 * float(lamp) # 本地灯位。
			var y: float = TRACK_Y + x * TRACK_SLOPE + 38.0 # 灯具靠在钢梁下翼缘。
			draw_rect(Rect2(x - 8, y - 3, 16, 4), Color("#22202a"))
			draw_texture_rect(glow, Rect2(x - 24, y - 6, 48, 28), false, Color(1.0, 0.53, 0.29, 0.32))
			draw_line(Vector2(x - 5, y), Vector2(x + 5, y), Color("#f9bd81"), 1.6, true)


## 四节不锈钢列车；门、车窗、前照灯保持与车厢整体相同的运动。
class SubwayCars:
	extends Node2D

	## 静态车厢留出连接风挡，车窗取实景内光，薄高光只集中在车体折线和灯具上。
	func _draw() -> void:
		for car: int in range(4): # 车头位于运动方向最前方，最后一节提供后灯。
			var left: float = float(car) * (CAR_LENGTH + COUPLER_LENGTH) # 本节车厢在整列车中的起点。
			draw_rect(Rect2(left + 4, 45, CAR_LENGTH - 9, 6), Color("#21202a"))
			for axle_x: float in [25.0, CAR_LENGTH - 26.0]: # 两组轮对藏在近侧防护栏后方。
				draw_circle(Vector2(left + axle_x, 48), 6, Color("#181922"), true, -1, true)
			draw_polygon(PackedVector2Array([Vector2(left + 7, 2), Vector2(left + CAR_LENGTH - 9, 2),
				Vector2(left + CAR_LENGTH - 2, 8), Vector2(left + CAR_LENGTH, 40),
				Vector2(left + CAR_LENGTH - 5, 47), Vector2(left + 5, 47),
				Vector2(left, 40), Vector2(left + 1, 9)]), PackedColorArray([
				Color("#ad9691"), Color("#b1a2a0"), Color("#7a7681"), Color("#45434b"),
				Color("#625963"), Color("#55464e"), Color("#484049"), Color("#797079")]))
			draw_line(Vector2(left + 8, 6), Vector2(left + CAR_LENGTH - 8, 6), Color("#c8b5a9"), 1.4, true)
			draw_rect(Rect2(left + 3, 12, CAR_LENGTH - 7, 17), Color("#32303c"))
			for aperture: int in range(9): # 三扇双门夹六扇车窗，映出有开灯也有暗处的车厢室内。
				var wx: float = left + 7.0 + float(aperture) * 18.0 # 窗洞左侧在本节金属外壳上的位置。
				var door: bool = aperture % 3 == 1 # 每一组三个开口的中央为可开合的车门。
				var tint: Color = Color("#b5bebc") if (aperture + car) % 4 == 0 else Color("#e5c19e") # 钨丝与冷光分布在各车厢。
				var sample_x: float = 75.0 if (aperture + car) % 2 == 0 else 1718.0 # 临街图中两间不同色温、已有室内层次的窗洞。
				draw_texture_rect_region(FACADE_ART, Rect2(wx, 14, 14, 12), Rect2(sample_x, 176, 38, 39), tint)
				if door:
					draw_rect(Rect2(wx - 1, 11, 16, 32), Color("#42404b"), false, 1.0)
					draw_line(Vector2(wx + 7, 12), Vector2(wx + 7, 42), Color("#514953"), 1.1)
			for rib: int in range(3): # 冲压金属薄棱各保留一线冷光。
				var y: float = 33.0 + 3.0 * float(rib) # 侧板下半段的横向筋线。
				draw_line(Vector2(left + 5, y), Vector2(left + CAR_LENGTH - 5, y), Color("#91818a"), 0.85)
			if car < 3:
				draw_rect(Rect2(left + CAR_LENGTH, 13, COUPLER_LENGTH, 29), Color("#25212a"))
		# 前端采用暗舷窗和一组暖石英头灯，末车保留一对很小的红尾灯。
		draw_colored_polygon(PackedVector2Array([Vector2(TRAIN_LENGTH - 17, 9), Vector2(TRAIN_LENGTH - 5, 9),
			Vector2(TRAIN_LENGTH - 3, 27), Vector2(TRAIN_LENGTH - 15, 27)]), Color("#24232e"))
		draw_rect(Rect2(TRAIN_LENGTH - 10, 31, 6, 3), Color("#ffe8c3"))
		draw_rect(Rect2(3, 30, 4, 3), Color("#e16c66"))
