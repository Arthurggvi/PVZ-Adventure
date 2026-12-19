约翰二阶段 V9 — 环境坍塌与深度合成重构
原始 V8 冻结：C:\Dev\PvZ\_review\furnace-review\collapse_pre_v9_20261128_101619\V8_before_collapse.zip（SHA-256 清单同目录）。
本次为已确认的独立演出原型施工。正式战斗状态机、伤害、存档、原熔炉 shader 均未修改。演员、原动作/四重重力/三恒星、光场和后处理 11 个文件与 V8 逐字节一致。
入口：res://tests/adventure/john_phase2_preview/preview.tscn
环境专项：res://tests/adventure/john_phase2_preview/collapse/environment_preview.tscn
资源：catalog.json 包含 12 个真实背景切割多边形、锚点、时序。repair_map.png（768x384 RGBA8，约 79KB 文件）为程序化裁切修复纹理，A 通道编码结构 ID 与覆盖；无 AI 绘图。
collapse_director：一次性结构破坏与持续次级掉落、断裂同步余震、场景音效复用。主结构永不重生。
depth_projection：独立深度与投影、垂直加速、引力捕获、椭圆轨道、潮汐拉伸。upper_masses：从画面上方进入的巨型结构，使用原 platform 美术作为材质，不修改真实战斗桥。
collapse_compositor：一个分区透明 SubViewport，远中层分别在原合成中的吸积盘前后、平台之前；近层受真实平台 alpha 与边缘遮罩控制。复用现有材质实例及原 shader 全部参数；清理时恢复原 shader。原生产 shader 不动。
debris_canvas：源多边形 UV 与固定三角索引，批量纹理提交，有限粒子池。非每物件一个 viewport。桌面新增缓冲 768x768 RGBA8（2.25MiB 原始像素）；低规格/移动端 512x512（1MiB）；修复图纹理约1.125MiB，实际显存/性能需真机验证。
保留初次踩脸震击原局部碎片；替换旧 54+9 循环背景残骸。周期性余震上限 3.8 逻辑视口像素，依据原环境镜头 offset 抑制重复震动；保留 V8 恒星边界检测。
专项环境录制：35.61 秒，6 次真实结构断裂/余震，5 次上层巨构坠落，远中近层均有采样，GPU 深度 atlas 实际回读证明远/中层都有内容；2067 帧镜头越界0；子碎屑峰值30/76、掉落预算溢出0。正式玩法与移动端帧率仍待后续验收。

