## 原生城镇材质切片交换。复用现有合成着色器和纹理，不读回像素、不新增视口。
extends Control
const DURATION: float=3.8
const MINT:=Color("#a1f3cd")
const ROSE:=Color("#ff8eb2")
const INK:=Color("#172331")

## 每一块真实建筑源图在既有合成材质下渲染；图集模式的动态风/灯光采样保持一致。
class Slice extends Node2D:
	var art: TextureRect
	var source: Rect2
	var extent: Vector2
	var tint: Color=Color.WHITE
	func _draw() -> void:
		if not is_instance_valid(art) or art.texture==null or art.size.x<=0 or art.size.y<=0: return
		var ratio: Vector2=art.texture.get_size()/art.size
		draw_texture_rect_region(art.texture,Rect2(-extent*0.5,extent),Rect2(source.position*ratio,source.size*ratio),tint)

var _art: TextureRect
var _first: Rect2
var _second: Rect2
var _elapsed: float=0.0
var _pieces: Array[Slice]=[]
var _sound_step: int=0

func _init(art: TextureRect, first: Rect2, second: Rect2) -> void:
	_art=art
	_first=first
	_second=second

## 选择互不重叠的真实命中区域，不改变入口位置或输入逻辑。
static func start(menu: Control) -> bool:
	if not is_instance_valid(menu.canvas) or not is_instance_valid(menu.entry_layer) or menu.canvas.get_child_count()==0: return false
	if is_instance_valid(menu.canvas.get_node_or_null("LiliziMenuSwap")): return true
	var art: TextureRect=menu.canvas.get_child(0) as TextureRect
	if art==null or art.texture==null: return false
	var regions: Array[Rect2]=[]
	for hit: Control in menu.entry_layer.controls.values():
		if not is_instance_valid(hit): continue
		var bounds:=Rect2()
		for shape: PackedVector2Array in hit.outlines:
			if shape.is_empty(): continue
			var rect:=Rect2(shape[0],Vector2.ZERO)
			for point: Vector2 in shape: rect=rect.expand(point)
			bounds=rect if not bounds.has_area() else bounds.merge(rect)
		bounds=bounds.intersection(Rect2(Vector2.ZERO,art.size))
		if bounds.has_area() and bounds.size.x>24 and bounds.size.y>24: regions.append(bounds)
	var pairs: Array[Vector2i]=[]
	for i: int in range(regions.size()):
		for j: int in range(i+1,regions.size()):
			if not regions[i].intersects(regions[j]): pairs.append(Vector2i(i,j))
	if pairs.is_empty(): return false
	var rng:=RandomNumberGenerator.new()
	rng.randomize()
	var pair: Vector2i=pairs[rng.randi_range(0,pairs.size()-1)]
	var view:=new(art,regions[pair.x],regions[pair.y])
	view.name="LiliziMenuSwap"
	menu.canvas.add_child(view)
	return true

func _ready() -> void:
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	size=_art.size
	z_index=3
	for region: Rect2 in [_first,_second]:
		var piece:=Slice.new()
		piece.art=_art
		piece.source=region
		piece.extent=region.size
		piece.position=region.get_center()
		piece.material=_art.material
		piece.texture_filter=_art.texture_filter
		piece.hide()
		add_child(piece)
		_pieces.append(piece)
	SoundManager.play_other_SFX(&"seedlift")

func _process(delta: float) -> void:
	if not is_instance_valid(_art) or not _art.is_visible_in_tree(): queue_free();return
	_elapsed+=delta
	if _elapsed>=DURATION: queue_free();return
	if _sound_step==0 and _elapsed>=1.10:
		_sound_step=1
		SoundManager.play_other_SFX(&"buzzer")
	elif _sound_step==1 and _elapsed>=3.36:
		_sound_step=2
		SoundManager.play_other_SFX(&"chime")
	_present_pieces()
	queue_redraw()

## 源区抬起，沿不同弧线交换，停留后反向归还。不是整块屏幕的随机平移。
func _present_pieces() -> void:
	var t: float=_elapsed
	var progress: float=smoothstep(0.38,1.12,t)*(1.0-smoothstep(2.55,3.42,t))
	var lift: float=sin(PI*progress)
	var alpha: float=smoothstep(0.27,0.43,t)*(1.0-smoothstep(3.42,3.77,t))
	for i: int in range(_pieces.size()):
		var piece: Slice=_pieces[i]
		var from: Rect2=_first if i==0 else _second
		var to: Rect2=_second if i==0 else _first
		var axis: Vector2=(to.get_center()-from.get_center()).normalized()
		var normal: Vector2=axis.orthogonal()
		var p: Vector2=from.get_center().lerp(to.get_center(),progress)+normal*lift*54
		p.y-=lift*19
		piece.position=p
		piece.extent=from.size.lerp(to.size,progress)
		piece.rotation=lift*(0.15 if i==0 else -0.15)
		piece.scale=Vector2(1.0-0.17*lift,1.0+0.06*lift)
		piece.tint=Color(1,1,1,alpha)
		if piece.material!=_art.material: piece.material=_art.material
		piece.visible=alpha>0.001
		piece.queue_redraw()

func _draw() -> void:
	if not is_instance_valid(_art): return
	var a: float=smoothstep(0.0,0.18,_elapsed)*(1.0-smoothstep(3.42,DURATION,_elapsed))
	var travel: float=smoothstep(0.38,1.12,_elapsed)*(1.0-smoothstep(2.55,3.42,_elapsed))
	var lift: float=sin(PI*travel)
	for i: int in range(2):
		var r: Rect2=_first if i==0 else _second
		var c: Color=MINT if i==0 else ROSE
		draw_rect(r,Color(INK,0.76*a*lift))
		_corners(r.grow(5),Color(c,a),15)
		draw_string(ThemeDB.fallback_font,r.position+Vector2(0,-7),"ASSET 0%d"%i,HORIZONTAL_ALIGNMENT_LEFT,-1,17,Color(c,a))
		if _pieces.size()==2:
			var piece: Slice=_pieces[i]
			var shadow:=Rect2(piece.position-piece.extent*0.5+Vector2(6,12),piece.extent)
			draw_rect(shadow,Color(0,0,0,lift*a*0.32))
			var trail: Vector2=piece.position.lerp(r.get_center(),0.3)
			draw_line(trail,piece.position,Color(c,lift*a*0.65),3,true)
	var panel:=Rect2(size.x*0.5-180,26,360,44)
	draw_rect(panel,Color(INK,a*0.94))
	draw_rect(Rect2(panel.position,Vector2(4,panel.size.y)),Color(MINT,a))
	var caption: String="PATCHING ASSETS..." if _elapsed<1.12 else ("INDEX MISMATCH" if _elapsed<2.55 else "RESTORING INDEX")
	draw_string(ThemeDB.fallback_font,panel.position+Vector2(15,26),caption,HORIZONTAL_ALIGNMENT_LEFT,-1,20,Color(ROSE if _elapsed>=1.12 and _elapsed<2.55 else MINT,a))

func _corners(r: Rect2,c: Color,w: float) -> void:
	for pair: Array in [[r.position,Vector2.RIGHT,Vector2.DOWN],[Vector2(r.end.x,r.position.y),Vector2.LEFT,Vector2.DOWN],[r.end,Vector2.LEFT,Vector2.UP],[Vector2(r.position.x,r.end.y),Vector2.RIGHT,Vector2.UP]]:
		draw_line(pair[0],pair[0]+pair[1]*w,c,2.3,true)
		draw_line(pair[0],pair[0]+pair[2]*w,c,2.3,true)
