# 独立预览舞台接入合同

本文说明独立预览的环境接入合同。V6两档已录制，关键帧审片与AV结果见上级QA_NOTES.md；原生日志确认nativeZ3740、final240帧/continue150帧，final相机guard violations=0。适配层仍未接生产死亡钩子，受控演员和冻结移动不支持战斗性能结论。

## 最小入口

```gdscript
const Environment = preload("stage/environment.gd")
var environment := Environment.new()

func prepare(continuing: bool) -> void:
    var ctx: Dictionary = await environment.bind(self, continuing)
    assert(not ctx.is_empty())
    # 在ctx.fx_owner下创建你的body/fx/fragments，均处于同一世界画布。
    ctx.fx_owner.add_child(body)
    body.global_position = ctx.origin
    body.z_index = 0 # fx_owner使用原native_body的累计绝对Canvas层。
    body.bind(false)
    # 主导演负责将body.materials的shader设为自己的body_scene.gdshader。
    assert(environment.configure_body(body.materials))

func tick(t: float, main_at: float, continuing: bool) -> void:
    # 先完成body与FX采样，再发布本帧世界光。
    environment.publish_lights(sources, strain, color)
    var surface: Dictionary = environment.sample(t, main_at, continuing)

func finish() -> void:
    # 停止录像/显示之后再归还租约；restore会恢复Joe原presentation。
    environment.restore()
    # 如需销毁战斗：await environment.close()
```

bind 必须 await；使用原生 Stage.open(self, false, true, false) 走真正的熔炉和选卡入口。
当前user data目录不包含 furnace-review 时，入口返回空字典，不打开场景。
userdata目录由现有隔离启动器确定，本适配层不会更改项目全局配置。

返回字典：

| 字段 | 类型 / 含义 |
| --- | --- |
| game | MainGameManager，正式四路十一列棋盘 |
| joe | ZB000Base，通过ZombieManager正式入口创建 |
| john | ZB000Base，仅continuing=true存在；final为null |
| furnace | Node，game内FurnaceDirector |
| origin | Vector2，native_body.global_position，世界脚点 |
| native_body | Node2D，隐藏但未销毁的Joe原身体 |
| fx_owner | Node2D，game直属，global_transform=IDENTITY，z_as_relative=false，z_index读取原native_body累计Canvas Z |
| disk | Texture2D，借用原Furnace炉盘纹理 |

若body直接挂game，保持global_position=ctx.origin，设置z_as_relative=false、z_index=ctx.fx_owner.z_index。
优先挂ctx.fx_owner，子body使用相对z_index=0；FX/fragment子层继续使用各自局部z。
当前正式Joe累计层为BossRoot3600+lane2的140=3740；适配器动态读取累计值，不把3740写死，也不再用旧的15层。continue保留原lane，以正确层级恢复Joe在John前方的关系。
fx_owner也是光源身份，不可把它重挂到joe之下，避免生产死亡身份检查撤销光租约。

## 对外方法

- await bind(owner: Node, continuing: bool) -> Dictionary
- configure_body(materials: Array[ShaderMaterial]) -> bool
- publish_lights(sources: Array[Vector4], strain: float = 0, color: Color = Color(.25,.70,1)) -> void
- sample(t: float, main_at: float, continuing: bool) -> Dictionary
- restore() -> void：幂等归还光、材质、镜头、HUD和角色状态，释放fx_owner。
- await close() -> void：restore后走原Stage.close并清除本类对舞台的引用。

sample返回当前表面uniform字典，包含炉盘纹理、脚点、身高、clock、strain及em_*。
外部时间、声音、屏幕copy/compositor、录像与FX发射仍由主导演负责。
继续段固定原机位和缩放；仅主爆与落地有有限短震。终场最多主动拉近24%，并用原地图边界保护。
sample达到5.0/8.0秒时归还镜头并撤销本次技能光；角色和原shader在显式restore时恢复。

## 自有身体最小着色器接入

原生joe_shade是函数，不是名为joe_shade.gdshader的文件。

普通版定义在：
res://shaders/character/joe/body_light.gdshaderinc

兼容紧急照明版（建议主导演的body_scene.gdshader使用）：
res://scripts/character/zombie_boss/joe/phase_two/joe_light.gdshaderinc

共用局部光函数包含：
res://shaders/adventure/wonderland/furnace_skill_lights.gdshaderinc

着色器只需引入上述兼容include，并在得到未预乘rgb之后、既有heat/death自发光之前调用：

```glsl
#include "res://scripts/character/zombie_boss/joe/phase_two/joe_light.gdshaderinc"
// fragment内，world为现有MODEL_MATRIX产生的世界坐标：
if (!plain) {
    vec2 gradient = furnace_skill_gradient(s.a, world);
    rgb = joe_shade(rgb, world, gradient);
}
```

不需要复制整个原body shader，也不要再次声明include已经提供的uniform。
原姿态混合、区域mask、透明度和毁伤逻辑保持由自有shader处理。

configure_body负责借用furnace_disk、has_furnace、body_feet、body_world_height；
每帧同步clock、strain、em_active/em_banks/em_rows/em_lamps/em_disk_power等状态。
energy设为0，避免与自有heat重复发光。
light_count设为0；彩色主爆经原生furnace_skill_sources/tints/count接收通道进入joe_shade。
receiver的source_owner_id=0包含本次自身彩色光，因此不能同时再给light_sources填同一组源。

原生接收池每组最多8份材质，本实现自动分组；当前导演传入12份身体材质和1份碎片共用材质，总计13份，拆成8+5。
configure_body不会替换shader；缺少核心uniform会返回false并报出缺失项。
调用前必须先把所有区域材质设为已加入include的body_scene.gdshader。

## 暂停与归还范围

正常Stage.open负责隔离存档、暂停自然波次与阳光。本层另外：
- suspend_for_phase暂停两名Boss的原生调度器。
- 关闭本场演员根节点的处理模式，保持材质仍由外部炉膛驱动受光。
- 对援军控制器使用PROCESS_MODE_DISABLED，让其Timer子节点一起暂停。
- 仅隐藏Joe原presentation，继续段John保留可见。
- 两名普通演员在原lane临时移到col7/6，为主角动作让出视线；记录并归还原global_position。
- 植物与普通移动被冻结，受控审片不支持战斗性能或自然AI行为结论。
- 仅终场隐藏三层原HUD并租用紧急照明shader。
- 暂移Furnace原周期爆闪时刻，保持连续盘面、热流及演员受光更新。
- restore按进入前的可见性、处理模式、调度状态、剩余爆闪时间和材质uniform归还。

未调用NativeLighting.sample，因为它还会改原炉膛音频电平与事件时间；
本实现只借用其bind/cleanup，并在自己的lighting.sample中上传所需环境uniform。

