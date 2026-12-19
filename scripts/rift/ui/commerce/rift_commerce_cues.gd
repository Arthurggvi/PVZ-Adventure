## 每份已付工序只派发一次的定位、接触、释放事件。观测者可用世界坐标记录实际击点。
extends RefCounted
class_name RiftCommerceCues

## [param event_id] 机构事件，[param world_point] 发生处，[param intensity] 强度。
signal contact(event_id:String,world_point:Vector3,intensity:float)
## 只给真实撞击反冲，各工具力度、方向遵循实际受力。
const IMPULSES := {"stamp_impact":Vector2(.026,-.088), "tail_slap":Vector2(-.041,-.025), "edge_seal":Vector2(.036,-.034),
	"latch_second":Vector2(.016,-.042), "jaw_release":Vector2(-.044,.027), "hot_roll":Vector2(.035,-.029),
	"hardware_seat":Vector2(.012,-.038), "brake_large":Vector2(.038,-.018), "brake_small":Vector2(-.024,-.012)}
## 仅金属敲击与压合时出现沿面散开的少量碎光。
const SPARKS: Array[String] = ["stamp_impact", "edge_seal", "latch_second", "hardware_seat"]
## 铁匠工装及其专用声部。
var host: RiftForgeRig
## 候选纸样、材料或工具共享此回执内的去重集合。
var sent:Dictionary={}
## 可选局部光。
var pressure:RiftForgePressure
## 中断快进时安静收束。
var muted:=false

## [param rig] 机械床，[param temporary] 临时工作节点，[param optional] 是否开接触反光。
func build(rig:RiftForgeRig,temporary:Node3D,optional:bool)->void:
	host=rig
	if optional:
		pressure=RiftForgePressure.new()
		pressure.build(temporary)

## [param event_id] 工序内唯一事件，[param world_point] 接触点，[param intensity] 声光力度。
func emit_once(event_id:String,world_point:Vector3,intensity:float=1.)->void:
	if muted or sent.has(event_id): return
	sent[event_id]=true
	contact.emit(event_id,world_point,intensity)
	preload("res://scripts/rift/ui/production/rift_commerce_sound.gd").contact(host.foley, event_id, intensity)
	if IMPULSES.has(event_id): host.stage.director.impact(IMPULSES[event_id] * intensity)
	if pressure != null and (SPARKS.has(event_id) or event_id in ["star_seat", "jaw_release", "hot_roll"]):
		pressure.pulse(world_point, intensity, SPARKS.has(event_id))
