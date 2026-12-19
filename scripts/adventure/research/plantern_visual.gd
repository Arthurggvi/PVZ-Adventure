## 每局一个地面光批次与一个事件画布，不为每个受影响角色创建粒子系统。
extends Node2D

const Light=preload("res://scripts/battle/environment/battle_light_source.gd")
const Art=preload("res://scripts/adventure/research/plantern_light_art.gd")
## 路灯花灯罩与常态光场共享的各转颜色。
const PromotionArt = preload("res://scripts/adventure/plant_art/adventure_plantern_promotion_art.gd")
const Sources=preload("res://scripts/adventure/zombie_church_light_sources.gd")
const ShaderSource=preload("res://shaders/environment/plantern_promotion_light.gdshader")
const Cue=preload("res://scripts/adventure/skills/character_skill_world_cue.gd")
const MAX_MARKS: int=48
const MAX_WARDS: int=16

class Field:
	var light: Light
	var tint: Color
	## 常驻光核及光屑最亮处的颜色。
	var core: Color = Art.IVORY
	## 区分转职柔光与无卡片快照的旧式暖光。
	var uses_promotion_palette: bool = false
	var point: Vector2
	var radius: float
	var alpha: float=0.0
	var pulse: float=0.0
	var wanted: bool=true
	var ethereal: bool=false

class Mark:
	var kind: StringName
	var origin: Vector2
	var target: Vector2
	var identity: int
	var age: float=0.0
	var lifetime: float=0.85

var _fields: Dictionary[int,Field]={}
var _marks: Array[Mark]=[]
var _wards: Array[Mark]=[]
var _batch: MultiMeshInstance2D
var _ink: ShaderMaterial
var _game: MainGameManager
var _round: int=-1
var _phase: StagePhaseDefinition
var _age: float=0.0
var _next_cue: float=0.0

## 夜间圣堂已有真实环境光场，不重复绘制大面积光晕。
func _ready() -> void:
	_game=get_parent().get_parent() as MainGameManager
	_round=_game.curr_game_round
	_phase=AdventureSession.get_active_phase(_game.game_para)
	top_level=true
	global_transform=Transform2D.IDENTITY
	z_as_relative=false
	z_index=388
	if not _game.has_node(^"ChurchLighting/LightField"):
		_batch=MultiMeshInstance2D.new()
		_batch.top_level=true
		_batch.z_as_relative=false
		_batch.z_index=5
		var mesh:=MultiMesh.new()
		mesh.transform_format=MultiMesh.TRANSFORM_2D
		mesh.use_colors=true
		mesh.use_custom_data=true
		var quad:=QuadMesh.new()
		quad.size=Vector2(2,2)
		mesh.mesh=quad
		_batch.multimesh=mesh
		_ink=ShaderMaterial.new()
		_ink.shader=ShaderSource
		_batch.material=_ink
		add_child(_batch)

## [param entries] 为此刻真实灯名单，原灯消失后保留短暂光衰减。
func sync_sources(entries: Array) -> void:
	for field: Field in _fields.values():
		field.wanted=false
	for entry: RefCounted in entries:
		if entry.retired or not entry.light.refresh_center():
			continue
		var field: Field=_fields.get(entry.identity)
		if field==null:
			field=Field.new()
			field.light=entry.light
			field.radius=entry.light.reach
			var profile: PlantSpawnProfile = entry.plant.plant_spawn_profile # 外观读取当次出战的转数。
			var rank: int = profile.promotion_tier() if profile != null else 0 # 兼容直接配置技能的原有入口。
			field.uses_promotion_palette = rank > 0
			if field.uses_promotion_palette:
				field.tint = PromotionArt.PALETTES[rank - 1][0]
				field.core = PromotionArt.PALETTES[rank - 1][1]
			else:
				field.tint=Color("f4d59a") if not entry.rules.has("plantern_exorcise") else Color("d2b5ff")
			field.ethereal=entry.rules.has("plantern_true_form")
			_fields[entry.identity]=field
		field.point=entry.light.center
		field.wanted=true
	set_process(not _fields.is_empty() or not _marks.is_empty() or not _wards.is_empty())

## [param kind] 来自真实技能结算，不预演虚假伤害；短时间同类同目标视觉合并。
func record(kind: StringName, lamp: Plant000Base, target: Character000Base) -> void:
	if not is_instance_valid(lamp) or not is_instance_valid(target):
		return
	var identity: int=target.get_instance_id()
	for old: Mark in _marks:
		if old.kind==kind and old.identity==identity and old.age<0.20:
			return
	var mark:=Mark.new()
	mark.kind=kind
	mark.identity=identity
	mark.origin=lamp.get_node("Body/BodyCorrect/Anim_face").to_global(Sources.LANTERN_GLASS_CENTER)
	mark.target=target.hurt_box_component.global_position
	if kind==&"sacrifice":
		mark.lifetime=5.0
		if _wards.size()>=MAX_WARDS:
			_wards.pop_front()
		_wards.append(mark)
	else:
		mark.lifetime=1.05 if kind in [&"purify",&"guard"] else 0.80
		if _marks.size()>=MAX_MARKS:
			_marks.pop_front()
		_marks.append(mark)
	var field: Field=_fields.get(lamp.get_instance_id())
	if field!=null:
		field.pulse=1.0 if kind in [&"guard",&"sacrifice",&"floor"] else maxf(field.pulse,0.35)
	if kind in [&"guard",&"sacrifice",&"floor"] and _age>=_next_cue:
		Cue.play(self,"tiramisu_guard_impact" if kind==&"guard" else "tiramisu_intercept",-10.0 if kind==&"floor" else -5.0)
		_next_cue=_age+0.22
	set_process(true)

func _process(delta: float) -> void:
	if not is_instance_valid(_game) or _game!=Global.main_game:
		queue_free()
		return
	if _round!=_game.curr_game_round or _phase!=AdventureSession.get_active_phase(_game.game_para):
		_round=_game.curr_game_round
		_phase=AdventureSession.get_active_phase(_game.game_para)
		_marks.clear()
		_wards.clear()
	_age+=delta
	for id: int in _fields.keys():
		var field: Field=_fields[id]
		if field.wanted and field.light.refresh_center():
			field.point=field.light.center
		else:
			field.wanted=false
		field.alpha=move_toward(field.alpha,1.0 if field.wanted else 0.0,delta*(3.2 if field.wanted else 2.7))
		field.pulse=move_toward(field.pulse,0.0,delta*2.8)
		if not field.wanted and field.alpha<=0.001:
			_fields.erase(id)
	_advance(_marks,delta)
	_advance(_wards,delta)
	_update_batch()
	queue_redraw()
	if _fields.is_empty() and _marks.is_empty() and _wards.is_empty():
		set_process(false)

func _advance(marks: Array[Mark], delta: float) -> void:
	for i: int in range(marks.size()-1,-1,-1):
		var mark: Mark=marks[i]
		mark.age+=delta
		if mark.age>=mark.lifetime:
			marks.remove_at(i)
			continue
		if is_instance_id_valid(mark.identity):
			var target:=instance_from_id(mark.identity) as Character000Base
			if is_instance_valid(target) and not target.is_death:
				mark.target=target.hurt_box_component.global_position
				continue
		if mark.kind==&"sacrifice" and mark.age>0.95:
			marks.remove_at(i)

func _update_batch() -> void:
	if not is_instance_valid(_batch):
		return
	var mesh: MultiMesh=_batch.multimesh
	if mesh.instance_count<_fields.size():
		mesh.instance_count=maxi(_fields.size(),maxi(4,mesh.instance_count*2))
	var index: int=0
	for field: Field in _fields.values():
		mesh.set_instance_transform_2d(index,Transform2D(0.0,Vector2.ONE*field.radius,0.0,field.point))
		mesh.set_instance_color(index,Color(field.tint,field.alpha*(0.57+field.pulse*0.17)))
		mesh.set_instance_custom_data(index,Color(field.light.seed,field.pulse,float(field.uses_promotion_palette),1.0))
		index+=1
	mesh.visible_instance_count=index
	_ink.set_shader_parameter(&"battle_time",_age)

func _draw() -> void:
	var count: int=0
	for field: Field in _fields.values():
		if count>=24:
			break
		Art.lantern(self,field.point,field.tint,_age,field.alpha,field.pulse,field.ethereal,field.core)
		count+=1
	for mark: Mark in _marks:
		var t: float=clampf(mark.age/mark.lifetime,0.0,1.0)
		match mark.kind:
			&"heal": Art.heal(self,mark.origin,mark.target,t)
			&"purify": Art.purify(self,mark.origin,mark.target,t)
			&"guard": Art.guard(self,mark.origin,mark.target,t)
			&"floor": Art.ward(self,mark.target,mark.age,sin(t*PI))
			_: Art.curse(self,mark.kind,mark.origin,mark.target,t)
	for mark: Mark in _wards:
		if mark.age<0.95:
			Art.sacrifice(self,mark.origin,mark.target,mark.age/0.95)
		Art.ward(self,mark.target,mark.age,smoothstep(0.14,0.48,mark.age)*(1.0-smoothstep(4.65,5.0,mark.age))*0.88)
