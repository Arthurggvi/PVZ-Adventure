## 仅噩梦末波的遭遇引用这一份谱面。普通白爵士及图鉴沿用原来的资源。
extends WhiteDukeConfig

## 切场清单与工厂使用同一路径。配置可在地图解析，不静态加载演出和音轨。
const DIRECTION_PATH := "res://scripts/adventure/midnight_city/heart/heart_director.gd"

## 仅在工厂正式生成都市之心时创建控制器。直开场景没有入场批次，仍可按需加载。
func create_stage_direction() -> Node:
	return (load(DIRECTION_PATH) as GDScript).new()
