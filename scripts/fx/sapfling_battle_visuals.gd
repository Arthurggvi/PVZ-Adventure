## 树脂转职纯表现服务：合并地表拓扑、真实接触、封存和回声，不控制任何战斗状态。
extends Node2D

const Art=preload("res://scripts/fx/sapfling_fx_art.gd")
const Surface=preload("res://scripts/fx/sapfling_resin_surface.gd")
const Rules=preload("res://scripts/adventure/research/sapfling_promotion_rules.gd")
const LIMIT:int=48
enum Kind { SPLASH, TRAIL, ECHO, SEAL_BREAK }

## 瞬时表演记录，只持有世界坐标及显示参数。
class Pulse:
	var kind:int
	var origin:Vector2
	var finish:Vector2
	var pitch:Vector2
	var age:float=0.0
	var life:float=0.6
	var seed:float
	var weight:float=1.0

## 真实封存的短时表现，与僵尸原生眩晕剩余时间共同约束。
class Seal:
	var target:WeakRef
	var pitch:Vector2
	var age:float=0.0
	var duration:float

## 场地身份、局部地表、真实接触和短时表现账本。
var _game:MainGameManager
var _board:BoardRuntime
var _round:int
var _phase:StagePhaseDefinition
var _surfaces:Dictionary[StringName,Node2D]={}
var _revisions:Dictionary[StringName,int]={}
var _contacts:Array[Dictionary]=[]
var _seals:Dictionary[int,Seal]={}
var _pulses:Array[Pulse]=[]
var _serial:int=0
var _clock:float=0.0
var _render_clock:float=0.0
var _last_sync:float=-1.0

## 绑定实际战场身份；所有表现都随棋盘与阶段重置。
func setup(game:MainGameManager)->void:
	_game=game
	_board=game.board
	_round=game.curr_game_round
	_phase=AdventureSession.get_active_phase(game.game_para)
	z_as_relative=false
	z_index=345
	texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR
	set_process(true)

func _active()->bool:
	return is_instance_valid(_game) and not _game.is_queued_for_deletion() and _game==Global.main_game and _board==_game.board and _round==_game.curr_game_round and _phase==AdventureSession.get_active_phase(_game.game_para)

## 只在真实地表拓扑/来源变化时重建连接参数；其余帧更新位置与寿命。
func sync(zones:Dictionary,contacts:Dictionary,clock:float)->void:
	if clock-_last_sync<1.0/30.0:
		return
	_last_sync=clock
	var live:Dictionary[StringName,bool]={}
	var dirty:bool=false
	for id:StringName in zones:
		var zone=zones[id] # 地表管理器拥有真实组成及年龄。
		if not zone.promoted:
			continue
		live[id]=true
		var surface:Node2D=_surfaces.get(id)
		if not is_instance_valid(surface):
			surface=Surface.new()
			add_child(surface)
			_surfaces[id]=surface
			dirty=true
		if _revisions.get(id,-1)!=zone.revision:
			_revisions[id]=zone.revision
			dirty=true
		surface.sync_cell(zone.cell,zone.age,zone.remaining,clock)
	for id:StringName in _surfaces.keys():
		if not live.has(id):
			_surfaces[id].hide()
			_surfaces[id].queue_free()
			_surfaces.erase(id)
			_revisions.erase(id)
			dirty=true
	if dirty:
		for id:StringName in live:
			var zone=zones[id]
			var neighbors:Array[PlantCell]=[null,null,null,null] # Cardinal adjacency and actual geometry.
			var links:=Vector4.ZERO # 逻辑网格连接，拒绝跨平台连接。
			for cell:PlantCell in _board.neighbors(zone.cell,1):
				if cell==zone.cell or not live.has(cell.cell_id) or cell.board_definition.surface_id!=zone.cell.board_definition.surface_id:
					continue
				var offset:Vector2i=cell.row_col-zone.cell.row_col
				if offset==Vector2i(0,-1):
					links.x=1.0
					neighbors[0]=cell
				elif offset==Vector2i(0,1):
					links.y=1.0
					neighbors[1]=cell
				elif offset==Vector2i(-1,0):
					links.z=1.0
					neighbors[2]=cell
				elif offset==Vector2i(1,0):
					links.w=1.0
					neighbors[3]=cell
			_surfaces[id].configure(links,clampf((Rules.BASE_RATE-zone.normal.rate)/0.2,0.0,1.0),clampf(zone.normal.vulnerability/0.3,0.0,1.0),1.0 if zone.vehicle.rate<1.0 else 0.0,zone.derived_only,neighbors)
	_contacts.clear()
	for state in contacts.values():
		var target:Zombie000Base=state.target.get_ref() as Zombie000Base
		var zone=zones.get(state.cell_id)
		if not is_instance_valid(target) or target.is_death or target.is_hypno:
			continue
		if state.rate>=1.0 or zone==null or not zone.promoted:
			continue
		var exposure=zone.exposure(target) # 使用实际车辆或普通目标的合成配方。
		_contacts.append({"target":state.target,"pitch":zone.cell.get_global_rect().size,"rate":state.rate,"solvent":state.vulnerability,"vehicle":target.is_vehicle(),"seal":state.dwell/exposure.seal.recipe.seal_dwell if exposure.seal!=null else 0.0})
	if not _contacts.is_empty():
		set_process(true)

## 一次真实新地表、传播或回声命中；密集回声只合并视觉脉冲。
func emit_pulse(kind:int,origin:Vector2,finish:Vector2,pitch:Vector2)->void:
	if not origin.is_finite() or not finish.is_finite() or not pitch.is_finite():
		return
	if kind==Kind.ECHO:
		for index:int in range(_pulses.size()-1,maxi(-1,_pulses.size()-10),-1):
			var old:Pulse=_pulses[index]
			if old.kind==kind and old.age<0.095 and old.origin.distance_squared_to(origin)<18.0*18.0 and old.finish.distance_squared_to(finish)<18.0*18.0:
				old.weight=minf(1.45,old.weight+0.18)
				return
	if _pulses.size()>=LIMIT:
		_pulses.pop_front()
	_serial+=1
	var pulse:=Pulse.new()
	pulse.kind=kind
	pulse.origin=origin
	pulse.finish=finish
	pulse.pitch=pitch
	pulse.seed=fposmod(float(_serial)*2.399963,TAU)
	pulse.life=0.44 if kind==Kind.ECHO else (0.62 if kind==Kind.SEAL_BREAK else 0.75)
	_pulses.append(pulse)
	set_process(true)

## [param seconds] 为已经通过原生韧性结算的真实眩晕可见时长。
func seal_target(target:Zombie000Base,pitch:Vector2,seconds:float)->void:
	if seconds<=0.0 or not is_instance_valid(target) or not target.is_stunned():
		return
	var seal:=Seal.new()
	seal.target=weakref(target)
	seal.pitch=pitch
	seal.duration=seconds
	_seals[target.get_instance_id()]=seal
	emit_pulse(Kind.SPLASH,target.global_position,target.global_position,pitch)

func _process(delta:float)->void:
	if not _active():
		hide()
		queue_free()
		return
	if get_tree().paused or not BattlePhasePolicy.execution_open(_game):
		return
	_clock+=delta
	for id:int in _seals.keys():
		var seal:Seal=_seals[id]
		var target:Zombie000Base=seal.target.get_ref() as Zombie000Base
		if not is_instance_valid(target) or target.is_death or target.is_hypno:
			_seals.erase(id)
			continue
		seal.age+=delta
		if seal.age>=seal.duration or not target.is_stunned():
			_seals.erase(id)
			emit_pulse(Kind.SEAL_BREAK,target.global_position,target.global_position,seal.pitch)
	var write:int=0 # 原地压紧有界脉冲数组。
	for pulse:Pulse in _pulses:
		pulse.age+=delta
		if pulse.age<pulse.life:
			_pulses[write]=pulse
			write+=1
	_pulses.resize(write)
	_render_clock+=delta
	if _render_clock>=1.0/30.0:
		_render_clock=fmod(_render_clock,1.0/30.0)
		queue_redraw()
	if _contacts.is_empty() and _pulses.is_empty() and _seals.is_empty():
		set_process(false)
		queue_redraw()

## 图集四边形只消费本层绘制命令，不实例化粒子节点。
func _sprite(kind:int,point:Vector2,size_:Vector2,angle:float,tint:Color,alpha:float)->void:
	if alpha<=0.005 or size_.x<=0.0 or size_.y<=0.0:
		return
	draw_set_transform(to_local(point),angle)
	draw_texture_rect(Art.tile(kind),Rect2(-size_*0.5,size_),false,Color(tint,clampf(alpha,0.0,1.0)))

func _draw()->void:
	for item:Dictionary in _contacts:
		var target:Zombie000Base=item.target.get_ref() as Zombie000Base
		if not is_instance_valid(target) or target.is_death or target.is_hypno:
			continue
		_draw_contact(target,item)
	for seal:Seal in _seals.values():
		var target:Zombie000Base=seal.target.get_ref() as Zombie000Base
		if is_instance_valid(target) and not target.is_death and target.is_stunned():
			_draw_seal(target,seal)
	for pulse:Pulse in _pulses:
		_draw_pulse(pulse)
	draw_set_transform(Vector2.ZERO)

## 黏附拉丝、溶剂气泡和载具轮胎的树脂挂料，不使用图标或持续全身染色。
func _draw_contact(target:Zombie000Base,item:Dictionary)->void:
	var pitch:Vector2=item.pitch
	var foot:Vector2=target.global_position
	var phase:float=_clock*3.4+float(target.get_instance_id()%127)*0.19
	var unit:float=pitch.x/75.5
	var thick:float=clampf((0.5-float(item.rate))/0.2,0.0,1.0)
	var width:float=46.0 if not item.vehicle else 105.0
	_sprite(Art.Kind.SMEAR,foot+Vector2(0,-1.5)*unit,Vector2(width,22.0+8.0*thick)*unit,0.0,Color.WHITE,0.84)
	for index:int in range(2 if not item.vehicle else 3):
		var offset:float=(float(index)-0.5)*width*0.35*unit
		var stretch:float=(0.5+0.5*sin(phase+float(index)*2.7))
		var center:Vector2=foot+Vector2(offset,-(6.0+stretch*(8.0+9.0*thick))*unit)
		_sprite(Art.Kind.DROP,center,Vector2(10.0+3.0*thick,18.0+stretch*15.0)*unit,0.18*sin(phase),Color.WHITE,0.72)
	if float(item.solvent)>0.0:
		for index:int in range(3):
			var t:float=fposmod(_clock*0.74+float(index)/3.0+phase*0.023,1.0)
			var at:Vector2=foot+Vector2(sin(float(index)*2.4+t*2.0)*18.0,-8.0-t*39.0)*unit
			_sprite(Art.Kind.DROP,at,Vector2.ONE*(5.0+7.0*t)*unit,0.0,Color(1.0,0.94,0.48),sin(t*PI)*0.80)
	if float(item.seal)>0.0:
		var height:float=4.0+13.0*clampf(float(item.seal),0.0,1.0)
		_sprite(Art.Kind.SMEAR,foot+Vector2(0,-height*0.4)*unit,Vector2(width+11.0,height+15.0)*unit,0.0,Color.WHITE,0.48)

## 琥珀壳依真实受控对象位置显现，透出原版身体与轮廓。
func _draw_seal(target:Zombie000Base,seal:Seal)->void:
	var foot:Vector2=target.global_position
	var size_:Vector2=seal.pitch*Vector2(1.27,1.57)
	if target.is_vehicle():
		size_*=Vector2(1.9,0.82)
	var grow:float=0.22+0.78*(1.0-pow(1.0-clampf(seal.age/0.18,0.0,1.0),3.0))
	var body_x:float=target.hurt_box_component.global_position.x if is_instance_valid(target.hurt_box_component) else foot.x
	var center:Vector2=Vector2(lerpf(foot.x,body_x,0.58),foot.y-size_.y*0.46*grow)
	_sprite(Art.Kind.GLOW,foot-Vector2(0,8),Vector2(size_.x*1.35,size_.x*0.58),0.0,Color.WHITE,exp(-seal.age*8.0)*0.8)
	_sprite(Art.Kind.CRYSTAL,center,size_*Vector2(1.0,grow),0.0,Color.WHITE,0.95)

func _draw_pulse(pulse:Pulse)->void:
	var t:float=clampf(pulse.age/pulse.life,0.0,1.0)
	var fade:float=1.0-smoothstep(0.12,1.0,t)
	var unit:float=pulse.pitch.x
	var p:Vector2=pulse.origin
	match pulse.kind:
		Kind.ECHO:
			var q:Vector2=pulse.finish
			var path:=PackedVector2Array()
			var normal:Vector2=(q-p).normalized().orthogonal()
			for index:int in range(9):
				var f:float=float(index)/8.0
				path.append(to_local(p.lerp(q,f)+normal*sin(f*PI)*sin(f*PI*2.0+pulse.seed)*8.0))
			draw_set_transform(Vector2.ZERO)
			draw_polyline(path,Color(0.48,0.16,0.025,0.5*fade),7.5*pulse.weight,true)
			draw_polyline(path,Color(1.0,0.56,0.10,0.82*fade),4.0*pulse.weight,true)
			draw_polyline(path,Color(1.0,0.91,0.50,fade),1.4,true)
			var front:Vector2=p.lerp(q,minf(1.0,t*3.6))
			_sprite(Art.Kind.GLOW,front,Vector2(34,20),0.0,Color.WHITE,fade)
			_sprite(Art.Kind.RING,q,Vector2(0.75+t,0.42+t*0.56)*unit,0.0,Color.WHITE,fade*0.83)
		Kind.SPLASH,Kind.TRAIL:
			var rise:float=1.0-pow(1.0-t,3.0)
			var large:float=1.0 if pulse.kind==Kind.SPLASH else 0.62
			_sprite(Art.Kind.RING,p,Vector2(1.5,0.82)*unit*(0.37+rise)*large,0.0,Color.WHITE,fade*0.76)
			for index:int in range(8 if pulse.kind==Kind.SPLASH else 4):
				var angle:float=pulse.seed+float(index)*TAU/8.0
				var dir:Vector2=Vector2.from_angle(angle)
				var at:Vector2=p+dir*Vector2(unit*0.65,unit*0.30)*rise*large-Vector2(0,sin(t*PI)*unit*0.45*large)
				_sprite(Art.Kind.DROP,at,Vector2(9,15)*large*(1.0-0.45*t),angle+PI/2.0,Color.WHITE,fade)
		Kind.SEAL_BREAK:
			for index:int in range(8):
				var angle:float=pulse.seed+float(index)*TAU/8.0
				var dir:Vector2=Vector2.from_angle(angle)
				var at:Vector2=p+dir*unit*(0.3+0.6*t)-Vector2(0,pulse.pitch.y*0.61*(1.0-t*t))
				_sprite(Art.Kind.SHARD,at,Vector2.ONE*(20.0-10.0*t),angle+t*2.4,Color.WHITE,fade)
			_sprite(Art.Kind.RING,p,Vector2(1.4,0.72)*unit*(0.6+t),0.0,Color.WHITE,fade)
