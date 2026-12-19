## 正义：固定三枚真实落点、错峰突刺、原生范围承伤与抛飞。视觉只消费本时间轴。
extends Node2D

const Visual = preload("res://scripts/adventure/skills/don_justice_visual.gd")
const HitSound: AudioStream = preload("res://assets/adventure/audio/don_quixote_hit.ogg")
const LEAD: float = 1.23
const SPACING: float = 0.47
const CONTACT: float = 0.48
const LIFE: float = 1.26

class Strike:
	var target_id: int
	var cell: PlantCell
	var begin: float
	var impact: bool = false
	## 实格仍有效且完成真实碰撞时才对舞台开放爆裂。
	var visible_contact: bool = false
	## 战斗秒轴上实际提交接触的时刻，掉帧时仍以最新回执起闪。
	var contact_at: float = 0.0
	## 最多二十四个真实扣损点，包含代伤后的承伤方。
	var recipients := PackedVector2Array()
	var point: Vector2
	var pitch: Vector2
	var index: int

var _context: CharacterSkillContext
var _battle: RepeaterShotContext
var _strikes: Array[Strike] = []
var _damage: int
var _push_cells: float
var _age: float = 0.0
var _started: bool = false
var _visual: Node2D

## [param context] 只从仍处于当前可见合法棋盘的敌人抽样。
static func candidates(context: CharacterSkillContext) -> Array[Character000Base]:
	var result: Array[Character000Base] = []
	for target: Character000Base in context.hostile_targets():
		if CharacterSkillTargetQuery.grid_target_cell(context.board,target) != null:
			result.append(target)
	return result

func _init(context: CharacterSkillContext,battle: RepeaterShotContext,targets: Array[Character000Base],damage: int,push: float) -> void:
	_context=context
	_battle=battle
	_damage=damage
	_push_cells=push
	for target: Character000Base in targets:
		var strike:=Strike.new()
		strike.target_id=target.get_instance_id()
		strike.cell=CharacterSkillTargetQuery.grid_target_cell(context.board,target)
		strike.index=_strikes.size()
		strike.begin=float(strike.index)*SPACING
		_sync_ground(strike)
		_strikes.append(strike)

func _ready() -> void:
	TreePauseManager.pause_factors_changed.connect(_retire_if_inactive)
	process_mode=Node.PROCESS_MODE_PAUSABLE
	global_transform=Transform2D.IDENTITY
	z_as_relative=false
	z_index=4000
	_visual=Visual.new(_strikes, CONTACT, LIFE)
	add_child(_visual)
	var lead: Tween=create_tween().set_ignore_time_scale(true).set_pause_mode(Tween.TWEEN_PAUSE_STOP)
	lead.tween_interval(LEAD)
	lead.tween_callback(func(): _started=true)

func _sync_ground(strike: Strike) -> void:
	if CharacterSkillTargetQuery.is_live_grid_cell(_battle.board,strike.cell):
		var rect: Rect2=strike.cell.get_global_rect()
		strike.point=Vector2(rect.get_center().x,rect.end.y-10.0)
		strike.pitch=rect.size

## 阶段进入结算时同步退出，即使战斗树此时已暂停；菜单暂停只冻结当前帧。
func _retire_if_inactive() -> bool:
	if _battle.is_active():
		return false
	hide()
	queue_free()
	return true

## [param delta] 是战斗秒；三次实际接触逐次提交，暂停不补算。
func _process(delta: float) -> void:
	if _retire_if_inactive():
		return
	if not _started or not _context.is_active():
		return
	_age+=delta
	for strike: Strike in _strikes:
		var t: float=_age-strike.begin
		if t<0.0 or (t>=LIFE and strike.impact):
			continue
		if not strike.impact:
			var target: Character000Base=instance_from_id(strike.target_id) as Character000Base
			if CharacterSkillTargetQuery.is_valid_hostile(_context,target) and t<CONTACT-0.17:
				var cell: PlantCell=CharacterSkillTargetQuery.grid_target_cell(_context.board,target)
				if cell!=null:
					strike.cell=cell
			_sync_ground(strike)
			if t>=CONTACT:
				strike.impact=true
				_impact(strike)
	_visual.paint(_age)
	if _age>=_strikes[-1].begin+LIFE:
		queue_free()

func _impact(strike: Strike) -> void:
	if not CharacterSkillTargetQuery.is_live_grid_cell(_context.board,strike.cell):
		return
	var cells: Array[PlantCell]=CharacterSkillTargetQuery.grid_footprint(_context.board,strike.cell)
	var scope: CombatHitScope=CombatHitScope.for_area()
	var receipt: Dictionary={}
	for target: Character000Base in _context.hostile_targets():
		if not _context.is_active():
			break
		if not CharacterSkillTargetQuery.is_valid_hostile(_context,target):
			continue
		if not cells.has(CharacterSkillTargetQuery.grid_target_cell(_context.board,target)) and not (target is ZB000Base and CombatExplosion.overlaps_grid_hurtbox(target,cells,true)):
			continue
		target.be_attacked_bullet(_damage,BulletRegistry.AttackMode.Norm,true,false,0,-1,receipt,scope)
		_context.game.character_skill_runtime.credit_don_bloodfeast(_context,int(receipt.get("body_loss",0)))
		var recipient: Character000Base = receipt.get("recipient") as Character000Base # 僵王、设施及代伤者也有原生扣损回执。
		if int(receipt.get("actual_loss", 0)) > 0 and strike.recipients.size() < 24 \
				and is_instance_valid(recipient) and is_instance_valid(recipient.hurt_box_component) \
				and is_instance_valid(recipient.hurt_box_component.hurt_box_real):
			strike.recipients.append(ElectricPeaFlightQuery.target_position(recipient))
		var victim: Zombie000Base = recipient as Zombie000Base # 原生抛飞仅作用于可移动僵尸。
		if not receipt.get("duplicate_hit",false) and CharacterSkillTargetQuery.is_valid_hostile(_context,victim) and is_instance_valid(victim.move_component):
			var pitch: Vector2=_context.board.local_pitch(strike.cell)
			victim.move_component.apply_forced_displacement(Vector2(pitch.x*_push_cells,0.0),0.48,pitch.y*0.62)
	strike.visible_contact = true
	strike.contact_at = _age
	_context.game.character_skill_runtime.don_justice_impact.emit(strike.cell,cells)
	SoundManager.play_world_sfx(HitSound,self,strike.point,-2.0,0.87+strike.index*0.09,&"don_justice",true,3)
	EventBus.push_event(MainGameCamera.SHAKE_EVENT,[Vector2(6.0,11.0),0.16,24.0])
