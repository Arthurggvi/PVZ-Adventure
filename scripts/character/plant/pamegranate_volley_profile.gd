## 由原版 30 FPS PAM 自动生成：六颗散射种子的离手帧、方向与嘴部挂点。
extends RefCounted

## 原本体 begin_fire 事件与每两帧生成一颗种子的时序。
const FIRST_FRAME: int = 29
const FRAME_GAP: int = 2
const SOURCE_FPS: float = 30.0
## 从原版 PAMEGRANATE_BULLET 攻击段的实际种子轨迹计算。
const RAYS: Array[Vector2] = [Vector2(0.996241, -0.086630), Vector2(0.946687, -0.322156), Vector2(0.999406, -0.034462), Vector2(0.914132, 0.405417), Vector2(0.979586, 0.201026), Vector2(0.976187, -0.216930)]
## 原版攻击对应帧的嘴唇位置，已换算为本工程分层视觉坐标。
const MOUTHS: Array[Vector2] = [Vector2(49.351183, -59.705619), Vector2(45.889326, -62.070400), Vector2(47.256662, -56.328584), Vector2(45.732734, -62.276929), Vector2(42.751746, -65.490851), Vector2(43.091263, -62.149067)]
