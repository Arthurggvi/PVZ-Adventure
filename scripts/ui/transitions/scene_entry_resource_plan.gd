## 冷启动场景的轻量资源图分段计划。只保存路径，不在 Autoload 或启动期解析目标组件。
## 由原 ResourceBatch 依次解析并持有；正式场景、战斗返回及海图弹层共用同一计划。
extends RefCounted

## 地图情报组件按从叶子到宿主的依赖顺序提交；不准备任何关卡或 Boss 场景。
const REGION_COMPONENTS := [
	"res://scripts/adventure/island_stage_button.gd",
	"res://scripts/adventure/ui/character_static_preview.gd",
	"res://scripts/adventure/ui/stage_preview_art.gd",
	"res://scripts/adventure/ui/stage_preview_view.gd",
	"res://scripts/adventure/ui/stage_preview_panel.gd",
	"res://scripts/adventure/ui/stage_preview_data.gd",
	"res://scripts/adventure/ui/adventure_profile_hud.gd",
]
## 大陆特有显示组件先分别解析，避免首次场景根资源聚合整棵脚本树。
const WORLD_COMPONENTS := [
	"res://scripts/adventure/world_map/world_map_water_effect.gd",
	"res://scripts/adventure/world_map/world_map_surface_effect.gd",
	"res://scripts/adventure/world_map/world_map_particle_effect.gd",
	"res://scripts/adventure/world_map/world_map_assets.gd",
	"res://scripts/adventure/world_map/world_map_subjects.gd",
	"res://scripts/adventure/world_map/world_map_camera.gd",
	"res://scripts/adventure/world_map/world_map_interaction.gd",
	"res://scripts/adventure/world_map/world_map_effect_bus.gd",
	"res://scripts/adventure/world_map/world_map_stage_ui.gd",
]
## 航海图组件同样独立于港口宿主和场景切换。
const ATLAS_COMPONENTS := [
	"res://scripts/adventure/ui/adventure_atlas_pin.gd",
	"res://scripts/adventure/ui/adventure_atlas_chart.gd",
	"res://scripts/adventure/ui/adventure_atlas_view.gd",
	"res://scripts/adventure/ui/adventure_harbor_reveal.gd",
	"res://scripts/adventure/adventure_destination_picker.gd",
]

## 城市扩展布局为独立脚本。仅在资源存在时把解析工作从物理世界的首次加载中拆出。
## 先解析小表，把首份大布局的解析与打开幕布分到不同帧。
const MIDNIGHT_CITY_LAYOUTS := [
	"res://scripts/adventure/midnight_city/vertical_city_layout.gd",
	"res://scripts/adventure/midnight_city/living_city_layout.gd",
	"res://scripts/adventure/midnight_city/commercial_layout.gd",
]

## 这些可选脚本依赖城市布局和地铁交通，在它们之后、物理世界之前读取。
const MIDNIGHT_CITY_VISUALS := [
	"res://scripts/adventure/midnight_city/city_foreground_transit.gd",
	"res://scripts/adventure/midnight_city/city_commercial_media.gd",
	"res://scripts/adventure/midnight_city/city_life_presentation.gd",
	"res://scripts/adventure/midnight_city/city_vertical_traffic.gd",
]

## 不日城首屏的静态依赖，按布局、物理世界和战斗宿主的依赖顺序分帧。
## 仅将根场景原本递归读取的资源拆开，仍由同一批次负责超时、持有和失败回退。
const MIDNIGHT_CITY_COMPONENTS := [
	"res://scripts/adventure/midnight_city/cinematic_layout.gd",
	"res://scripts/adventure/midnight_city/surface_lighting_layout.gd",
	"res://scripts/adventure/midnight_city/city_metro_traffic.gd",
	"res://scripts/adventure/midnight_city/city_drift.gd",
]

## 城市布局和交通组件就绪后再解析战场宿主。
const MIDNIGHT_CITY_HOST := [
	"res://scripts/adventure/midnight_city/city_world_3d.gd",
	"res://scripts/adventure/midnight_city/heart/airwatch.gd",
	"res://scripts/adventure/midnight_city/heart/heart_relay.gd",
	"res://scripts/adventure/midnight_city/city_actor_light.gd",
	"res://scripts/adventure/midnight_city/city_run.gd",
	"res://scripts/adventure/midnight_city/city_pursuit.gd",
	"res://scenes/main/MainGame00Base.tscn",
	"res://scripts/adventure/midnight_city/midnight_city_hud.gd",
]

## 海港前往剧院时先拆开字体和首层脚本依赖。图集、主题曲和演员由剧院申报。
const CARNIVAL_COMPONENTS := [
	"res://assets/adventure/carnival/type/Playbill.otf",
	"res://scenes/main/MainGame00Base.tscn",
	"res://scripts/adventure/carnival/orchestra.gd",
	"res://scripts/adventure/carnival/performer.gd",
	"res://scripts/adventure/carnival/scenery.gd",
	"res://scripts/adventure/carnival/shutter.gd",
	"res://scripts/adventure/carnival/relay.gd",
	"res://scripts/adventure/carnival/theatre.gd",
	"res://scripts/adventure/carnival/cinema.gd",
	"res://scripts/adventure/carnival/blocking.gd",
	"res://scripts/adventure/carnival/programmes.gd",
	"res://scripts/adventure/carnival/tickets.gd",
	"res://scripts/adventure/carnival/montage.gd",
	"res://scripts/adventure/carnival/heckle.gd",
	"res://scripts/adventure/carnival/dropout.gd",
	"res://scripts/adventure/carnival/sideshow.gd",
	"res://scripts/adventure/carnival/eulogy.gd",
	"res://scripts/adventure/carnival/rabbit.gd",
	"res://scripts/adventure/carnival/blindfold.gd",
	"res://scripts/adventure/carnival/pavilion.gd",
	"res://scripts/adventure/carnival/after_hours.gd",
	"res://scripts/adventure/carnival/curtain_call.gd",
	"res://scripts/adventure/carnival/intercom.gd",
	"res://scripts/adventure/carnival/matinee.gd",
	"res://scripts/adventure/carnival/laurels.gd",
	"res://scripts/adventure/carnival/forecast.gd",
	"res://scripts/adventure/carnival/jackpot.gd",
	"res://scripts/adventure/carnival/interludes.gd",
	"res://scripts/adventure/carnival/director.gd",
]

## 返回 [param scene_path] 的首批素材和脚本分段清单。未登记入口沿用原加载行为。
static func prepare_first(scene_path: String) -> PackedStringArray:
	match scene_path:
		"res://scenes/adventure/carnival_battle.tscn":
			return PackedStringArray(CARNIVAL_COMPONENTS)
		"res://scenes/adventure/midnight_city_battle.tscn":
			var paths := PackedStringArray() # 按当前城市的布局组装首次加载队列。
			for path: String in MIDNIGHT_CITY_LAYOUTS: # 可选布局随宿主资源交付与释放。
				if ResourceLoader.exists(path):
					paths.append(path)
			paths.append_array(PackedStringArray(MIDNIGHT_CITY_COMPONENTS))
			for path: String in MIDNIGHT_CITY_VISUALS: # 精简资源包没有这些分离脚本时不发出额外请求。
				if ResourceLoader.exists(path):
					paths.append(path)
			paths.append_array(PackedStringArray(MIDNIGHT_CITY_HOST))
			return paths
		"res://scenes/adventure/wonderland_map.tscn":
			var paths := PackedStringArray(REGION_COMPONENTS)
			paths.append_array(PackedStringArray(WORLD_COMPONENTS))
			return paths
		"res://scenes/adventure/zombie_island.tscn":
			var paths := PackedStringArray(REGION_COMPONENTS)
			paths.append("res://scripts/adventure/island_intro.gd")
			return paths
		"res://scenes/adventure/AdventureDestinationPicker.tscn":
			return PackedStringArray(ATLAS_COMPONENTS)
	return PackedStringArray()
