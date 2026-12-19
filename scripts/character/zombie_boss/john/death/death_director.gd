## Production death transaction. Native HP, hitbox, registration, rewards and
## round-end ownership remain with the original Boss/manager.
extends Node
const PrepBudget=preload("res://scripts/character/zombie_boss/shared/furnace_preparation_budget.gd")
const Pose=preload("res://scripts/character/zombie_boss/john/death/death_pose.gd")
const Fx=preload("res://scripts/character/zombie_boss/john/death/death_fx.gd")
const Fragments=preload("res://scripts/character/zombie_boss/john/death/death_fragments.gd")
const Camera=preload("res://scripts/character/zombie_boss/john/death/death_camera.gd")
const EchoShader=preload("res://scripts/character/zombie_boss/john/phase_two/echo.gdshader")
const Depth=preload("res://scripts/character/zombie_boss/john/phase_two/echo_depth.gd")
## 拥有本场的音乐、炉膛环境避让实例，保留玩家混音滑杆。
const Mix = preload("res://scripts/character/zombie_boss/joe/death/audio/mix_lease.gd")
## 末波主内爆后持续至奖杯退场的炉火状态。
const Aftermath = preload("reactor_aftermath.gd")
## 冲击抵达实际场上演员的时差和离板弹道。
const BlastCast = preload("blast_cast.gd")
## 人物、摄影、音轨及场地共用的真实时钟。
const Charge = preload("charge_score.gd")
## 击穿炉芯的时刻，包含蓄力与最后一拍静默。
const HIT:float=Charge.HIT
## 收尽爆后余波、移交奖杯的时刻。
const DURATION:float=Charge.END
const ROOT="res://assets/adventure/zombies/john/"
var boss:ZB000Base
var game:MainGameManager
var furnace:Node
var board:Sprite2D
var pose:Pose
var fx:Fx
var fragments:Fragments
var rig:Camera=Camera.new()
## 两名兄弟复用同一种总线增益，约翰独立按自己的节拍退音。
var mix := Mix.new()
## 只有正式结算可将照明和操作移交给场景。
var terminal := false
## 由炉膛持有，死亡演员离树后仍能保持最后一帧的供电状态。
var aftermath: Aftermath
## 在真正清场前留下姿态，清场后仍能看见飞出的僵尸。
var cast: BlastCast
var audio:AudioStreamPlayer
var layer:CanvasLayer
var collapse:Node
var phase_two:bool=false
var solo:bool=false
var t:float=0.
var _last:float=-.001
var _active:bool=false
var _closed:bool=false
var _released:bool=false
var _round:int=-1
## 入场时原生炉盘的辐射比例。提前中断也按自己的租约准确归还。
var _drive_surface: ShaderMaterial
## 原炉膛材质已有的熄灭比例。
var _prior_extinction := 0.
## 控制近侧桥面的供料反射位置。
var _rail_intake := Vector2.ZERO
var _core:Vector2
var _echoes:Array[Dictionary]=[]
var _count:int=0
var _landing_audio:AudioStreamPlayer
var _fragments_prepared:bool=false

## Called before the shared scheduler cancels the actual active skill.
func begin(host:ZB000Base,presentation:Node2D)->bool:
	boss=host;game=Global.main_game
	if not is_instance_valid(game) or not game.is_ancestor_of(boss) or not game.has_node("FurnaceDirector"):return false
	furnace=game.get_node("FurnaceDirector");board=game.get_node("CanvasLayerBG/BoardArt")
	var profile:Node=furnace.get("_cpu_profile")
	var started:int=Time.get_ticks_usec() if is_instance_valid(profile) else 0
	_round=game.curr_game_round;solo=game.zombie_manager.get_living_bosses().is_empty()
	terminal = solo and FurnaceBossRuntime.ends_battle(game, boss)
	phase_two=bool(boss.get("phase_two_overloaded"))
	var controller:Node=boss.get_node_or_null("JohnPhaseTwo")
	var cine:Node=controller.get("_cine") as Node if controller!=null else null
	if is_instance_valid(cine):phase_two=phase_two or float(cine.t)>=float(cine.CRUSH)
	var assets:Dictionary={}
	var warm:Node=furnace.get_node_or_null("BossRootWarm")
	if is_instance_valid(warm) and warm.john_spawn_assets()!=null:assets=warm.john_spawn_assets().take_death()
	pose=Pose.new();game.add_child(pose)
	if not pose.setup(boss,presentation,furnace.call("john_disk_texture"),cine,assets):
		pose.queue_free();return false
	if is_instance_valid(profile):profile.record(&"john_death_pose_setup",Time.get_ticks_usec()-started);started=Time.get_ticks_usec()
	# Keep already existing phase-II silhouettes for the terminal implosion.
	if controller!=null:
		var persistent:Node=controller.get("_persistent") as Node
		if is_instance_valid(persistent):
			for record:Dictionary in persistent.echoes._records:
				if is_instance_valid(record.root):
					var n:Node2D=record.root.duplicate(0) as Node2D;game.add_child(n)
					n.global_transform=record.root.global_transform;Depth.place(n,pose)
					_echoes.append({"node":n,"start":n.global_position,"birth":0.})
	presentation.hide()
	# The death is already registered; only visual ownership changes here.
	collapse=furnace.get_node_or_null("JohnPhase2Collapse")
	if is_instance_valid(collapse):collapse.set("death_lease",true)
	layer=CanvasLayer.new();layer.name=&"JohnDeathWorld";layer.layer=8;layer.follow_viewport_enabled=true;game.add_child(layer)
	fx=Fx.new();layer.add_child(fx)
	fragments=Fragments.new();game.add_child(fragments);fragments.z_index=3890
	cast=BlastCast.new();game.add_child(cast);cast.z_index=3906
	pose.sample(0.,phase_two);_core=pose.core
	var intake_row := game.board.row_cells(game.board.extent.x-1) # 从最前一座真实钢桥取灯带的远端。
	if not intake_row.is_empty():
		_rail_intake=intake_row[0].get_spawn_global_position().lerp(intake_row[-1].get_spawn_global_position(),.24)
	else:
		_rail_intake=pose.foot
	if solo:
		_drive_surface=board.get("_disk_material") as ShaderMaterial
		if _drive_surface!=null:
			var value:Variant=_drive_surface.get_shader_parameter("john_extinction") # 原生着色器未覆盖时采用默认零。
			_prior_extinction=float(value) if value!=null else 0.
	audio=AudioStreamPlayer.new();audio.bus=&"SFX"
	# 原声轨预留真峰余量，压轴主击使用一比一电平，双首领同场则为续战保留声场。
	audio.volume_db=0. if solo else -4.5
	add_child(audio)
	audio.stream=Pose.death_asset(assets,"res://scripts/character/zombie_boss/john/death/death_sound.res") as AudioStream
	if pose.airborne:
		_landing_audio=AudioStreamPlayer.new();_landing_audio.bus=&"SFX";_landing_audio.volume_db=-5.;add_child(_landing_audio)
		_landing_audio.stream=Pose.death_asset(assets,ROOT+"stomp.ogg") as AudioStream
	if is_instance_valid(profile):profile.record(&"john_death_fx_audio_setup",Time.get_ticks_usec()-started)
	process_priority=150;set_process(false)
	_start.call_deferred()
	print("JOHN_DEATH_BEGIN phase=",2 if phase_two else 1," solo_camera=",solo," real_hp=",boss.hp_component.curr_hp," source_action=",presentation.action)
	return true

func _start()->void:
	# A death during phase-change must wait for that camera lease to restore first.
	await get_tree().process_frame
	await get_tree().process_frame
	if not _valid():_dispose();return
	rig.bind(game,boss.global_position,solo)
	mix.bind(furnace)
	if audio.stream!=null:audio.play()
	_active=true;set_process(true)
func _valid()->bool:
	return is_instance_valid(boss) and boss.is_death and is_instance_valid(game) and game==Global.main_game \
		and not game.is_queued_for_deletion() and game.curr_game_round==_round
func _cross(x:float,label:String)->bool:
	if _last<x and t>=x:
		_count+=1;print("JOHN_DEATH_CUE ",label," time=",t);return true
	return false
func _new_echo()->void:
	var source:MeshInstance2D=pose.mesh
	var arr:Array=source.call("snapshot_arrays")
	var m:=ArrayMesh.new();m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr)
	var n:=MeshInstance2D.new();n.mesh=m;n.texture=source.texture;n.texture_filter=source.texture_filter
	var mat:=ShaderMaterial.new();mat.shader=EchoShader;mat.set_shader_parameter("strength",.69)
	n.material=mat;game.add_child(n);n.global_transform=source.global_transform;Depth.place(n,pose)
	n.global_position+=Vector2(-58. if _echoes.size()%2==0 else 44.,-24.)
	_echoes.append({"node":n,"start":n.global_position,"birth":t})
func _echo_update()->void:
	for rec:Dictionary in _echoes:
		var n:Node2D=rec.node
		if not is_instance_valid(n):continue
		var q:float=smoothstep(6.38,13.75,t)
		var point:Vector2=rec.start
		n.global_position=point.lerp(pose.global_position,q)
		# 面甲在蓄压时保持可读，时间残像仅在肩外显影，沿汇聚路径先于最后一道狭缝消失。
		var elapsed_echo := t-float(rec.birth) # 残影短暂附着肩后便消散，不在远景中留下与进料无关的紫色人形。
		var imprint := 1.-smoothstep(.32,1.35,elapsed_echo) if float(rec.birth)>0. else 1.-smoothstep(2.7,5.0,t)
		var opacity := ((.16 if solo else .24) + .035*sin(t*5.6+float(rec.birth)))*imprint
		n.modulate.a=opacity*(1.-smoothstep(8.50,13.35,t))
		if n is MeshInstance2D:
			var mat:ShaderMaterial=n.material
			mat.set_shader_parameter("age",.10+q*.30);mat.set_shader_parameter("clock",t)
func _process(delta:float)->void:
	if not _active:return
	if not _valid():_dispose();return
	_last=t;t+=delta
	t=minf(t,DURATION)
	var source := Charge.source_time(t) # 沿用原画落地和爆后片段的采样坐标。
	var tide := Charge.tide(t) # 炉火、材质和音乐共用同一组三次用力。
	if t<HIT:
		pose.sample(source,phase_two,t);_core=pose.core
		if t>=Charge.DRAW and not _fragments_prepared:
			var work:PrepBudget.FrameWork=PrepBudget.current(game)
			if PrepBudget.allowance(work,&"john_death_fragments")>0:
				var started:int=Time.get_ticks_usec()
				_fragments_prepared=fragments.prepare_next(pose,board,furnace.call("john_disk_texture"),phase_two)
				PrepBudget.charge(work,started)
		if _cross(.72,"hydraulic_failure"):pass
		if pose.airborne and _cross(.82,"airborne_deck_contact"):
			if is_instance_valid(_landing_audio):_landing_audio.play(9.7)
			if not solo:rig.cam.shake_once(Vector2(17.,27.),.54,11.)
			print("JOHN_DEATH_BALLISTIC_CONTACT feet=",pose.foot," native_land=",pose._land_native," registered=",pose.morph.valid)
		if pose.airborne and _cross(1.95,"airborne_contact_settled"):
			if is_instance_valid(_landing_audio):_landing_audio.stop()
		if _cross(2.28,"knee_contact") and not solo:rig.cam.shake_once(Vector2(6.,9.),.36,10.)
		_cross(3.02,"failed_rise")
		if _cross(3.65,"second_collapse") and not solo:rig.cam.shake_once(Vector2(4.,7.),.28,10.)
		if _cross(Charge.DRAW,"reverse_energy"):
			if solo:
				furnace.charge_owner=self
			cast.burst(game,pose.foot,false)
		if t>=Charge.DRAW:
			cast.draw_toward(_core,tide,solo)
		if _cross(Charge.SHEAR,"temporal_convergence") and _echoes.size()<2:_new_echo()
		if _cross(Charge.SHOULDER,"temporal_convergence_second") and _echoes.size()<3:_new_echo()
		_cross(Charge.PIN,"critical_hold")
		_echo_update()
	if _cross(HIT,"directional_implosion"):
		terminal = solo and FurnaceBossRuntime.ends_battle(game, boss)
		_release_drive()
		cast.burst(game,pose.foot,terminal)
		if terminal:
			aftermath = Aftermath.new()
			aftermath.name = &"JohnReactorAftermath"
			furnace.add_child(aftermath)
			aftermath.bind(furnace)
			game.zombie_manager.clear_enemy_zombies_on_final_defeat()
		_released=true
		pose.sample(Charge.CLIP_HIT,phase_two,HIT);_core=pose.core
		var impact_started:int=Time.get_ticks_usec()
		fragments.explode(pose,board,furnace.call("john_disk_texture"),phase_two)
		print("JOHN_DEATH_FRACTURE_COMMIT_MS ",float(Time.get_ticks_usec()-impact_started)/1000.)
		pose.disintegrate(0.,phase_two)
		for r:Dictionary in _echoes:
			if is_instance_valid(r.node):r.node.queue_free()
		_echoes.clear()
		if not solo:rig.cam.shake_once(Vector2(17.,10.),.65,12.)
	if _released:
		pose.disintegrate(t-HIT,phase_two)
		fragments.advance(t-HIT)
		cast.advance(t-HIT)
	fx.present(source,_core,pose.hands,pose.foot,phase_two,pose.airborne,t)
	rig.advance(source,_core,phase_two,pose.airborne,pose.face,t,tide,_rail_intake)
	if is_instance_valid(aftermath):
		aftermath.cool(t-HIT)
	_mix_score(t-HIT,tide)
	var q:float=pose.energy if not _released else exp(-(t-HIT)*2.5)*2.8
	var flash:float=exp(-pow((t-HIT)/.12,2.))
	var sources:Array[Vector4]=[Vector4(_core.x,_core.y,135.+q*110.,q*.85+flash*2.)]
	if pose.airborne and t>=.82 and t<1.65:
		var contact:float=exp(-(t-.82)*5.)
		sources.append(Vector4(pose.foot.x,pose.foot.y,175.,contact*2.4))
		# Native floor-contact lighting and shock lease; no destructive arena transition.
		var b:Vector2=pose.foot+Vector2(52.,0.)
		furnace.call("set_john_visual",get_instance_id(),Vector4(pose.foot.x,pose.foot.y,b.x,b.y),contact,Vector4(pose.foot.x,pose.foot.y,170.,contact*1.25),Vector2.ZERO,Vector4(pose.foot.x,pose.foot.y,t-.82,1.1))
	elif pose.airborne and t>=1.65:
		furnace.call("clear_john_visual",get_instance_id())
	var tint := Color(.82,.20,1.) # 爆后保持既有装甲反射的颜色。
	if _released:
		sources.append_array(fragments.capture_lights())
	elif t>=Charge.DRAW:
		# 先沿前景钢桥拉走高光，再从远处炉眼斜穿肩甲；原材质自动保留铆钉高光及桥边遮挡。
		var current := smoothstep(3.95,Charge.SHEAR,t) if t<7.55 else smoothstep(7.60,12.90,t)
		var feed := _rail_intake if t<7.55 else board.to_global(Camera.Depth.HOLE)
		var moving := feed.lerp(_core,current*.76)
		sources.append(Vector4(moving.x,moving.y,125.+tide*78.,tide*(1.65 if solo else .72)))
		tint=tint.lerp(Color(.98,.62,.36),.52*tide)
		if is_instance_valid(_drive_surface):
			var blackout := .52*tide + .81*smoothstep(12.75,Charge.PIN,t)*(1.-tide*.63)
			_drive_surface.set_shader_parameter("john_extinction",lerpf(_prior_extinction,1.,clampf(blackout,0.,.94)))
	furnace.call("set_skill_lights",get_instance_id(),sources,.75,tint)
	_cross(HIT+2.45,"deep_capture")
	_cross(HIT+4.40,"reactor_extinguished")
	if t>=DURATION:_complete()

## [param age] 为相对内爆的秒数，[param tide] 调整三次牵引时音乐与炉膛的让位幅度。重甲先从伴奏中突出，主击前抽空半拍；正式终场让碎片声独自落入炉眼。
func _mix_score(age: float, tide: float) -> void:
	var rise := smoothstep(1.50, 5.90, Charge.source_time(t)) # 积蓄重力的缓降斜率。
	var hush := smoothstep(-.49, -.12, age) # 在真正重击出现之前留出瞬态空间。
	var duck := 3.*smoothstep(0.,.38,t) + 7.*rise + 18.*hush # 主声部使用正值分贝避让。
	var environment := 5.*rise + 13.*hush # 保留炉膛最初的机械底噪。
	var pin_silence := smoothstep(Charge.PIN-.37,Charge.PIN+.43,t) # 最后半拍已抽空，爆发当帧没有伴奏音量的跳变。
	if terminal:
		duck = maxf(duck+6.*tide,47.*pin_silence+33.*smoothstep(-.07,3.05,age))
		environment = maxf(environment+9.*tide,43.*pin_silence+37.*smoothstep(-.07,3.05,age))
	else:
		var release := 1.-smoothstep(.38,3.45,age) # 另一位仍在场时按原进度交还曲目。
		var breath := pin_silence*(1.-smoothstep(0.,1.24,age)) # 双首领仍在场时，压住的伴奏随第一波灰浪平滑回流。
		duck=(duck+6.*tide+19.*breath)*release*.70
		environment=(environment+9.*tide+22.*breath)*release*.75
	mix.apply_levels(duck,environment,terminal and age>=3.05)

## 撤销短时供料。正常内爆在强曝光当帧把炉盘交给原有终场熄灭逻辑。
func _release_drive() -> void:
	if is_instance_valid(_drive_surface):
		_drive_surface.set_shader_parameter("john_extinction",_prior_extinction)
	_drive_surface=null
	if is_instance_valid(furnace) and furnace.charge_owner==self:
		furnace.charge_owner=null

func _complete()->void:
	if _closed:return
	var profile:Node=furnace.get("_cpu_profile")
	var started:int=Time.get_ticks_usec() if is_instance_valid(profile) else 0
	_dispose()
	if is_instance_valid(profile):profile.record(&"john_death_dispose",Time.get_ticks_usec()-started)
	print("JOHN_DEATH_COMPLETE phase=",2 if phase_two else 1," events=",_count," parts=",fragments.parts.size() if is_instance_valid(fragments) else 0," seconds=",t)
	if is_instance_valid(boss) and not boss.is_queued_for_deletion():
		boss.request_trophy();boss.queue_free()
func _dispose()->void:
	if _closed:return
	_closed=true;_active=false;set_process(false)
	_release_drive()
	rig.cleanup(aftermath)
	mix.cleanup()
	if is_instance_valid(collapse):collapse.set("death_lease",false)
	if is_instance_valid(furnace):
		furnace.call("clear_skill_lights",get_instance_id());furnace.call("clear_john_visual",get_instance_id())
	if is_instance_valid(audio):audio.stop();audio.stream=null
	if is_instance_valid(_landing_audio):_landing_audio.stop();_landing_audio.stream=null
	for r:Dictionary in _echoes:
		if is_instance_valid(r.node):r.node.queue_free()
	_echoes.clear()
	if is_instance_valid(cast):cast.release();cast.queue_free()
	for n:Node in [pose,layer,fragments]:
		if is_instance_valid(n) and not n.is_queued_for_deletion():n.queue_free()
func _exit_tree()->void:_dispose()

