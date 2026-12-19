## 批准样片的统一可调参数。静态材质尺寸由离线源图契约确定。
extends Resource
class_name RiftLaunchConfig

const ROOT: String="res://assets/rift/ui/launch/"
const PROFILE: String="res://resources/rift/ui/launch_v1.tres"
const DESIGN: Vector2=Vector2(1920,1080)
@export_group("构图 · 样片坐标")
@export var packet_center: Vector2=Vector2(1262,564)
@export_range(0.65,1.2,.01) var packet_scale: float=1.0
@export var packet_angle: float=-0.105
@export var title_position: Vector2=Vector2(157,333)
@export var primary_position: Vector2=Vector2(157,650)
@export var back_position: Vector2=Vector2(92,57)
@export var journal_position: Vector2=Vector2(100,930)
@export var audio_position: Vector2=Vector2(1760,930)
@export_group("输入")
@export_range(100,800,1) var drag_distance: float=594
@export_range(.25,1,.01) var commit_threshold: float=.83
@export_range(4,50,1) var tap_slop: float=14
@export_range(.02,.3,.01) var tension_fraction: float=.12
@export var hover_lift: float=5.0
@export var hover_rotation: float=-.008
@export_range(.05,.8,.01) var hover_seconds: float=.18
@export_range(.05,.8,.01) var rebound_seconds: float=.24
@export_group("完成动作 · 秒")
@export var click_tear: float=.40
@export var click_release_start: float=.27
@export var click_release_time: float=.43
@export var click_extract_start: float=.35
@export var click_extract_time: float=.40
@export var click_enter_start: float=.68
@export var click_enter_time: float=.72
@export var gesture_tear: float=.12
@export var gesture_release_start: float=.10
@export var gesture_release_time: float=.55
@export var gesture_extract_start: float=.30
@export var gesture_extract_time: float=.80
@export var gesture_enter_start: float=1.10
@export var gesture_enter_time: float=.85
@export var resume_enter_time: float=.46
@export var intro_seconds: float=.8
@export_group("纸张几何 · 批准稿")
@export var sleeve_travel: float=700.0
@export var card_travel: float=128.0
@export var final_zoom: float=4.08
@export_range(12,56,1) var ribbon_segments: int=40
@export var tab_pull: Vector2=Vector2(35,-14)

static func get_profile() -> RiftLaunchConfig:
	var value:=load(PROFILE) as RiftLaunchConfig if ResourceLoader.exists(PROFILE) else null
	return value if value!=null else RiftLaunchConfig.new()

static func texture(key: String,extension: String="webp") -> Texture2D:
	var path: String=ROOT+key+"."+extension
	return load(path) as Texture2D if ResourceLoader.exists(path,"Texture2D") else null
