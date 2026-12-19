## 已经离手但尚未进入物理世界的原生弹药；不保留母株、攻击组件或场景实例。
extends RefCounted
class_name PhaseAttackPayload

## 投手与追踪弹在执行时才解析目标，直射使用冻结的发射方向。
enum Aim { FIXED, LOB, TRACK }
## 当前战场资源租约中的原生弹体场景。
var scene: PackedScene
## 原生初始化协议及已经冻结的攻击来源。
var parameters: Dictionary[Bullet000NormBase.E_InitParasAttr, Variant] = {}
## 延迟瞄准方式。
var aim: Aim = Aim.FIXED
## 入队序号用于稳定的表现错位，不影响弹道。
var serial: int = 0
## 跨行直射弹的原生入行终点世界Y；无跨行轨迹为 INF。
var entry_y: float = INF
