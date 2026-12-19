# 火炬几何与高温材质专项（2026-12-12）

基线：410eeb99；正式工程 Godot 4.7.2 Compatibility，1066×600，RTX 5060 Laptop。复用 projectile_field_probe，固定 FPS 60、二倍速、720 物理步；单组探索性对照，非三轮统计验收。未改变阵容、伤害、原生出手或动画。

## 实测

| 指标 | 原实现 | 新几何与材质 |
|---|---:|---:|
| frame_ms p50 | 31.289 | 29.717 |
| frame_ms p95 | 35.274 | 33.037 |
| frame_ms p99 | 38.063 | 34.496 |
| frame_ms max | 123.788 | 57.360 |
| draw_calls p50 | 1992.000 | 1990.000 |
| draw_calls p95 | 2065.000 | 2063.000 |
| draw_calls p99 | 2078.000 | 2075.000 |
| draw_calls max | 2087.000 | 2085.000 |
| damage | 370282 | 370282 |
| fire_births | 2194 | 2194 |
| frames | 360 | 360 |
| steps | 720 | 720 |
| peak video_bytes | 170200909 | 165940525 |
| peak texture_bytes | 110190141 | 110190141 |
| peak buffer_bytes | 60010768 | 55750384 |
| peak nodes | 13938 | 13918 |
| peak objects | 23562 | 23559 |
| peak resources | 2972 | 2976 |
| peak collision_pairs | 379 | 379 |

## 实现与边界

- BoardRuntime 按需持有真实火焰几何宽相；小阵容共享缓存包围框，较大阵容按中心桶宽筛；真实窄相仍读取碰撞器；平台实际位移、变换、换格及退场使快照失效。已消费强化的弹体提前退出，乱流仅保留尚未执行的经过载荷。
- 高温色进入原生绘制材质，不加额外图标、粒子、节点、绘制层、邻域纹理采样或逐帧扫描。原生火豆首帧直接进入对应热态时相组，静态色标共享热态变体，原有私有动态材质仅写入一个普通 uniform。GLES 实例 uniform 初次实验出现硬件分配错误，已撤销该方案；无此错误的对照记录为 after-shared。
- 激光仍为传播攻击，不显示过火收益；杨桃巨星坠落保留原技能表现。特殊弹与激光/巨星实机录像无 SCRIPT ERROR，退出有 22 个 ObjectDB 实例与 7 个资源残留告警，现有录制夹具此前也有残留告警；尚未建立同场景严格退出对照，不能据此宣称资源生命周期全面验收。
- 通过原有 test_torchwood_boundary、test_torchwood_combat_edges、test_rift_native_regressions；未测 Android、多轮自由帧率、学校冻结和所有动态自定义材质。最后两处材质默认值/继承路径修正后完成实机录制及回归；未重复密集性能采样。
- 原始本机诊断日志在 .godot/torchwood-opt-bench；预览录像在桌面 PVZ_Torchwood_Optimized_Laser_Star.mp4；不提交临时录像、隔离存档或缓存。
