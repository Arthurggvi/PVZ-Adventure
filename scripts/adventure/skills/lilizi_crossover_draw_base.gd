## 原作表现共用的小型绘制基类。所有贴图按事件读取，禁止静态全局预加载。
extends Control
const ROOT: String = "res://assets/adventure/ui/player/crossover/"
const ASSETS: Dictionary = {
	&"tower": ["tower", "isaac_bombs", "isaac_explosion", "isaac_streak"],
	&"harming": ["potion", "potion_overlay", "mc_effect", "mc_smoke", "mc_crit"],
	&"tnt": ["mc_tnt_side","mc_tnt_top","mc_explosion_frames","mc_smoke"],
	&"blaster": ["blaster_native"],
	&"pow": ["pow"],
	&"pokeball": ["poke_native", "poke_open"],
	&"pentagram": ["vs_outer0", "vs_outer1", "vs_outer2", "vs_inner1", "vs_inner2", "vs_center"],
}
var event: Node
var textures: Dictionary = {}
var font: Font = ThemeDB.fallback_font

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	for key: String in ASSETS.get(event.kind, []):
		var path: String = ROOT + key + ".png"
		if ResourceLoader.exists(path): textures[key] = load(path)

func complete() -> bool:
	return textures.size() == ASSETS.get(event.kind, []).size()

func world(at: Vector2) -> Vector2:
	return event.context.game.get_canvas_transform() * at

func scale_world() -> float:
	return event.context.game.get_canvas_transform().x.length()

func sprite(key: String, at: Vector2, extent: Vector2, angle: float = 0.0, tint: Color = Color.WHITE, region: Rect2 = Rect2()) -> void:
	var tex: Texture2D = textures.get(key) as Texture2D
	if tex == null: return
	draw_set_transform(at, angle)
	if region.has_area():
		draw_texture_rect_region(tex, Rect2(-extent * 0.5, extent), region, tint)
	else:
		draw_texture_rect(tex, Rect2(-extent * 0.5, extent), false, tint)
	draw_set_transform(Vector2.ZERO)

func centered_line(value: String, y: float, point_size: int, tint: Color = Color.WHITE) -> void:
	var width: float = font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, point_size).x
	draw_string(font, Vector2((size.x-width)*0.5,y), value, HORIZONTAL_ALIGNMENT_LEFT, -1, point_size, tint)

func shadow(at: Vector2, radius: float, opacity: float = 0.3) -> void:
	draw_set_transform(at, 0.0, Vector2(1.0,0.38))
	draw_circle(Vector2.ZERO, radius, Color(0,0,0,opacity))
	draw_set_transform(Vector2.ZERO)
