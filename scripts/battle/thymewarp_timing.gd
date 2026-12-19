## 逆时草的纯时间参数。实战和状态图鉴共用同一进度曲线，不在图鉴初次加载时引入战斗或美术资源。
extends RefCounted

## 传出光圈时长，单位为战斗秒。
const OUT_SECONDS := 2.5
## 光圈闭合三秒后，原行右端开始传入。
const RETURN_AT := OUT_SECONDS + 3.0
## 传入光圈时长，单位为战斗秒。
const IN_SECONDS := 2.5
## 角色恢复行动与受击的时刻，单位为战斗秒。
const FINISH_AT := RETURN_AT + IN_SECONDS

## [param age] 从施法首帧起算的秒数。返回当前光圈的归一化进度，隐没时保持传出末帧。
static func progress(age: float) -> float:
	if age < RETURN_AT:
		return clampf(age / OUT_SECONDS, 0.0, 1.0)
	return clampf((age - RETURN_AT) / IN_SECONDS, 0.0, 1.0)

## [param age] 对应的角色透明度。随扫光下降隐去，在回场光圈聚拢后重新显现。
static func opacity(age: float) -> float:
	if age < RETURN_AT:
		return 1.0 - smoothstep(0.12, 0.46, progress(age))
	return smoothstep(0.48, 0.86, progress(age))
