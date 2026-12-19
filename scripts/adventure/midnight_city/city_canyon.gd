## 不夜城巨构城市：路线空间、分层建筑与统一的路面/主体照明取样。
extends Node2D

const CityProjection = preload("res://scripts/adventure/midnight_city/city_projection.gd")
const CURB_Y: float = CityProjection.CURB_Y
const VIEW_WIDTH: float = CityProjection.VIEW.x
## 统一路程投影：所有临街资产、灯源及道路使用相同相位。
const STREET_PARALLAX: float = CityProjection.STREET_SCALE
const STREET_WIDTH: float = 4096.0
const STREET_PITCH: float = STREET_WIDTH
const HORIZON_PARALLAX: float = CityProjection.FAR_SCALE
const HORIZON_WIDTH: float = 2048.0
const SCREEN_SIZE := Vector2(310.0, 174.375)
const SCREEN_Y: float = 122.0
const GALLERY_SPACING: float = 2048.0
const FIRST_GALLERY_X: float = 816.0
const ART_ROOT: String = "res://assets/adventure/midnight_city/urban/"
const LAYER_SHADER: Shader = preload("res://shaders/adventure/midnight_city/urban_layer.gdshader")
const STREET_EMISSION: Texture2D = preload("res://assets/adventure/midnight_city/urban/street_emission.webp")
const FAR_EMISSION: Texture2D = preload("res://assets/adventure/midnight_city/urban/far_emission.webp")
const STREET_LIGHT: Texture2D = preload("res://assets/adventure/midnight_city/urban/street_light.webp")
const GALLERY_ART: Texture2D = preload("res://assets/adventure/midnight_city/cinema/gallery_after_hours.webp")

## 各层以固定画面区域采样连续世界坐标；不在可见区随机换楼。
var _layers: Array[ShaderMaterial] = []
var _speeds: PackedFloat32Array = PackedFloat32Array([HORIZON_PARALLAX, CityProjection.MIDDLE_SCALE, STREET_PARALLAX, CityProjection.NEAR_SCALE])
var _widths: PackedFloat32Array = PackedFloat32Array([2048.0,3072.0,4096.0,4096.0])
var _galleries: Array[GalleryFront] = []
var _light_image: Image
var _travel: float = 0.0
var _speed: float = 420.0

func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_light_image = STREET_LIGHT.get_image()
	# 远端天幕、巨型塔楼、临街建筑及高速近景。
	_add_layer("far", 2048.0, 600.0, CURB_Y, 0.0, 0, 0.40, 0.66, 0.52)
	_add_layer("middle",3072.0,680.0,CURB_Y,0.0,1,0.58,0.90,0.92)
	_add_layer("street",4096.0,760.0,CURB_Y,0.0,2,0.98,0.96,0.19)
	# 近景最低可见处为种植区下方：不遮挡植物、子弹或点击目标。
	_add_layer("near",4096.0,160.0,850.0,708.0,28,1.0,1.10,0.25)
	for slot: int in range(2):
		var gallery := GalleryFront.new()
		gallery.name = "GalleryFacade%d" % slot
		gallery.z_index = 3
		add_child(gallery)
		_galleries.append(gallery)
	set_travel(_travel)

func _add_layer(id: String, width: float, height: float, ground: float, top: float,
		depth: int, trans: float, emission: float, haze: float) -> void:
	var mat := ShaderMaterial.new()
	mat.shader = LAYER_SHADER
	mat.set_shader_parameter("facade_base", load(ART_ROOT + id + "_base.webp"))
	mat.set_shader_parameter("facade_emission", load(ART_ROOT + id + "_emission.webp"))
	mat.set_shader_parameter("facade_glow", load(ART_ROOT + id + "_glow.webp"))
	mat.set_shader_parameter("street_light", STREET_LIGHT)
	mat.set_shader_parameter("strip_width", width)
	mat.set_shader_parameter("art_height", height)
	mat.set_shader_parameter("ground_y", ground)
	mat.set_shader_parameter("transmission", trans)
	mat.set_shader_parameter("emission_gain", emission)
	mat.set_shader_parameter("haze_gain", haze)
	mat.set_shader_parameter("is_sky", id == "far")
	mat.set_shader_parameter("is_street", id == "street")
	var surface := Polygon2D.new()
	surface.name = "Urban_" + id
	surface.z_index = depth
	surface.polygon = PackedVector2Array([Vector2(-2,top),Vector2(VIEW_WIDTH+2,top),
		Vector2(VIEW_WIDTH+2,ground),Vector2(-2,ground)])
	surface.material = mat
	add_child(surface)
	_layers.append(mat)

## FX OFF 只关闭额外散射/快门采样；城市几何、灯窗与视差不消失。
func set_reduced(reduced: bool) -> void:
	for mat: ShaderMaterial in _layers:
		mat.set_shader_parameter("reduced", reduced)

func set_speed(speed: float) -> void:
	_speed = speed

func set_overflight(ground: Vector2, strength: float, angle: float, spot: Vector2, light: float) -> void:
	if _layers.size() < 3:
		return
	var mat := _layers[2]
	mat.set_shader_parameter("overflight_center", ground)
	mat.set_shader_parameter("overflight_power", strength)
	mat.set_shader_parameter("overflight_angle", angle)
	mat.set_shader_parameter("wall_spot", spot)
	mat.set_shader_parameter("wall_light", light)

func set_travel(distance: float) -> void:
	_travel = distance
	if _layers.is_empty():
		return
	var street_phase := get_street_phase()
	for i: int in range(_layers.size()):
		_layers[i].set_shader_parameter("phase", CityProjection.phase(distance,_speeds[i],_widths[i]))
		_layers[i].set_shader_parameter("street_phase", street_phase)
	# 固定虚拟快门长度，按屏幕速度派生；无全屏模糊。
	_layers[3].set_shader_parameter("blur_pixels", minf(6.5, _speed * _speeds[3] * 0.008))
	var phase := fposmod(FIRST_GALLERY_X + street_phase, GALLERY_SPACING)
	for slot: int in range(_galleries.size()):
		var gallery := _galleries[slot]
		gallery.position = Vector2(phase + float(slot - 1) * GALLERY_SPACING, SCREEN_Y)
		gallery.visible = gallery.position.x < VIEW_WIDTH + 42.0 and gallery.position.x + SCREEN_SIZE.x > -42.0

func get_street_phase() -> float:
	return CityProjection.phase(_travel,STREET_PARALLAX,STREET_PITCH)

func get_horizon_offset() -> float:
	return CityProjection.phase(_travel,HORIZON_PARALLAX,HORIZON_WIDTH)

func get_middle_offset() -> float:
	return CityProjection.phase(_travel,CityProjection.MIDDLE_SCALE,3072.0)

## [param world_x] 世界横坐标；与 GPU 使用同一周期光场，返回线性插值色。
func get_light_at(world_x: float) -> Color:
	if _light_image == null:
		return Color.BLACK
	var n := _light_image.get_width()
	var sample_x := fposmod(world_x - get_street_phase(), STREET_PITCH) / STREET_PITCH * float(n) - 0.5
	var i := floori(sample_x)
	return _light_image.get_pixel(posmod(i,n),0).lerp(_light_image.get_pixel(posmod(i+1,n),0), sample_x-float(i))

func get_hero_screens() -> Array[Rect2]:
	var screens: Array[Rect2] = []
	for gallery: GalleryFront in _galleries:
		if gallery.visible:
			screens.append(gallery.global_transform * Rect2(Vector2.ZERO,SCREEN_SIZE))
	return screens

## 真实挂点随建筑一起行驶；广告画面与实时捕获共用同一立面。
class GalleryFront extends Node2D:
	func _draw() -> void:
		var w := SCREEN_SIZE.x
		var h := SCREEN_SIZE.y
		draw_colored_polygon(PackedVector2Array([Vector2(-9,-8),Vector2(w,-8),Vector2(w+36,-23),Vector2(27,-23)]),Color("#41333a"))
		draw_colored_polygon(PackedVector2Array([Vector2(w,-8),Vector2(w+36,-23),Vector2(w+36,h-15),Vector2(w,h+7)]),Color("#201c26"))
		draw_rect(Rect2(-8,-8,w+8,h+16),Color("#17161d"))
		draw_line(Vector2(-8,-8),Vector2(w,-8),Color("#8c6255"),1.2)
		draw_texture_rect(GALLERY_ART,Rect2(Vector2.ZERO,SCREEN_SIZE),false)
		draw_polygon(PackedVector2Array([Vector2(w,0),Vector2(w+36,-15),Vector2(w+36,h-15),Vector2(w,h)]),
			PackedColorArray([Color("#b8a5b4"),Color("#81788a"),Color("#82778c"),Color("#ac9aaa")]),
			PackedVector2Array([Vector2(0.85,0),Vector2(1,0),Vector2(1,1),Vector2(0.85,1)]),GALLERY_ART)
		draw_rect(Rect2(-10,h+9,w+15,8),Color("#26232c"))
		draw_line(Vector2(-8,h+9),Vector2(w,h+9),Color("#a66d54"),1.0)
