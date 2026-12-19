## 丑小狸的双机位换片器。舞台原画按靴底定位，特写原画按唇线定位，共用同一张口型表。
extends Sprite2D

## 一侧八张。膝先收，腰带随鼓点坐实，燕尾和坠子迟两格回摆。两脚的鞋底不换位置。
## 麦克风手与眼睛留在中间，叉腰手跟着承重那条腿走。黑袜着力时另画一对合眼。
const GROOVE := [
	&"rock1", &"rock2", &"rock3", &"rock4", &"rock5", &"rock6", &"rock7", &"rock8",
	&"rock9", &"rock10", &"rock11", &"rock12", &"rock13", &"rock14", &"rock15", &"rock16",
]
## 在台上、倒影、银幕与压轴第一幕通用的舞步原画页。
const DANCE_SHEET := 20
## 合脚起跳、转身、假递麦。原画嘴形只参与无词表演。
const REVUE_SHEET := 21
## 足底、口部与每张原画的等身高度。
const Drawings := preload("res://scripts/adventure/carnival/pose_book.gd")
## 站姿、表演和移动的原画路径。页序与摄影表保持一致，脚本本身不持有图集。
const COSTUME := [
	"res://assets/adventure/carnival/cast/turnaround.webp",
	"res://assets/adventure/carnival/cast/stage.webp",
	"res://assets/adventure/carnival/cast/movement.webp",
	"res://assets/adventure/carnival/cast/business.webp",
	"res://assets/adventure/carnival/cast/overtime.webp",
	"res://assets/adventure/carnival/cast/footwork.webp",
	"res://assets/adventure/carnival/cast/station.webp",
	"res://assets/adventure/carnival/cast/stairs.webp",
	"res://assets/adventure/carnival/rush/springboard.webp",
	"res://assets/adventure/carnival/rush/grandstand.webp",
	"res://assets/adventure/carnival/rush/breach.webp",
	"res://assets/adventure/carnival/rush/dirge.webp",
	"res://assets/adventure/carnival/rush/storm.webp",
	"res://assets/adventure/carnival/rush/wires.webp",
	"res://assets/adventure/carnival/rush/bid.webp",
	"res://assets/adventure/carnival/rush/citation.webp",
	"res://assets/adventure/carnival/rush/brides.webp",
	"res://assets/adventure/carnival/rush/polling.webp",
	"res://assets/adventure/carnival/rush/seltzer.webp",
	"res://assets/adventure/carnival/rush/baton.webp",
	"res://assets/adventure/carnival/rush/shufflebar.webp",
	"res://assets/adventure/carnival/rush/skipjack.webp",
]
## 演播室的独立表情帧，每格保留头饰的出血。
const FACES_PATH := "res://assets/adventure/carnival/cast/closeups.webp"
## 六幅重音原画。整张脸、下颌、颈部与发梢一起换形，原画里直接画了极端开口。
var _peaks := load("res://assets/adventure/carnival/cast/accents.webp") as Texture2D
## 有手持道具的六个插入镜头，24 起编号。亲吻、吹口哨及捧腹的嘴形保留手画轮廓。
var _inserts := load("res://assets/adventure/carnival/cast/inserts.webp") as Texture2D
## 右上、右下的原画局部坐标包含在每格 512 像素的画布内。
const INSERT_LIPS := [
	Vector4(324,310,23,0.98), Vector4(372,273,-8,0), Vector4(336,323,17,0),
	Vector4(310,344,-8,1.03), Vector4(336,261,5,0), Vector4(335,338,-10,0.96),
]
## 各张极端表情的眼口构图中心，按每张 512 像素原画的局部坐标量取。
const FOCUS := [Vector2(321,212),Vector2(316,273),Vector2(310,306),
	Vector2(293,365),Vector2(301,271),Vector2(316,319)]
## 每个近景的嘴心、旋转角与脸部相对尺寸。干呕时手覆盖嘴。
const MOUTHS := [
	Vector4(324,324,15,1), Vector4(324,324,15,1), Vector4(330,330,27,0.94),
	Vector4(311,300,8,1), Vector4(324,247,5,1), Vector4(336,329,4,1),
	Vector4(366,234,4,1.13), Vector4(341,306,3,0.97), Vector4(338,333,0,0.84),
	Vector4(326,399,-5,0.81), Vector4(354,295,9,1.18), Vector4(341,332,-3,1),
	Vector4(335,397,0,0), Vector4(317,270,12,0.9), Vector4(291,321,19,0.95),
	Vector4(368,265,5,0.97), Vector4(303,372,3,0.74), Vector4(394,303,-30,0.83),
]
## 手绘的闭口、各韵母、齿音、大笑、吼叫、咬牙、惊讶、哭腔与下撇嘴。
const LIPS := preload("res://assets/adventure/carnival/cast/lips.svg")
## 演员每套原画的独立材质，防止两路视频串音。
var _paint := ShaderMaterial.new()
## 当前画格的足底换算比，特写不使用。
var unit := 1.0
## 左右靴尖投在地面的横坐标与半宽。闭合的靴底合用一块，悬空时另画散影。
var soles := Vector4.ZERO
## 当前全身姿势；空名表示本机位使用面部片。
var pose: StringName
## 特写的表情号；负数表示实景。
var face := -1
## 确实在喊叫的手绘大开口，可以保留原画下颌和犬齿。
var _shout := false
## 原画自带开口时，休止也需要闭口片。
var _must_close := false
## 上一曝光的嘴型，切原画时作废。
var _previous := -1
## 演员与转播机共享场景批次准备的表情。
var _faces := load(FACES_PATH) as Texture2D
## 本场图集的引用。台上演员和延迟倒影共享同一数组，随最后一个镜头退出释放。
var costume := take_sheets(COSTUME)

## 台上逆光只照全身机位。[param amount] 是落靴或抬臂时转过来的照度。
func light(amount: float) -> void:
	_paint.set_shader_parameter(&"footlight",amount)

## [param paths] 只保存按页码排列的路径。正式转场已按批准备图集，直开也在装台时一次取齐。
static func take_sheets(paths: Array) -> Array[Texture2D]:
	var sheets: Array[Texture2D] = [] # 不在脚本静态成员上持有贴图。
	for path: String in paths: # 页码与摄影表的索引严格一致。
		sheets.append(load(path) as Texture2D)
	return sheets

## 设置换片所需的源图和材质，保留切片外的透明边。
func _init() -> void:
	centered = false
	region_enabled = true
	region_filter_clip_enabled = true
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_paint.shader = preload("res://scripts/adventure/carnival/lips.gdshader")
	_paint.set_shader_parameter(&"mouth_sheet", LIPS)
	_paint.set_shader_parameter(&"complexion", Color("ffdad6"))
	material = _paint

## [param beat] 是唱针的小数拍，弱奏 [param easy] 时半速换脚。每两小节眯一次眼。
## 以乐句零点而非上一格来算，跨过弱起或暂停后，不用追回一串连跳的画格。
func groove(beat: float, easy := false) -> StringName:
	var tick := floori(fposmod(beat,8.0)*8.0) # 负拍也沿用同一轮十六格。
	var cell := (tick >> 1 if easy else tick)%16 # 选卡或弱奏每四拍往返一次。
	if tick>=32 and cell in [8,9] and (easy or tick>=56):
		return &"sly1" if cell==8 else &"sly2"
	return GROOVE[cell]

## 以足底为局部零点换到 [param key]。读表缩放到统一的 [param height] 像素等身高度。
func body(key: StringName, height: float) -> void:
	var cel: Array = Drawings.POSES[key] # 台上动作的原画定位信息。
	fit(key,height,cel,costume[cel[0]])

## 将 [param ink] 的画格 [param cel] 按靴底、唇心及等身高 [param height] 安装。
## [param key] 为当前动作名，供舞台与棋盘的换片器共用，同一幅重复曝光只换倍率。
func fit(key: StringName, height: float, cel: Array, ink: Texture2D) -> void:
	unit = height / float(cel[3])
	if key == pose:
		return
	pose = key
	face = -1
	texture = ink
	region_rect = cel[1]
	offset = -cel[2]
	soles = cel[6]
	var lip: Vector4 = cel[4] # 全身原画里的原始口部。
	var radius := Vector2(lip.z,lip.w) # 从原稿量出的两向半径，与后铺的唇片大小分开。
	var span := clampf(lip.z*3.16,0.034*cel[3],0.073*cel[3]) # 唇片内墨线只占画格宽度的三分之一到一半。
	if lip.z<0.012*cel[3]:
		span = minf(span,lip.z*3.8)
	var stretch := minf(span,8.7+2.38*lip.w) # 压低下颏的微笑原画不应张口到领口。
	if key in [&"lift",&"bend",&"crouch",&"peep",&"squint",&"fire",&"bloop1",&"sweep1",&"sweep3",&"gulp2"]:
		stretch *= 0.72
	if key in [&"left",&"right",&"squint"]:
		span *= 0.79
	_must_close = lip.w>=5.1 or key in [&"peep",&"bloop1",&"gulp2"]
	_shout = lip.w>7.32 and key not in [&"bunny3",&"carrot2",&"jack4",&"beaufort2"]
	_attach(Vector2(lip.x,lip.y),radius,Vector2(span,stretch),cel[5],lip.z>0.0)

## 切到编号 [param index] 的特写。[param accent] 在表演指定的重拍换整张脸，其余每字由嘴片演奏。
func portrait(index: int, accent := false) -> void:
	var exposure := index+12 if accent and index in [6,7,8,9,10,11] else index # 不以调色、裁图模拟下颌拉伸。
	if exposure == face:
		return
	face = exposure
	pose = &""
	if exposure>=18 and exposure<24:
		var impact := exposure-18 # 重音和原片一一对应。
		texture = _peaks
		material = null
		region_rect = Rect2(impact%3*568,floori(impact/3.0)*536,568,536)
		offset = -FOCUS[impact]-Vector2(28,12)
		return
	var insert := index>=24 # 道具特写与普通特写使用相同分栏。
	var local := index-24 if insert else index # 在各自表内的编号。
	texture = _inserts if insert else _faces
	region_rect = Rect2(local % 3 * 568, floori(local / 3.0) * 536, 568, 536)
	var map: Vector4 = INSERT_LIPS[local] if insert else MOUTHS[local] # 对应口线、俯仰与透视修正。
	var mouth := Vector2(map.x + 28, map.y + 12) # 图集中包括帽尖出血。
	offset = Vector2(-mouth.x + 41, -mouth.y + 58)
	if index in [6, 10, 15, 25, 28]:
		offset += Vector2(8, -26)
	elif index == 9:
		offset.y += 8.0
	_must_close = false
	_shout = false
	var mask := Vector2(22.0,7.53) # 银幕头像的封闭唇线。手帕和发丝贴近嘴边时缩短蒙版。
	if index==13:
		mask = Vector2(20.5,10.6)
		mouth += Vector2(0,1.7)
	elif index==27:
		mask = Vector2(26,8.3)
	elif index in [7,8,9,11,16,17]:
		mask = Vector2(13.4,5.76)
	var scale_xy := Vector2(104,88) # 近景保留大小不变的下颏轮廓。
	if index==9:
		scale_xy = Vector2(70,50)
	elif index==29:
		scale_xy = Vector2(82,61)
	elif index==10:
		scale_xy = Vector2(101,73)
	elif index==16:
		scale_xy = Vector2(88,82)
	_attach(mouth,mask,scale_xy*map.w,map.z,map.w>0.0)

## 配准 [param center] 的原画嘴，用 [param mask] 遮盖。旋转 [param degrees] 度后铺上 [param size] 的新口片。
## [param allowed] 为假时背身、低头或遮嘴，只画原片。
func _attach(center: Vector2, mask: Vector2, size: Vector2, degrees: float, allowed: bool) -> void:
	material = _paint if allowed else null
	_previous = -1
	if not allowed:
		return
	var p := region_rect.position + center # 位置转换到整张图集。
	_paint.set_shader_parameter(&"seal", Vector4(p.x,p.y,mask.x,mask.y))
	_paint.set_shader_parameter(&"angle", deg_to_rad(degrees))
	_paint.set_shader_parameter(&"size_px", size)
	_paint.set_shader_parameter(&"closeup", face >= 0)
	speak(0, face)

## 将 [param mark] 里登记的绝对唇心和遮口范围带入已装片的特写机。[param extent] 用原画像素，
## [param tilt] 是顺时针角度。没有嘴片的插图由摄影机直接播原画。
func insert(mark: Vector4, extent: float, tilt: float) -> void:
	face = 30
	_must_close = false
	_shout = false
	var shift := Vector2(mark.x,mark.y)-region_rect.position # 转成当前这一幅的内坐标。
	_attach(shift,Vector2(mark.z,mark.w),Vector2.ONE*extent,tilt,true)

## 在同一音素 [param vowel] 上依 [param expression] 换口型。舞台的 [param accent] 与特写共用同一拍。
func speak(vowel: int, expression: int, accent := false) -> void:
	if material == null:
		return
	# 只有整脸变形、手挡嘴和运动中的冲击帧保留整幅原画。迎宾、笑骂和擦泪的长停格仍逐字收口。
	var full_open := _must_close and (accent or (_shout and vowel==1) or pose in [ # 大开口原画和不能用唇片的姿势。
		&"snap", &"cackle", &"throw", &"slap", &"rise", &"leap", &"send",
		&"indignant", &"placate", &"vouch", &"dare2",
		&"swish4", &"swingto1", &"swingto2", &"swingto3", &"cadence2", &"cadence3",
		&"sprint1", &"sprint2", &"sprint3", &"sprint4", &"drive1", &"drive2", &"kick1", &"kick2",
	])
	if full_open:
		if _previous != -2:
			_paint.set_shader_parameter(&"drawing", false)
			_previous = -2
		return
	var frame_id := vowel # 0 休止，1 主开口，2–6 窄韵、圆唇和唇齿。
	if expression in [4, 13]:
		frame_id = [12,14,13,3,15,5,13][vowel]
	elif expression in [7, 8]:
		frame_id = [12,10,13,3,14,5,13][vowel]
	elif expression in [9, 10, 29]:
		frame_id = [9,8,9,3,15,5,13][vowel]
	elif expression in [11, 16]:
		frame_id = [12,11,13,3,14,5,13][vowel]
	elif vowel == 1:
		match expression:
			3, 6, 24, 27: frame_id = 7
	if _previous == frame_id:
		return
	_previous = frame_id
	_paint.set_shader_parameter(&"frame", float(frame_id))
	_paint.set_shader_parameter(&"drawing", _must_close or frame_id > 0)
