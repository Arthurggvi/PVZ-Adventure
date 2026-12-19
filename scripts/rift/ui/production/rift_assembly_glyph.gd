## 共享语义图标及状态标记。只在绘制/尺寸变化时运行。
extends Control
class_name RiftAssemblyGlyph

var kind: String=""
var tint: Color=Color.WHITE
var count: int=0
var filled: int=0
var pips: Array=[]
var units: int=0

static func icon(host: Node,key: String,edge: float=28.0) -> RiftAssemblyGlyph:
	var glyph:=RiftAssemblyGlyph.new()
	glyph.kind=key
	glyph.tint=RiftAssemblyTheme.color(key)
	glyph.custom_minimum_size=Vector2(edge,edge)
	glyph.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	glyph.mouse_filter=Control.MOUSE_FILTER_IGNORE
	host.add_child(glyph)
	return glyph

static func marks(host: Node,key: String,total: int,used: int,colors: Array=[],edge: int=13) -> RiftAssemblyGlyph:
	var glyph:=RiftAssemblyGlyph.new()
	glyph.kind=key
	glyph.count=total
	glyph.filled=used
	glyph.pips=colors
	glyph.units=edge
	glyph.tint=RiftAssemblyTheme.GOLD
	glyph.custom_minimum_size=Vector2(maxi(1,total)*(edge+3),edge+2)
	glyph.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	glyph.mouse_filter=Control.MOUSE_FILTER_IGNORE
	host.add_child(glyph)
	return glyph

func _draw() -> void:
	if units>0:
		for i: int in count:
			var center:=Vector2(units*.5+i*(units+3),size.y*.5)
			var ink: Color=pips[i] if i<pips.size() else (tint if i<filled else Color("685846"))
			if kind=="stars":
				_star(center,units*.46,ink,i<filled)
			elif kind=="affix":
				var points:=PackedVector2Array([center+Vector2(0,-units*.43),center+Vector2(units*.43,0),center+Vector2(0,units*.43),center+Vector2(-units*.43,0)])
				if i<filled: draw_colored_polygon(points,ink)
				points.append(points[0])
				draw_polyline(points,ink,1.2,true)
			else:
				var solid: bool=(i<pips.size() and ink!=Color("685846")) or i<filled
				draw_circle(center,units*.36,ink,solid,-1.0 if solid else 1.3,true)
		return
	var d: float=minf(size.x,size.y)/32.0
	draw_set_transform(size*.5-Vector2(16,16)*d,0,Vector2.ONE*d)
	match kind:
		"forge":
			_path([[4,8],[18,8],[18,5],[28,5],[28,12],[18,12],[18,9],[4,9]],tint)
			_path([[15,10],[15,29],[19,29],[19,11]],tint)
		"reroll":
			draw_arc(Vector2(16,16),11,-2.70,.14,22,tint,1.8,true)
			_path([[22,14],[27,17],[30,11]],tint)
			draw_arc(Vector2(16,16),11,.45,3.28,22,tint,1.8,true)
			_path([[10,18],[5,15],[2,21]],tint)
		"damage":
			_path([[5,27],[24,8],[28,4],[27,12],[9,30]],tint)
			_path([[4,19],[14,29]],tint)
		"heal":
			_path([[16,28],[5,18],[4,11],[8,6],[13,6],[16,11],[19,6],[24,6],[28,11],[27,18],[16,28]],tint)
		"defense":
			_path([[16,3],[28,8],[26,21],[16,29],[6,21],[4,8],[16,3]],tint)
			_path([[11,15],[15,19],[22,11]],tint)
		"ice":
			for i: int in 3:
				var v: Vector2=Vector2.RIGHT.rotated(i*PI/3)*12
				draw_line(Vector2(16,16)-v,Vector2(16,16)+v,tint,1.8,true)
				for direction: int in [-1,1]:
					var endpoint: Vector2=Vector2(16,16)+v*direction
					draw_line(endpoint,endpoint-v.rotated(.48)*direction*.34,tint,1.5,true)
					draw_line(endpoint,endpoint-v.rotated(-.48)*direction*.34,tint,1.5,true)
		"fire":
			_path([[17,3],[24,12],[27,19],[23,26],[16,29],[8,26],[5,19],[10,10],[11,18],[17,3]],tint)
			_path([[16,27],[12,22],[17,15],[21,22],[16,27]],tint)
		"capacity":
			_path([[16,3],[28,10],[28,23],[16,29],[4,23],[4,10],[16,3],[16,16],[28,10]],tint)
			_path([[4,10],[16,16],[16,29]],tint)
		"speed":
			draw_arc(Vector2(16,17),11,0,TAU,32,tint,1.8,true)
			_path([[16,9],[16,17],[23,13]],tint)
			_path([[12,3],[20,3]],tint)
		"economy":
			draw_circle(Vector2(16,16),6,tint,false,1.8,true)
			for i: int in 8:
				var v: Vector2=Vector2.RIGHT.rotated(i*TAU/8)
				draw_line(Vector2(16,16)+v*9,Vector2(16,16)+v*13,tint,1.6,true)
		"control":
			draw_arc(Vector2(16,16),10,0,TAU,32,tint,1.8,true)
			draw_circle(Vector2(16,16),3,tint)
			_path([[16,1],[16,8]],tint)
			_path([[16,24],[16,31]],tint)
			_path([[1,16],[8,16]],tint)
			_path([[24,16],[31,16]],tint)
		"link":
			_path([[4,8],[10,8],[22,24],[28,24]],tint)
			_path([[4,24],[10,24],[22,8],[28,8]],tint)
			_path([[23,3],[28,8],[23,13]],tint)
			_path([[23,19],[28,24],[23,29]],tint)
		"death":
			draw_arc(Vector2(16,13),10,PI,TAU,24,tint,1.8,true)
			_path([[6,13],[6,20],[11,23],[11,28],[21,28],[21,23],[26,20],[26,13]],tint)
			draw_circle(Vector2(12,15),2.7,tint)
			draw_circle(Vector2(20,15),2.7,tint)
		_:
			_path([[17,2],[6,18],[15,18],[14,30],[27,13],[18,13],[17,2]],tint)
	draw_set_transform(Vector2.ZERO)

func _path(points: Array,ink: Color) -> void:
	var line:=PackedVector2Array()
	for p: Array in points: line.append(Vector2(p[0],p[1]))
	draw_polyline(line,ink,1.8,true)

func _star(center: Vector2,radius: float,ink: Color,solid: bool) -> void:
	var points:=PackedVector2Array()
	for i: int in 10:
		points.append(center+Vector2.UP.rotated(i*PI/5)*radius*(1.0 if i%2==0 else 0.47))
	if solid: draw_colored_polygon(points,ink)
	points.append(points[0])
	draw_polyline(points,ink,1.0,true)
