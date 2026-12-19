## 血欲泛滥：单场一次选定在屏幕内的敌人；五秒、五段、整数总额严格守恒。
extends Node2D

const Visual=preload("res://scripts/adventure/skills/don_bloodlust_visual.gd")
const SOUND: AudioStream=preload("res://assets/adventure/audio/don_quixote_arrival.ogg")
## 只在真实扣血回执上播放一次低频水声。
const Cue = preload("res://scripts/adventure/skills/character_skill_world_cue.gd")
const LEAD: float=1.23
const TICKS: int=5
## 首领仅承受普通目标生命流失比例的十分之一。
const BOSS_LOSS_MULTIPLIER: float=0.1

class Victim:
	var id: int
	var total: int

var _context: CharacterSkillContext
var _battle: RepeaterShotContext
var _victims: Array[Victim]=[]
var _clock: float=0.0
var _tick: int=0
var _started: bool=false
var _visual: Node2D

## 屏幕内实际受击形状为准，不把场外未入场敌人计入。
static func candidates(context: CharacterSkillContext) -> Array[Character000Base]:
	var result: Array[Character000Base]=[]
	for target: Character000Base in context.hostile_targets(true,false,true):
		if target.hurt_box_component.is_in_battle_view() and is_instance_valid(target.hp_component):
			result.append(target)
	return result

## 界面与施放快照共用该比例；不改变其他伤害来源。
static func target_loss_fraction(fraction: float, is_boss: bool) -> float:
	return fraction * BOSS_LOSS_MULTIPLIER if is_boss else fraction

func _init(context: CharacterSkillContext,battle: RepeaterShotContext,targets: Array[Character000Base],fraction: float) -> void:
	_context=context
	_battle=battle
	for target: Character000Base in targets:
		var victim:=Victim.new()
		victim.id=target.get_instance_id()
		victim.total=roundi(target.hp_component.max_hp*target_loss_fraction(fraction,target is ZB000Base))
		_victims.append(victim)

func _ready() -> void:
	TreePauseManager.pause_factors_changed.connect(_retire_if_inactive)
	process_mode=Node.PROCESS_MODE_PAUSABLE
	global_transform=Transform2D.IDENTITY
	z_as_relative=false
	z_index=2
	_visual=Visual.new(BoardQueries.bounds(_context.board.cells()))
	add_child(_visual)
	var lead: Tween=create_tween().set_ignore_time_scale(true).set_pause_mode(Tween.TWEEN_PAUSE_STOP)
	lead.tween_interval(LEAD)
	lead.tween_callback(_start)

func _start() -> void:
	if not _context.is_active():
		queue_free()
		return
	_started=true
	SoundManager.play_world_sfx(SOUND,self,Vector2.ZERO,-7.0,0.65,&"don_bloodlust",true,1)

## 阶段进入结算时同步退出，即使战斗树此时已暂停；菜单暂停只冻结当前帧。
func _retire_if_inactive() -> bool:
	if _battle.is_active():
		return false
	hide()
	queue_free()
	return true

func _process(delta: float) -> void:
	if _retire_if_inactive():
		return
	if not _started or not _context.is_active():
		return
	_clock+=delta
	while _tick<TICKS and _clock>=float(_tick+1):
		_tick+=1
		_apply_tick()
		if not _context.is_active():
			queue_free()
			return
	_visual.paint(_clock)
	if _clock>=5.45:
		queue_free()

## 每次按施放时冻结的最大生命总额分割整数，保留原生无敌和阶段门槛。
func _apply_tick() -> void:
	var scope:=CombatHitScope.new()
	scope.direct_health_loss=true
	scope.allow_zombie_transfer=false
	var receipt: Dictionary={}
	var points:=PackedVector2Array()
	var total_loss: int=0
	for victim: Victim in _victims:
		if not _context.is_active():
			break
		var target: Character000Base=instance_from_id(victim.id) as Character000Base
		if not CharacterSkillTargetQuery.is_valid_hostile(_context,target):
			continue
		var damage: int=roundi(float(victim.total)*_tick/TICKS)-roundi(float(victim.total)*(_tick-1)/TICKS)
		var point: Vector2=ElectricPeaFlightQuery.target_position(target)
		target.be_attacked_bullet(damage,BulletRegistry.AttackMode.Norm,true,false,0,-1,receipt,scope)
		var loss: int=int(receipt.get("body_loss",0))
		if loss>0:
			total_loss+=loss
			if points.size()<48:
				points.append(point)
	_context.game.character_skill_runtime.credit_don_bloodfeast(_context,total_loss)
	_context.game.character_skill_runtime.don_bloodlust_tick.emit(_tick,total_loss,points)
	_visual.impact(_clock, points, total_loss)
	if total_loss > 0 and _battle.is_active():
		Cue.play(self, "don_tide_tick", -8.5, 0.88 + float(_tick) * 0.045)
