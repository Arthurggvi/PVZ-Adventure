## 两项独立主动的等级参数；施放时间、命中和原资源视效由各自宿主持有。
extends CharacterSkillEffect

enum Mode { JUSTICE, BLOODLUST }
@export var mode: Mode = Mode.JUSTICE
const Justice = preload("res://scripts/adventure/skills/don_justice_cast.gd")
const Bloodlust = preload("res://scripts/adventure/skills/don_bloodlust_cast.gd")

static func damage(rank: int) -> int:
	return roundi(CharacterSkillRoster.rank_value(600.0,1800.0,rank))

static func push_cells(rank: int) -> float:
	return CharacterSkillRoster.rank_value(1.0,2.0,rank)

static func loss_fraction(rank: int) -> float:
	return CharacterSkillRoster.rank_value(0.2,0.5,rank)

func rank_description(rank: int) -> String:
	if mode == Mode.JUSTICE:
		return "随机瞄准至多3个不同敌人，错峰从地下升起血枪，对各3×3格内敌人造成%d点伤害，并将可受位移的僵尸向后抛飞%s格。" % [damage(rank),String.num(push_cells(rank),2).trim_suffix(".0")]
	return "使施放时屏幕内的敌人在5秒内逐次失去共%s%%的最大本体生命（Boss：%s%%）。无视普通护甲和减伤，保留原生无敌、生命阶段保护和单击上限。" % [_loss_percent(rank,false),_loss_percent(rank,true)]

## 首领倍率直接读取施放侧的同一规则。
static func _loss_percent(rank: int, is_boss: bool) -> String:
	return String.num(Bloodlust.target_loss_fraction(loss_fraction(rank),is_boss)*100.0,2).trim_suffix(".0")

func rank_metrics(rank: int) -> Dictionary[String,String]:
	if mode == Mode.JUSTICE:
		return {"血枪数量":"3","伤害":str(damage(rank)),"抛飞格数":String.num(push_cells(rank),2).trim_suffix(".0")}
	return {"持续时间":"5s","最大生命流失":"%s%%" % _loss_percent(rank,false),"Boss生命流失":"%s%%" % _loss_percent(rank,true)}

func can_execute(context: CharacterSkillContext) -> bool:
	if context == null or not context.is_active() or not is_instance_valid(context.game.bombs):
		return false
	return not (Justice.candidates(context) if mode == Mode.JUSTICE else Bloodlust.candidates(context)).is_empty()

func execute(context: CharacterSkillContext) -> bool:
	if not can_execute(context):
		return false
	var battle: RepeaterShotContext = context.state_source()
	if battle == null:
		return false
	var cast: Node2D
	if mode == Mode.JUSTICE:
		var targets: Array[Character000Base] = Justice.candidates(context)
		targets.shuffle()
		targets.resize(mini(3,targets.size()))
		cast = Justice.new(context,battle,targets,damage(context.rank),push_cells(context.rank))
	else:
		cast = Bloodlust.new(context,battle,Bloodlust.candidates(context),loss_fraction(context.rank))
	context.game.bombs.add_child(cast)
	return true
