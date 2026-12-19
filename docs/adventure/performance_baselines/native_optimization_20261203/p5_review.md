# R5 隔离成果接入审查（2026-12-03）

## 结论

用户已授权低风险实装。本次审查没有发现可直接从 R5-A–G 搬入正式运行、同时具有独立净收益证据且不依赖未关闭门槛的代码片段。此结论来自当前源码及原实验记录，不是等待额外批准。继续采用 R5 已验证的来源、所有权和测量原则；本轮实际收益应来自真实热点上的独立小候选，不能把默认关闭的代理框架算成性能交付。

本审查只读：未修改正式运行文件、未运行 Godot、未提交。

## 候选处置

| 范围 | 有效成果 | 当前处置 |
|---|---|---|
| R5-A 按需血条 | 300 只约少 3000 节点、29.37 MiB 静态内存；可见布局与局部生命周期通过 | 无稳定帧时收益，退出告警未取得对象身份；不作为当前 CPU 优化接入。正式 HP 已有隐藏数值延迟刷新及死亡余血才开物理更新。 |
| R5-B 原生时钟、GPU 局部 TRS | 两物种固定行走与 576 帧画面证明技术可行 | 需完整接纳、同步归还、资源与状态所有权；不能独立移植。 |
| R5-C 受击永久回退 | 同步交接与事件画面验证 | 正常受击导致覆盖率衰减，持续收益消失；不采用。 |
| R5-D/E 重入、离线配方 | 支持状态覆盖恢复，实战不重新编译 | 外部读写、重挂及失败收尾未封闭；保留隔离。 |
| R5-F 异构合批、隐藏树离树 | 绘制数或在树节点明显下降 | 帧时无稳定净收益，离树有退出告警；不采用。 |
| R5-F/G 共享准备额度 | 既有 frame_work 能分摊集中接纳 | 原 R3-C 账本已正式存在；单独搬入姿态接纳接口没有收益。 |
| R5-G 来源证明、真实出生接纳 | 两组桌面 150/300 只行走达到旧门槛 | 默认不同加载下有同帧事件顺序及闪白差；自由满阵有 22 对象/11 资源退出告警；不直接启用。 |
| 后续 plant_pose_direct | 25 株局部求值约节省 0.348 ms | 固定及自由整帧证据未改善；不采用。 |
| 向日葵恒定纹理与透明锚点所有权 | 180 组画面逐像素一致，消除 260 个透明绘制锚点 | 已正式接入，不重复施工。 |

## 源码级阻断

R5-G 继承 `r5e_offline_pose_lab/lease_e.gd.txt`，仍为诊断失败即报错的结构：

1. `_admit()` 先替换动画库、清缓存、`advance(0)`，再验证相位与脚点；失败只报错返回，不恢复原库及姿态。
2. `_revoke()` 先从 `_active` 移除，再检查迟到门槛；失败返回时原骨架可能仍隐藏、代理未退役、原库未恢复。
3. `lease_g._process()` 遇到活动代理进入不支持状态，只计数报错并继续，没有生产级同步恢复。
4. `lease_g._on_exit()` 仅对显式 `is_changing_lane` 的活动演员同步归还，其余重挂路径未形成闭包。
5. 当前正式源相对 R5-G `original-manifest.json` 已有 5/7 漂移：`character_000_base.gd`、`zombie_000_base.gd`、`component_hp_zombie.gd`、`body_character.gd`、`component_move.gd`；`resource_body_change.gd` 和 `component_hp_stage_change.gd` 一致。不得直接应用旧零上下文 diff。

因此，现有门禁不能等同于安全原生回退；恢复这些候选须重新形成当前源身份、原子接纳/归还、状态覆盖、默认加载事件顺序、退出身份及目标硬件验收。

## 可直接复用的原则

- 原生方法事件、碰撞、脚点、枪口和独立动作时钟继续权威。
- 沿现有视觉所有者减少冗余工作；不改变逐次伤害及原命令透明顺序。
- 复用现有战场资源租约和准备账本，不增加全局缓存或调度器。
- 固定逻辑用于逐事件/HP核对，自由运行用于真实整帧尾部；计数与局部正文时间不能替代整帧收益。
- 等资源加载、固定实例 ID 随机表现仅用于定位，不替代默认路径验收。

## 证据入口

仓库：`D:\Dev\PvZ\PVZ-Adventure`。

- `docs/adventure/performance_baselines/round5a_20261202.md` 至 `round5g_verified_pose_admission_20261202.md`。
- `docs/adventure/performance_baselines/architecture_closeout_20261202.md`。
- `docs/adventure/performance_baselines/r5e_offline_pose_lab/lease_e.gd.txt`。
- `docs/adventure/performance_baselines/r5g_verified_pose_lab/lease_g.gd.txt`、`isolated_integration.diff.txt`、`source_identity_g.gd.txt`。
- `docs/adventure/performance_baselines/plant_pose_direct_20261202.md`、`promotion_visual_owner_20261202.md`。
- 历史原生源身份：`D:\Dev\PvZ\_review\architecture_r5g_20261202\original-manifest.json`。

上述收益数字均属于相应历史同源实验，不与本轮 35 植物/48 目标正式引擎诊断相加或混作前后对照。
