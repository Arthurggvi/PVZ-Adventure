## 一场战斗的柚子演出画布。按实际攻击事件消费表现预算，不参与任何伤害、控制或命中随机。
extends Node2D

const Art = preload("res://scripts/fx/citron_fx_art.gd")
const Arc = preload("res://scripts/fx/electric_pea_arc_visual.gd")
const Strokes = preload("res://scripts/fx/electric_pea_stroke_batch.gd")
const VortexVisual = preload("res://scripts/fx/citron_vortex_visual.gd")
const IMPACT: AudioStream = preload("res://assets/adventure/plants/citron/audio/impact_1.ogg")
const THUNDER: AudioStream = preload("res://assets/adventure/plants/lightning_reed/sfx/fire_tier_03_01.wav")
const PALETTE: Dictionary = {"glow":Color("#3051ff"),"rim":Color("#75d9ff"),"core":Color("#f2fbff")}
const LIMIT: int = 42
enum Kind { PRIMARY, BALL, THUNDER, VORTEX, RESONANCE, RELEASE, REFUND }

class Event extends RefCounted:
	var kind: int
	var point: Vector2
	var pitch: Vector2
	var heading: float
	var seed: int
	var age: float = 0.0
	var duration: float = 0.6
	var weight: float = 1.0
	var path: PackedVector2Array
	var echo: PackedVector2Array
	var branches: PackedVector2Array
	var particles: PackedVector2Array

var _battle: RepeaterShotContext
var _events: Array[Event] = []
var _vortices: Dictionary[int, Node2D] = {}
var _serial: int = 0
var _clock: float = 0.0
var _sound_at: float = -10.0
var _thunder_at: float = -10.0
var _strokes := Strokes.new()

func _ready() -> void:
	z_as_relative = false
	z_index = 345
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	var luminous := CanvasItemMaterial.new() # 只给脉冲画布叠加局部光，黑洞保留独立透明着色器。
	luminous.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	material = luminous
	set_process(false)

func reset(battle: RepeaterShotContext) -> void:
	_battle = battle
	_events.clear()
	for view: Node2D in _vortices.values():
		view.hide()
		view.queue_free()
	_vortices.clear()
	_clock = 0.0
	_sound_at = -10.0
	_thunder_at = -10.0
	set_process(false)
	queue_redraw()

## [param fields] 是已经存在的真实战斗黑洞集合；只更新视觉投影。
func sync_fields(fields: Array) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var seen: Dictionary[int,bool] = {}
	for field in fields:
		var identity: int = field.get_instance_id()
		seen[identity] = true
		var view: Node2D = _vortices.get(identity)
		if not is_instance_valid(view):
			view = VortexVisual.new()
			view.z_index = -1
			add_child(view)
			_vortices[identity] = view
			emit_event(Kind.VORTEX, field.point, field.source.battle.pitch_at(field.point,field.lane),field.forward.angle(),1.0)
		view.sync_field(field.point,field.source.battle.pitch_at(field.point,field.lane),field.age,float(field.source.rules["citron_negative_pressure"]["seconds"]))
	for identity: int in _vortices.keys():
		if not seen.has(identity):
			var view: Node2D = _vortices[identity]
			view.hide()
			view.queue_free()
			_vortices.erase(identity)

## 同位置密集小事件合并，主雷击及实际发射仍保留清晰节奏。
func emit_event(kind: int, point: Vector2, pitch: Vector2, heading: float = 0.0, weight: float = 1.0) -> void:
	if not point.is_finite() or not pitch.is_finite():
		return
	if kind in [Kind.BALL,Kind.VORTEX,Kind.REFUND,Kind.RESONANCE]:
		for index: int in range(_events.size()-1,maxi(-1,_events.size()-12),-1):
			var old: Event = _events[index]
			if old.kind == kind and old.age < 0.075 and old.point.distance_squared_to(point) < pow(pitch.x*0.42,2):
				old.weight=minf(1.45,old.weight+0.16)
				return
	if _events.size() >= LIMIT:
		# 优先丢弃最旧的小反馈，不影响主弹与黑洞存在性。
		var retire: int = 0
		for index: int in range(_events.size()):
			if _events[index].kind in [Kind.BALL,Kind.REFUND,Kind.VORTEX]:
				retire=index
				break
		_events.remove_at(retire)
	_serial+=1
	var event:=Event.new()
	event.kind=kind
	event.point=point
	event.pitch=pitch.abs()
	event.heading=heading
	event.weight=weight
	event.seed=_serial*131+floori(point.x*3.0)
	event.duration=0.76 if kind==Kind.THUNDER else (0.60 if kind in [Kind.RESONANCE,Kind.RELEASE,Kind.VORTEX] else 0.46)
	if kind==Kind.THUNDER:
		_prepare_thunder(event)
	_events.append(event)
	# 使用已有正式音频且按时间限流，避免三发或共鸣叠出削波。
	if kind==Kind.THUNDER and _clock-_thunder_at>=0.14:
		_thunder_at=_clock
		SoundManager.play_world_sfx(THUNDER,self,point,-6.0,0.8,&"citron_thunder")
	elif kind in [Kind.RESONANCE,Kind.VORTEX] and _clock-_sound_at>=0.09:
		_sound_at=_clock
		SoundManager.play_world_sfx(IMPACT,self,point,-5.0,0.78,&"citron_promotion_hit")
	set_process(true)
	queue_redraw()

func _prepare_thunder(event: Event) -> void:
	# 落雷从当前可见天际落到实际命中点；不画死在地块中心。
	var origin: Vector2=Vector2(event.point.x-event.pitch.x*0.40,event.point.y-event.pitch.y*3.5)
	event.path=Arc.make_path(origin,event.point,event.seed,event.pitch.x*0.58,10.0,36)
	event.echo=Arc.make_path(origin+Vector2(event.pitch.x*0.22,-10),event.point,event.seed+319,event.pitch.x*0.40,13.0,28)
	event.branches=PackedVector2Array()
	for index: int in range(5):
		var root_index: int=clampi(roundi(float(index+1)*float(event.path.size()-1)/7.0),1,event.path.size()-2)
		var root: Vector2=event.path[root_index]
		var side: float=-1.0 if index%2==0 else 1.0
		var end: Vector2=root+Vector2(side*event.pitch.x*lerpf(0.38,0.95,Arc.noise(event.seed,index+50)),event.pitch.y*0.47)
		var branch: PackedVector2Array=Arc.make_path(root,end,event.seed+97*index,11.0,12.0,7)
		for segment: int in range(1,branch.size()):
			event.branches.append(branch[segment-1])
			event.branches.append(branch[segment])
	for index: int in range(7):
		var angle: float=float(index)*TAU/7.0+Arc.noise(event.seed,index)*0.34
		event.particles.append(Vector2.from_angle(angle))

func _process(delta: float) -> void:
	if _battle==null or not _battle.is_same_battle():
		reset(null)
		return
	if not _battle.is_active() or get_tree().paused or not BattlePhasePolicy.execution_open(_battle.game):
		return
	_clock+=delta
	var write: int=0
	for event: Event in _events:
		event.age+=delta
		if event.age<event.duration:
			_events[write]=event
			write+=1
	_events.resize(write)
	queue_redraw()
	if _events.is_empty():
		set_process(false)

func _sprite(kind: int, point: Vector2, size_: Vector2, rotation_: float, tint: Color, opacity: float) -> void:
	if opacity<=0.008 or size_.x<=0.0 or size_.y<=0.0:
		return
	draw_set_transform(to_local(point),rotation_)
	draw_texture_rect(Art.tile(kind),Rect2(-size_*0.5,size_),false,Art.fade(tint,opacity))

func _draw() -> void:
	_strokes.clear()
	for event: Event in _events:
		_draw_event(event)
	draw_set_transform(Vector2.ZERO)
	_strokes.submit(self)

func _draw_event(event: Event) -> void:
	var t: float=clampf(event.age/event.duration,0.0,1.0)
	var attack: float=1.0-smoothstep(0.12,1.0,t)
	var snap: float=exp(-event.age*19.0)
	var unit: float=event.pitch.x
	var wide: float=event.weight
	var point: Vector2=event.point
	var fade: float=attack*wide
	if event.kind==Kind.THUNDER:
		var flash: float=maxf(exp(-event.age*13.0),maxf(0.0,1.0-absf(event.age-0.14)/0.065)*0.60)
		var line: PackedVector2Array=PackedVector2Array()
		for p: Vector2 in event.path:
			line.append(to_local(p))
		var echo: PackedVector2Array=PackedVector2Array()
		for p: Vector2 in event.echo:
			echo.append(to_local(p))
		var branches: PackedVector2Array=PackedVector2Array()
		for p: Vector2 in event.branches:
			branches.append(to_local(p))
		_strokes.add_strand(line,PALETTE,flash,7.0)
		_strokes.add_strand(echo,PALETTE,flash*0.64,2.8)
		_strokes.add_segment_layers(branches,Color(0.30,0.60,1.0,flash*0.50),4.0,Color(0.86,0.98,1.0,flash),1.2)
		_sprite(Art.Kind.GLOW,point,Vector2(3.0,2.1)*unit,0.0,Color.WHITE,snap*0.92)
		_sprite(Art.Kind.STAR,point,Vector2(2.0,1.9)*unit,0.10,Color.WHITE,snap)
		_sprite(Art.Kind.RING,point,Vector2(2.75,1.55)*unit*(0.35+0.8*(1.0-pow(1.0-t,3.0))),0.0,Color.WHITE,fade*0.85)
		_sprite(Art.Kind.BURST,point,Vector2.ONE*unit*(1.1+1.0*t),t*0.7,Color.WHITE,fade*0.68)
		for direction: Vector2 in event.particles:
			_sprite(Art.Kind.SPARK,point+direction*unit*(0.23+1.35*t),Vector2(23,8)*(1.0-0.6*t),direction.angle(),Color.WHITE,fade)
		return
	if event.kind==Kind.RESONANCE:
		var wave: float=0.22+1.0*(1.0-pow(1.0-t,3.0))
		_sprite(Art.Kind.GLOW,point,Vector2.ONE*unit*2.6,0.0,Color.WHITE,snap*0.84)
		_sprite(Art.Kind.BURST,point,Vector2.ONE*unit*(1.0+1.6*t),t*0.8,Color(0.95,0.74,1.0),fade*0.84)
		_sprite(Art.Kind.RING,point,Vector2(3.0,2.4)*unit*wave,0.0,Color.WHITE,fade)
		_sprite(Art.Kind.RING,point,Vector2(2.0,1.65)*unit*wave,-0.32,Color(0.66,0.65,1.0),fade*0.75)
		_sprite(Art.Kind.STAR,point,Vector2.ONE*unit*1.8,0.4,Color.WHITE,snap)
	elif event.kind==Kind.VORTEX:
		_sprite(Art.Kind.RING,point,Vector2(2.2,1.75)*unit*(0.4+0.7*t),event.heading,Color(0.73,0.66,1.0),fade*0.75)
		_sprite(Art.Kind.GLOW,point,Vector2.ONE*unit*1.7,0.0,Color(0.72,0.52,1.0),snap*0.48)
	elif event.kind==Kind.RELEASE:
		_sprite(Art.Kind.MUZZLE,point,Vector2.ONE*unit*(1.25+0.7*t)*wide,event.heading,Color.WHITE,snap)
		_sprite(Art.Kind.RING,point,Vector2(0.85,1.8)*unit*(0.5+0.85*t),event.heading,Color.WHITE,fade*0.78)
		_sprite(Art.Kind.TRAIL,point+Vector2.from_angle(event.heading)*unit*0.58,Vector2(2.8,0.65)*unit,event.heading,Color.WHITE,fade*0.58)
	elif event.kind==Kind.PRIMARY:
		_sprite(Art.Kind.MUZZLE,point,Vector2.ONE*unit*1.8,0.0,Color.WHITE,snap*0.85)
		_sprite(Art.Kind.BURST,point,Vector2.ONE*unit*(0.8+1.0*t),event.heading,Color.WHITE,fade*0.7)
		_sprite(Art.Kind.RING,point,Vector2(1.7,1.3)*unit*(0.5+0.9*t),0.0,Color.WHITE,fade*0.67)
	elif event.kind==Kind.BALL:
		_sprite(Art.Kind.BURST,point,Vector2.ONE*unit*(1.0+0.6*t),0.0,Color.WHITE,fade*0.7)
	elif event.kind==Kind.REFUND:
		_sprite(Art.Kind.AURA,point,Vector2.ONE*unit*(1.45-0.5*t),-t*2.0,Color.WHITE,fade)
		_sprite(Art.Kind.STAR,point,Vector2.ONE*unit*0.7,0.0,Color.WHITE,snap)


func _exit_tree() -> void:
	_events.clear()
	_vortices.clear()
	_battle=null
