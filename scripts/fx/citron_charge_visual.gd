## 蓄能表现直接读取正式武器时钟；邻株连线是视觉反馈，不参与家族数值计算。
extends Node2D

const Art = preload("res://scripts/fx/citron_fx_art.gd")
const Arc = preload("res://scripts/fx/electric_pea_arc_visual.gd")
const Family = preload("res://scripts/adventure/research/electric_plant_family.gd")
var _plant: Plant000Base
var _weapon: Node
var _family_enabled: bool
var _age: float=0.0
var _amount: float=0.0
var _scan: float=0.0
var _neighbors: Array[WeakRef]=[]
var _full: bool=false

func configure(plant: Plant000Base,weapon: Node,family_enabled: bool) -> void:
	_plant=plant
	_weapon=weapon
	_family_enabled=family_enabled
	z_index=2
	texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR

func sync_charge(delta: float) -> void:
	if not is_instance_valid(_plant) or not is_instance_valid(_weapon):
		return
	if _weapon._active_game()==null:
		return
	_age+=delta
	_amount=_weapon.charge_progress()
	_full=_amount>=0.999
	if _family_enabled:
		_scan-=delta
		if _scan<=0.0:
			_scan=0.23
			_neighbors.clear()
			for plant: Plant000Base in Family.neighbors(_plant,Global.main_game.board):
				_neighbors.append(weakref(plant))
	queue_redraw()

func _sprite(kind: int, center: Vector2, size_: Vector2, angle: float, tint: Color, opacity: float) -> void:
	draw_set_transform(center,angle)
	draw_texture_rect(Art.tile(kind),Rect2(-size_*0.5,size_),false,Art.fade(tint,opacity))

func _draw() -> void:
	if _amount<0.04:
		return
	var build: float=smoothstep(0.15,0.96,_amount)
	var radius: float=lerpf(22.0,76.0,build)
	var pulse: float=0.83+0.17*sin(_age*13.0)
	var glow: float=lerpf(0.16,0.76,build)*pulse
	_sprite(Art.Kind.GLOW,Vector2.ZERO,Vector2.ONE*radius*1.64,0.0,Color.WHITE,glow)
	_sprite(Art.Kind.AURA,Vector2.ZERO,Vector2.ONE*radius,-_age*2.7,Color.WHITE,0.30+0.62*build)
	_sprite(Art.Kind.AURA,Vector2.ZERO,Vector2.ONE*radius*0.73,_age*4.8,Color(0.75,0.87,1.0),0.24+0.58*build)
	var sparks: int=2+floori(build*5.0)
	for index: int in range(sparks):
		var angle: float=TAU*float(index)/float(sparks)+_age*3.1
		var radial: Vector2=Vector2.from_angle(angle)
		var distance: float=radius*(0.31+0.12*sin(_age*7.0+index*2.4))
		_sprite(Art.Kind.SPARK,radial*distance,Vector2(18,6)*(0.6+0.4*build),angle+PI/2.0,Color.WHITE,0.50+0.38*build)
	if _full:
		_sprite(Art.Kind.MUZZLE,Vector2.ZERO,Vector2.ONE*radius*0.88,0.0,Color.WHITE,0.54*pulse)
	draw_set_transform(Vector2.ZERO)
	if _family_enabled and build>0.35:
		for reference: WeakRef in _neighbors:
			var neighbor: Plant000Base=reference.get_ref() as Plant000Base
			if not is_instance_valid(neighbor) or neighbor.is_death or neighbor.is_queued_for_deletion():
				continue
			var start: Vector2=to_local(neighbor.global_position+Vector2(0,-17.0))
			var phase: float=fposmod(_age*2.0+float(neighbor.get_instance_id()%10)*0.13,1.0)
			if phase>0.33:
				continue
			var path: PackedVector2Array=Arc.make_path(start,Vector2.ZERO,neighbor.get_instance_id()+floori(_age*8.0),8.0,15.0,12)
			Arc.draw_strand(self,path,{"glow":Color("#3556ff"),"rim":Color("#65caff"),"core":Color("#f5fbff")},build*(1.0-phase/0.33)*0.75,1.7)
