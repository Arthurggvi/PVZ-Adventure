## 树脂的独立离手配方；源植物持有构建态，已发弹体和地形仅持有冻结副本。
extends RefCounted

## 基础地表寿命（秒），直接和派生树脂一致。
const DURATION: float = 7.0
## 普通敌人原生移动倍率。
const BASE_RATE: float = 0.5

## 普通僵尸的地表移动倍率。
var rate: float = BASE_RATE
## 载具移动倍率；1.0表示本配方不作用于载具。
var vehicle_rate: float = 1.0
## 相对实际落点的上下行范围。
var row_radius: int = 0
## 泥沼基础横向范围。
var column_radius: int = 0
## 延展性独立追加的横向格数。
var extra_columns: int = 0
## 入场时登记的临时承伤增量。
var vulnerability: float = 0.0
## 一次离开直接树脂可传播的格数。
var trail_cells: int = 0
## 触发封存的累计接触秒数；0不启用。
var seal_dwell: float = 0.0
## 封存提交给原生控制入口的时长。
var seal_seconds: float = 0.0
## 实际承伤转发的比例；0不启用。
var echo_fraction: float = 0.0

## 只消费正式目录中的 [param event]；重复配置同一技能不会累加。
func configure(event: Dictionary) -> void:
	match str(event.get("kind","")):
		"sapfling_spread":
			extra_columns = int(event["extra_columns"])
		"sapfling_viscosity":
			rate = float(event["rate"])
		"sapfling_solvent":
			vulnerability = float(event["fraction"])
		"sapfling_mechanical":
			vehicle_rate = float(event["rate"])
		"sapfling_trail":
			trail_cells = int(event["cells"])
		"sapfling_seal":
			seal_dwell = float(event["dwell"])
			seal_seconds = float(event["seconds"])
		"sapfling_echo":
			echo_fraction = float(event["fraction"])
		"sapfling_mire":
			row_radius = int(event["rows"])
			column_radius = int(event["columns"])

## 纯表现查询；任何非原版配置使用升级后的树脂材质。
func has_promotion() -> bool:
	return rate!=BASE_RATE or vehicle_rate<1.0 or row_radius>0 or column_radius>0 or extra_columns>0 or vulnerability>0.0 or trail_cells>0 or seal_dwell>0.0 or echo_fraction>0.0

## 返回独立的离手副本；后续地表刷新不改变已存在的配方。
func snapshot() -> RefCounted:
	var frozen = new() # 只复制标量，不保留植物和场景引用。
	frozen.rate = rate
	frozen.vehicle_rate = vehicle_rate
	frozen.row_radius = row_radius
	frozen.column_radius = column_radius
	frozen.extra_columns = extra_columns
	frozen.vulnerability = vulnerability
	frozen.trail_cells = trail_cells
	frozen.seal_dwell = seal_dwell
	frozen.seal_seconds = seal_seconds
	frozen.echo_fraction = echo_fraction
	return frozen
