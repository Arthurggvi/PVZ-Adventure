## 苍穹公爵遭遇的难度配置；保留原生技能伤害、编队和演出。
extends Resource

## 一阶段行动间隔（战斗秒）。
@export_range(1.0, 60.0) var action_interval: float = 10.0
## 二阶段行动间隔（战斗秒）。
@export_range(1.0, 60.0) var phase_two_interval: float = 8.0
## 每次空中支援投放的运输舰上限。
@export_range(0, 4) var transport_count: int = 2
## 二阶段单架自毁战斗机的出动间隔，单位为战斗秒，零为停用。
@export_range(0.0, 60.0, 0.1) var phase_two_crash_interval: float = 0.0
