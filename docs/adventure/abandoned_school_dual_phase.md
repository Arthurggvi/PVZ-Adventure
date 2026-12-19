# 废弃学校双相施工记录

## R1/R2 与原生直射验证路径

- BattlePhasePolicy 归属当前战场，不扩展独立模式 BattleModePolicy，不新增 Autoload。
- SchoolPhaseRuntime 持有相位、计时、切换目标与提交代数；EraTransition 保留走片时间轴，仅在原断讯点提交，稳定态时长由策略持有。
- 黑白僵尸逻辑受击资格、负面效果登记、主动攻击及物理受击区域关闭；迷雾直行和房屋几何失败边界独立于战斗碰撞。
- 胶片植物攻击组件禁用但保留受击框；独立相位暂停与 SpeedTimer 的业务/零速暂停合成。
- 原生直射先验证节点级冻结/恢复，保留攻击上下文和穿透次数。弹体有效性与暂时冻结分离。

## 正式接入门槛

正式学校继续保留原走片逻辑，实验场景显式安装双相协议。投手、追踪、多段攻击、特殊植物、持续攻击特效、转职旁路与角色技能仍待适配。节点级蓄积是生命周期验证路径，不是最终高密度数据缓冲；暂用原生移动组件基础速度，既有状态时钟的完整暂停、迷雾视觉、正式难度尚待验收。

## Verification 2026-12-02

- Godot 4.7.2 headless editor script registration: no parse errors.
- `res://tests/adventure/test_school_dual_phase.tscn`: 31 passing assertions, exit 0, no SCRIPT ERROR/ERROR/WARNING in final log. Uses isolated APPDATA/LOCALAPPDATA and a fresh profile.
- Verified native scene, actual pea animation payload, frozen position and attack identity, film release, physical hurtbox, double request rejection, shovel return, natural cycle, pause, new spawn, bypass execution protection, forced retirement and one-shot breach.
- The intermediate retest found freed instances in deferred unregistration. Registry now uses WeakRef and revalidates reparenting, and the final run is clean.
- Evidence: `C:/Dev/PvZ/_review/school_phase_20261202/final.log`. No full roster, graphical or Android validation in this milestone.

## R3：原生弹药数据化与多弹口扩展（2026-12-02）

- 新增 PhaseAttackPayload、phase_projectile_buffer、phase_payload_art：普通待发弹药只存原生 PackedScene 与初始化参数、冻结来源、瞄准契约及跨行入射终点；无需逐弹 Node、Area2D、Timer 或粒子。每种弹药只树外采样一次真实贴图，每条攻击行共享一个画布。
- FIXED 固定射向、LOB 延迟投掷、TRACK 延迟追踪统一通过相位策略提交。黑白数据不保留 Enemy/EnemyGloPos；胶片释放时只查询当前真实合法敌人。投手无目标时落向本行末格，追踪弹保留原生无目标行为。
- 每物理步最多消费 64 份待发数据；采用前缀游标与分段压缩，不反复复制整个队列。已飞行弹体保留真实轨迹、命中次数与既有门禁；跨行弹恢复原生入行 Tween。母株离场不撤销已离手数据。
- 普通直射、三线、裂荚、原生投手、普通追踪与仙人掌已接入；杨桃原生逐弹观察者仍使用冻结实体，保证原有表现与回调。豌豆、双发及小喷菇的固定方向转职覆盖已声明无目标生产许可；复杂弹药仍由原生实例冻结，尚未完成转职矩阵验收。
- 迷雾自主运动独立乘数 0.8；保留非控制速度因素，避免叠乘或永久改写。当前 Ground 移动仍使用 R2 的基础速度直行近似，不代表每一物种的动画根运动速度已经逐一对齐。
- 仍然只在独立学校实验场景开启：高能瞬发、特化投手转职、持续范围攻击、灰烬、特殊植物/角色技能、既有状态时钟、完整迷雾视觉和正式阶段续战尚待适配。无目标落点和释放预算为本轮工程默认，未调整关卡出怪数值。尚未做图形或 Android 性能验收。

### R3 验收

- `payload-final/runtime.log`：42 项学校断言全部通过，最终日志无 SCRIPT ERROR/ERROR/WARNING。含原生豌豆、卷心菜、真实香蒲弹场景的延迟追踪载荷、0.8 实际移动与 1.0 恢复。追踪载荷测试不等同于香蒲本体完整种植链验收。
- `payload-variants/runtime.log`：23 项断言全部通过，最终日志无 SCRIPT ERROR/ERROR/WARNING。真实三线、裂荚、仙人掌、玉米、西瓜、杨桃；186 份待发数据全部释放，单步峰值 64，另有 15 颗杨桃冻结实例；验证母株铲除、跨行轨迹、飞行中冻结与命中次数保留。
- 证据目录：`C:/Dev/PvZ/_review/school_phase_20261202/`；测试独立档案。

- Ordinary split-pea regression `split-audit-regression/runtime.log`: 16 promotion paths, 4 targeting combinations, fast cadence, target loss, rift channels; SPLIT_RESULT=PASS, no script errors, warnings or failures.

## R4：非投射攻击快照与既有状态时钟（2026-12-02）

- PhaseCombatTask 与 phase_combat_queue 抽离灰烬、电击等非普通弹药的离手执行契约；原生爆炸形状、伤害、音效与特殊结算器冻结，真实目标只在胶片出现后读取。每物理步最多消费 8 份非投射攻击，独立于 64 份普通弹药预算；棋盘、冒险阶段或轮次身份改变时作废待发任务。
- 樱桃、毁灭菇、寒冰菇、火爆辣椒保留原生引信、占格和消耗。毁灭菇弹坑仍在原生消耗时创建，实际爆炸与梯子清理延迟；爆炸视觉在提交后转交战场，胶片执行才激活。未知且仍绑定母株的特殊爆炸回调不冒充独立载荷。
- 火龙草保留真实喷火第一带，黑白驻留且不伤害；胶片恢复攻击带推进与击杀火浪。持续地火、樱桃复爆、毁灭菇连锁等沿用原执行器并尊重相位。
- 闪电芦苇按原生放电帧捕获独立折射状态、伤害倍率、几何、转职参数及音色；母株铲除后仍以原生索敌与折射算法执行，表现沿用同一电弧资源池。PhaseVisualClock 为已释放的登记特效保存原 process_mode；不冻结全战场。
- 迷雾暂停原生冰冻、减速、黄油、眩晕及冻结恢复计时器；只恢复相位自己暂停的时钟。灼烧等周期状态、深寒、恐惧、沉默、冻结值和硬控韧性等不因相位拒伤而消失。0.8 自主移动乘数不变。
- 正式学校仍未启用：接触触发（地雷、地刺、窝瓜、大嘴花等）、其他复杂特化攻击与角色技能、完整转职矩阵、未登记的持续视觉、完整迷雾 Shader、Android 图形性能、正式难度与续战尚待验收。黑白爆炸暂存表现为隐藏待发实例，并非最终可见的冻结爆心演出。

### R4 验收

- `r4-combat-final/runtime.log`：39 项通过，四种真实灰烬引信、转职毁灭菇、火龙草驻留、胶片新种植引信暂停、恢复、既有灼烧及原生冻结时钟。
- `r4-reed-final/runtime.log`：16 项通过，原生芦苇无目标生产、黑白无伤害、铲除源株后仍真实首击/折射三个敌人、使用原电弧池。
- `r4-core-regression/runtime.log` 与 `r4-variants-regression/runtime.log`：42 + 23 项通过。四组学校共 120 项断言，无 SCRIPT ERROR/ERROR/WARNING。
- 普通关卡 `r4-ice-classic-audit/runtime.log`、`r4-doom-audit-final/runtime.log`：均通过。毁灭菇初次回归暴露原测试的屏外单位被越界清理后访问已释放引用；修正测试为真实待入场登记，并明确检查实例仍有效，未改变游戏越界清理。复测全通过、无日志错误。
- 全部日志位于 `C:/Dev/PvZ/_review/school_phase_20261202/`，独立存档运行。
- 普通关卡火龙草 `r4-snapdragon-audit-boundary/runtime.log`、`r4-snapdragon-audit-promotions/runtime.log` 均通过，无脚本错误/警告；含 48 份密集击杀火浪的单步预算与原生转职发射节奏。

## R5：架构审查、共享战局租约与接触攻击契约（2026-12-02）

### 审查结论
- 保留战场局部 BattlePhasePolicy，拒绝在物种脚本中判断关卡名称或学校状态。过去的 allows_actor_attack 同时承担准备与索敌，不能表达无目标准备、已承诺执行、被动触发之间的差异；R5 将 allows_actor_aim、allows_contact_execution 与原生产/执行许可分离。
- PhaseBattleLease 为两个待发缓冲及释放后弹体来源检查提供同一个棋盘/轮次/冒险阶段代数。相位往返不改变租约；同步伤害产生新战局时，旧批次不得继续消费或清除新代队列。
- PhaseParticipantRegistry 统一真实角色/弹体弱引用及重挂复核，学校导演压缩至 195 行。原生节点仍由战场拥有，切换时才读取登记快照。
- DetectComponent 保留原主动索敌接口，将纯候选资格与主动锁定分离。独立 contact/prepare 通知不设置 enemy_can_be_attacked，也不报告主动索敌成功；物理窗口恢复后重新检查已有重叠，而非等待碰撞重新进入。
- BombComponentBase.bomb_once 明确返回提交结果，拒绝时不消费引信或转移原生视觉；接触引信必须在接触执行窗口兑现。主动引信不能在胶片生成新攻击。母株、视觉与准备的独立执行器之间的所有权边界显式化。
- 地刺/地刺王在黑白用原生动画关键帧提交 PhaseContactPulse，胶片兑现真实接触、原生车辆反击与耐久规则；脉冲仍附着真实占格，源株失效或迁移则取消。此为接触攻击与独立离手弹药的明确语义选择。
- 土豆雷埋伏与出土准备在黑白推进、胶片暂停；已武装陷阱只在胶片的真实接触中引爆，不将检测结果写回植物锁定。独立耦合弹接入执行时钟，但尚未完成学校转职地雷整套矩阵。
- 尚未正式启用学校。大嘴花/窝瓜需要目标相关的动作、命中和消耗事务，磁力菇需要装备领取事务：其独立 Selection.collect 路径仍可能绕开普通检测器，必须在正式接入前完整适配，不以临时放开索敌或简单屏蔽整个物种替代。R3 基础组件的脚本路径判定仍是保守的临时能力白名单，后续应改为明确的武器能力声明。未完成的转职执行器、迷雾视觉、整图性能与续战均是发布阻断项。

### R5 验收
- `r5-contact-final/runtime.log`：33 项通过。真实地雷、地刺、地刺王；黑白无伤害/无锁定、胶片原生接触结算、拒绝接触提交保留原生引信及视觉、胶片不重复生产脉冲、新地雷准备冻结及恢复、战局租约不随相位切换、轮次变更同时清空两类待发队列。
- `r5-core-final/runtime.log`、`r5-variants-final/runtime.log`、`r5-combat-final/runtime.log`、`r5-reed-final/runtime.log`：42、23、39、16 项通过。五组学校合计 153 项断言，全部退出码 0、无 SCRIPT ERROR/ERROR/WARNING。
- 普通关卡 `r5-spike-audit-original/runtime.log`、`r5-spike-audit-promotions/runtime.log`、`r5-spike-audit-boundary/runtime.log`：3/3 通过，退出码 0、无日志错误/警告；真实多目标、地刺/地刺王每秒节奏、载具反击、转职伤害、16条路线与边界用例。
- 所有日志位于 `C:/Dev/PvZ/_review/school_phase_20261202/`。仅 Headless 验收，不代表图形效果、全物种和 Android 性能已验收。


## R6 — 技术债清理：目标动作事务、武器能力、铁器所有权与执行时钟

### 决策与所有权

- `AttackComponentBase` 声明无目标准备能力，`AttackComponentBulletBase` 统一组合原生载荷能力和当前回调的 `PayloadTargetRequirement`；`install_shoot_override` 原子安装回调与目标依赖，直接替换回调采用保守的真实目标要求。不再识别脚本路径、物种或旧回调身份。
- `PhaseTargetAction` 管理 EMPTY / PREPARED / EXECUTING 三态。每个源株只持有一份准备凭证，凭证绑定战场租约及原地格，不持有目标。仅在允许执行的窗口临时查询实际合法目标；未命中或未取得装备不消费准备凭证。源株死亡、租约失效或尚未提交时地格变化清理事务；已经提交的原生动作在执行窗口关闭时暂停，恢复时继续，方法轨去重、补间与姿态保留。
- 大嘴花、窝瓜、磁力菇共用上述事务与现有原生伤害、消化、落地、装备规则。大嘴花必须真实吞噬才开始消化。窝瓜的原生落地结算拆入 `squash_native_landing.gd`，动画消耗回调与真正死亡区分。普通关卡不创建相位事务。
- `IronNode.try_claim()` 是独占领取入口，吸附周期同步保留领取批次，拒绝重入与重复领取。相位资格在装备/护甲实际变更之前检查，消化到期时如果执行窗口关闭，实际转化和投掷延迟到下一窗口，消化计时本身不额外重置。
- `PhaseExecutionClock` 替换旧 `PhaseVisualClock`，统一登记已提交执行器、效果和动画参与者，并与既有弱引用参与者注册表共享生命周期；原生异步落地通过可暂停计时及执行窗口等待继续，不创建并行学校战斗循环。没有新增 Autoload。

### 验收（隔离玩家目录，Godot headless）

| 测试套件目录 | 结果 |
|---|---|
| r6-target-verified | 33 项通过 |
| r6-target-promotions | 22 项通过 |
| r6-core-regression | 42 项通过 |
| r6-variants-regression | 23 项通过 |
| r6-contacts-regression | 33 项通过 |
| r6-combat-regression | 39 项通过 |
| r6-reed-regression | 16 项通过 |
| r6-chomper-audit / r6-squash-audit | 2 组通过 |
| r6-magnet-audit-final / r6-magnet-promotion-audit-final | 2 组通过 |
| r6-split-audit | 1 组通过 |

共 12 组通过，学校 208 项断言，所有上述运行日志未出现 ERROR、SCRIPT ERROR、WARNING 或 SCHOOL FAIL 行。核心新增验证包含装备竞争只领取一次、拒绝无效执行、无实际目标不消费、切相位续播、窝瓜王异步落地暂停与恢复、磁力菇消化到期延迟兑现、护甲与实际铁器耐久相等、回调替换不会继承旧的无目标权限。

R5 明确列出的三项结构债已经由统一协议替换；不等于全工程或全转职能力完成。学校正式入口仍不启用。复杂特化攻击、僵尸独立行为入口、剩余持续效果的逐类接入、存读档与正式关卡全流程、图形表现和 Android 性能仍须独立验收。没有修改正式关卡配置或并入其他工作树改动。


## R7 - phase presentation and exposure history

- School-owned presentation, material pool and bounded history are subscribers of the phase runtime; they do not own combat or execution eligibility. Shared surface channels retain native material color, clipping and uniforms. The original phase transition is unchanged.
- Mist uses a reusable 128x128 procedural noise texture and shared materials, with at most three wisp instances per actor and depth-banded MultiMesh batches. OpenGL instance-uniform allocation was rejected after a real rendering failure; the final implementation uses shared group uniforms instead.
- Pending payload art is grouped by real muzzle, scene and direction. Frozen flight history stores up to four actual rendered transforms. No historical sample is a combat entity.
- Native immunity tint is now independent of phase immunity.
- Graphical recorder: tests/adventure/record_school_phase_visuals.tscn, registered school background, Compatibility / NVIDIA RTX 5060 Laptop GPU, 1066x600 at 30 FPS, 11-second exported MP4. Preview: https://files.catbox.moe/5yh0xi.mp4 (range GET verified).
- Logs: C:/Dev/PvZ/_review/school_phase_20261202/visual-approved/runtime.log (10 PASS); visual-core/variants/combat/contacts/reed/target/promotions-regression (208 PASS total, all exit 0). No errors or warnings in these final runs. The recorded scene contains 31 actors; 36 zombie wisps or 57 plant wisps in 12 cached depth batches. These are measured scene counts, not Android performance results.
- Formal school enablement remains unchanged. Full 100-zombie / 40-plant / 1000-payload stress comparison and Android device validation remain outstanding. The headless editor scan also reported a pre-existing unrelated test_r3b_owner_drop.tscn parse diagnostic; no unrelated files were changed to suppress it.

## R8 - missing face and corrupted identity

- Both factions use the same composable phase shader: local black facial void, staggered scanline/block corruption, and a restrained residual highlight. The effect follows the native mist state and leaves solid-phase appearance intact. No new screen pass or generated artwork.
- Face geometry is authored as source-UV data (353 original texture profiles; 28 atlas pages with 2120 subregions). Atlas coverage is computed from geometry, lazily cached, at most 512 pixels per axis. Materials are shared by source/profile/faction, and native uniform ownership is preserved.
- Native runtime and offline atlas compilation retain numeric source-UV provenance, not source Texture2D references. The shader remaps packed UV back to canonical source UV. This fixes lost zombie face identity after packing without bypassing the atlas optimization. Rebuilt all 45 offline bundles.
- Verified real graphical preview: 37 actors; both factions have actual face bindings, 13 SCHOOL PASS assertions, zero failures. Video: https://files.catbox.moe/sauwz9.mp4 (HTTP range GET verified). Logs: face-mixed/runtime.log; face-r4-bake-final/runtime.log; face-baked-equivalence/runtime.log (45 equivalent cases); seven face-regression-* suites (208 assertions).
- Representative mixed roster rendered and reviewed, not an exhaustive per-animation inspection. Formal stage enablement unchanged; dense-wave and Android performance validation remain outstanding.

## R9 - native locomotion speed in mist

- Root-motion Ground actors no longer use the unrelated default ori_speed=20. NativeRootStride reads actual authored ground-position movement clips, the current native animation state, the original animation rate, nested TimeScale parameters and world-transform stride scale. Clip discovery uses the original animation graph and movement cue, not per-species hardcoded speed values. Non-locomotion poses retain the last valid native stride. The native Ground path outside mist is unchanged.
- Speed actors retain ori_speed and the native travel-rate multiplier; temporary tackle/windup zeros do not erase the last positive travel rate. Explicitly disabled stationary movement stays stationary. Existing random, tier, action acceleration and non-control movement factors remain active. Existing hostile control is not consumed as motion; the existing phase-speed refresh uses the native signal path to restore the actual Speed-mode cache on return to film. The school multiplier remains exactly 0.8 and is applied once.
- Actual 60 Hz free-movement comparison: 12 species, 12 seconds of native travel per phase, same original animation cycles. Measured film/mist average ratios: 0.79994-0.82558 (the ideal multiplier on authored mean stride is 0.8; native Ground sample/rebase and cycle oscillation cause a small observed difference). Pole run/spent nominal speed 33.168/24.052 px/s in this fixture, paper calm/rage 14.565/29.129.
- `mist-speed-final-mist_speed`: 76 passes, 0 failures; all seven existing school suites: 208 passes. All eight school runs exit 0 with no errors or warnings. Ordinary advanced tier and All Star source smoke tests pass. The cone trait suite fails eight identical assertions before and after this fix, reproduced using an isolated overlay with original pre-fix movement files from 885ede85. This unrelated existing failure was not altered.
- Evidence: C:/Dev/PvZ/_review/school_phase_20261202/mist-speed-final-*/runtime.log and mist-speed-ordinary-*/runtime.log. No full special-action matrix or Android graphical stress test claimed; formal school activation and spawn pools unchanged.

## 2026-12-04 正式入口修正

正式注册场景 abandoned_school_battle.tscn 显式开启 enable_combat_phases，表现层保持开启。现有逻辑及图形验收入口统一读取 AdventureStageRegistry 的 battle_scene，删除仅为开启双相开关存在的继承测试场景，防止预览与正式入口再次分叉。Godot 4.7.2 实际加载正式关卡注册资源并实例化 PackedScene，核对 combat=true、presentation=true，退出码0。完整核心回归及图形录像复验在初始化隔离档案时被现有桌面写入门占用阻止（127.0.0.1:43871）；没有关闭玩家进程或改写写入门。特殊僵尸动作边界、完整关卡实战、Android 压测未完成。未打包发布或改变存档。
