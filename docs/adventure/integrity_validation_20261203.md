# 离线成长完整性：实施验证记录

日期：2026-12-03。基线：develop 的 2105128e8024895690e281ff73658d869c6b0cb7。
候选分支：feat/offline-integrity-20261203。运行环境：Windows、Godot 4.7.2 stable official ed1daf0bf、OpenGL Compatibility、NVIDIA GeForce RTX 5060 Laptop GPU。

## 源码完成范围

同机官方桌面实例写入门、带期望摘要的存档提交与恢复、schema v2 迁移、每卡固定强化抽样、事务回执、历史奖励兼容及签名授权、有限挑战材料、已知辅助来源与固定字节导出均已接入既有门面。没有新增 Autoload、运行技术栈或独立资产仓库。PC 的 desktop_compat 日期策略、平台取样器和时间状态机算法未改。

新源文件逐个不超过 200 行。对新增及改动 Python 文件使用 AST 做语法检查；对新改 GDScript 的字面 preload 检查目标存在，随后由实际 Godot 导入完成解析。上述检查不替代业务测试。

## 既有验收结果

根据 AGENTS.md 的启动专门条款运行既有验收，未新增测试案例。每次使用独立 APPDATA、LOCALAPPDATA 与临时目录；普通进程超时 150 秒，导入超时 300 秒；控制台及 Godot 日志各上限 8 MiB。原工程和真实玩家档案不参与运行。

| 既有验收 | 结果与证据轮次 |
| --- | --- |
| test_lazy_startup | 首轮通过，惰性资源与注册表入口有效 |
| test_lazy_audio | 首轮通过，123 条音效路径与缓存边界 |
| test_threaded_scene_loading | 首轮通过，接纳回调先于目标入树 |
| test_boot_to_menu（无头及图形） | 首轮与定向复验通过，实际菜单图像检查通过 |
| test_threaded_battle_route | 修复后通过，地图进入战斗、重开、返图、资源释放和档案连续性 |
| test_lazy_toolbar_modal | 首轮通过，按需创建与释放 |
| test_destination_picker | 修复后图形通过，路线、回退与输入锁无脚本诊断 |
| test_scene_transition_frames | 首轮通过，26 个真实呈现样本中 18 个透明度位于 0.02 至 0.98 |
| test_boot_to_menu 的既有 --confirmed-exit --exit-profile --exit-save-failure 分支 | 修复后及最终候选通过；备份受阻时保留会话，解除后成功保存退出 |

首轮暴露两处问题，已经处理：

- 原图鉴格式串中两处字面百分号需转义为 %%，否则编译错误传播到地图/导航路径。只改这两个字符位置。
- 既有战斗往返测试比较整份档案；新增挑战起止材料使完整字典正常变化。只从两侧独立比较投影中去除 integrity.challenge_evidence，继续比较所有资产、成长和其余完整性字段。

首次完整导入退出 0、没有 SCRIPT ERROR，但报告基线已有的 tests/adventure/test_r3b_owner_drop.tscn 文件头 BOM 格式诊断；该文件未改且不属于本轮必跑范围。后续增量导入未再次触发该场景诊断，不能将此表述为已修复整个仓库所有场景。

## 最终候选复验

全部运行时代码修正后，再次增量导入退出 0，用时 9.31 秒，无脚本、解析错误或警告；再次运行图形退出保存故障分支退出 0，用时 7.61 秒。Bootstrap 至可交互菜单单次观察为 1240ms，菜单视觉检查通过。该数值不是性能基线或前后加速结论。

最终退出日志包含 EXPECTED_SAVE_FAILURE_BEGIN / END、AUDIO_EXIT_SAVE_FAILURE_PRESERVED 与 AUDIO_EXIT_CONFIRMED_PASS；音频清理 pending=0、timed_out=false。隔离目录未遗留交换或故障夹具文件。

最终两次运行前后，73 个受检变更路径的 SHA-256 一致（排除文档和生成的 UID、导入旁文件）。字体导入旁文件已保持基线字节，新增 .gd.uid 由编辑器生成。最终轮仅复跑源码导入和既有退出失败路径；战斗、导航结果来自上一轮定向复验，研究输入边界来自源码审查。

## 独立源码审查

独立审查覆盖保存失败合同、Windows 更名语义、v1 血缘、旧状态回调、强化回执与重复激活、可选挑战材料、修改器资产回滚、奖励效果授权及导出边界。发现的问题在同一实施轮修复；最终限定复审没有剩余严重或重要问题。

主要裁定与代价见 [integrity_implementation_20261203.md](integrity_implementation_20261203.md)。本地签名只能证明授予声明；公开的本地抽样根并非秘密；最后一次文件检查不构成与任意外部进程之间的操作系统原子比较交换。新公钥目录仍为空，本轮没有签发真实奖励。

## 尚未实测的范围

- 强化概率、花盆保护、持久回执重放、系统原生双击与长双击间隔的专项业务验证。
- 双进程竞争、外部并行覆盖、在交换各步骤终止进程、存储设备故障或断电。
- RSA 发行密钥的真实签发、导入、撤销端到端闭环与签发登记恢复。
- Android 真机与发行模板；完整时钟矩阵未运行，PC 时间策略不在此轮接入范围。
- 任意旧档全集迁移、备份恢复和云同步目录兼容性的实机矩阵。

原有退出故障案例覆盖的是“备份目标被占用及解除后重试”，不能替代以上磁盘交换故障场景。明确这些边界后，代码实现可交接，不能将启动验收写成全面反作弊认证。

## 维护与证据入口

- 产品边界与权威调用链：[offline_integrity.md](offline_integrity.md)。
- 奖励公钥配置、签发、导入及原证书取回：[reward_certificates.md](reward_certificates.md)。
- 本轮最小验收证据保留在 D:\Dev\PvZ\_review\integrity-evidence-20261203，索引为 startup-first-pass.md、startup-rerun.md 和 startup-final-check.md。逐项调用、退出码和日志在 startup-verification 的对应运行目录。
- 静态检查及明确提交清单为该证据目录的 static-check.json 和 stage-manifest.json。只提交本轮文件，不推送远端；主工作区已有的 torchwood_charge_ledger.gd.uid 保留。
