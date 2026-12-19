# 最终原生优化组合：独立证据复核

审阅日期：2026-12-03。冻结基线为 `d8ced09864e9f1e224423203bc76fe483c34714d`。本审阅只读取源码、既有运行报告和日志，并重新计算摘要、输入哈希与已保存 PNG 的像素差；没有启动 Godot、改正式工程或执行接入脚本。

## 1. 当前结论

**本次源码与已完成运行证据的复核未发现剩余合入阻断；火焰命中特效专项已由 `impact_final_03` 关闭。** 性能三轮主验收完整，独立计算与现有汇总一致。两次 primitive 严格像素失败有效，最终只能明确采用本设备、已测输入下的有界颜色误差接受，不能写成整体逐字节一致。正式接入仍应绑定协调者的最终全量输入 SHA 核验，本文不代替该核验或接入操作。

| 审阅项 | 结论 |
|---|---|
| 最终六文件身份及差异 | 与 `final_source_identity.json` 全部一致；没有范围外业务改动 |
| 性能主验收 | baseline/final × fixed/free × 各三次，共 12 次；四组各 3/3 可汇总 |
| 探索数据 | 18 次，仅作机制与候选筛选证据，没有进入主验收中位数 |
| 固定组业务状态 | 六次均精确一致：shots、hits、trace、48 项 HP、48 项 positions |
| 画布视觉与时序 | 重绘合并严格通过；primitive 有两次原始 strict FAIL；最终容量覆盖独立 strict PASS |
| 护卫竞选 | 原版/候选各 11 个边界案，承伤者、扣血及一次性通知一致，日志均 PASS |
| 火焰命中特效 | 静态轨表已核实；第三轮 92 cases/36 checks 全 PASS，来源、五事件顺序、属性、原字节及回收检查通过；前两次失败留存 |
| P5/R5 整套 GPU 代理 | 本组合未包含；其回退与退出缺口仍不应被此次原生优化验收覆盖 |

### 已关闭：火焰命中特效专项门禁

独立读取 `impact_final_03/impact_equivalence_report.json`、`validation_status.json` 和 `engine.log`：官方 Godot 4.7.2、Windows、`gl_compatibility`、time_scale 1；92 个 capture 和 36 个 checks 全部通过，原始 RGBA8、真实节点状态与 extra 状态均相同，最大 RGBA 差为 [0,0,0,0]。外部 runner 为 exit 0、`errors=[]`、`failure=null`，引擎日志只有正常启动与 `IMPACT_EQUIVALENCE_PASS cases=92 checks=36`，没有脚本、资源或退出诊断。

四个场景/动画资源的实际 SHA 与报告和冻结 manifest 一致；候选 `.tres` SHA 仍为 `4b8896cc2d2c8cd7273bec77c62d5ddcf3513538de7553e250211878dde4e39b`。独立复核 reference 的派生字节，`.tres` 只删库头 UID，`.tscn` 只换动画库路径。运行时 `input_track_identity` 确认两侧独立资源、真实 21/11 轨、准确十个删除路径、保留轨顺序与全部被审计元数据相同，实例实际绑定自己的库。远端六个最新探针脚本的实文件 SHA 与本地审阅版本一致。

已直接比较本地 v1→v2→v3 差异：第一次只修复条件表达式导致的 `Array[float]` 赋值错误；第二次修复把正常 reparent 离树误认为最终释放的检查。新 `_complete_log` 不仅允许两次离树，而是要求每个实例**恰好**满足：

`reparent_exit → reparent_enter → started → finished → free_exit`

三种材质合计 10 个真实激活实例（原/候选各 5 个）的原始 details 已用独立 Python 谓词重新核算：开始/完成各一次、重挂离树/再入树各一次，重挂与开始均在 activation_frame 且 queued=false；完成帧晚于开始帧，最终退出与完成同帧且 queued=true，动画名均为 `fire_done`，两侧完整事件记录相同。源码另要求所有被激活对象确实失效、贯穿模板仍有效且未播放；三种 `native_recycled_*` capture 的两侧最终画布均全透明。额外事件、异步重挂、提前销毁、缺少释放或残影仍会失败，检查门槛没有被弱化。

poses、lifecycle、burn 覆盖均完成；普通关键帧两侧/子帧 37 项、两种 shader 各 6 项，另含原生暂停、贯穿克隆、图鉴求值、灼烧续时、至少两次原生循环、抑制期间继续推进、到期回收和重建。该窄探针没有验证伤害/HP 或净化来源合并；这项限制保留，不能将其概括为完整战斗逻辑验收。

`impact_final_01` 的脚本类型错误日志仍保留；`impact_final_02` 的 92 个 capture 全相同，但三个 `native_complete_*` checks 因旧检查只接受一次 tree_exited 而 FAIL，其报告也保留。第三轮没有改变六个生产候选文件，没有降低像素门槛，没有改动画时钟；无需据此重做已完成的 12 轮性能采集。

## 2. 性能数据的独立复算

直接读取 12 轮的 `report.json`、`status.json`、`variant.json`，重新核对三类输入的 SHA-256，全部与 `optimization_analysis.json` 记录相同。12 次均 `status.ok=true`、`exit=0`、空 `errors`、无 `failure`；phase 外线程事件为 0。每层 `connected_nodes=1`，重绘 timing overflow 为 0。

主表算法为各轮 `report.frame_ms` 分位点的中位数；max 是三轮最大值中的最大值。未拼接全部帧后重新取分位点。完整 `post_draw → post_draw` 周期的 mean 与主表分位数分开列示。

| 模式与指标 | baseline | final | 变化 |
|---|---:|---:|---:|
| fixed：完整周期 mean | 24.988876 ms | 22.903495 ms | −8.35% |
| fixed：report P50 | 24.770 ms | 22.884 ms | −7.61% |
| fixed：report P95 | 28.617 ms | 26.006 ms | −9.12% |
| fixed：report P99 | 29.936 ms | 27.992 ms | −6.49% |
| fixed：report 最大帧 | 31.533 ms | 34.616 ms | **+9.78%** |
| free：完整周期 mean | 32.812218 ms | 27.201694 ms | −17.10% |
| free：report P50 | 32.485 ms | 27.331 ms | −15.87% |
| free：report P95 | 37.787 ms | 32.885 ms | −12.97% |
| free：report P99 | 40.742 ms | 35.991 ms | −11.66% |
| free：report 最大帧 | 43.594 ms | 38.325 ms | −12.09% |

固定组三轮 P95 的 baseline 范围为 28.595–28.688 ms，final 为 25.877–26.428 ms；自由组分别为 37.118–38.309 ms、32.844–32.924 ms。每个候选重复的 P95 都低于本模式全部基线重复，足以报告本设备/夹具下重复观察到收益。只有三轮，不应表述为严格统计显著、跨设备性能保证或每个子优化各自都有可测净收益。

### 必须保留的反向指标

固定最大帧由 31.533 升至 34.616 ms；该最大值出现在 `accept_final_fixed01`，后两次 final 最大值分别为 28.877、30.216 ms。可以将它如实列为一次峰值，不能据短样本断言原因或称全部尾部都改善。

固定模式引擎计数也不是全面下降：

| 三轮峰值中的最大值 | baseline bytes | final bytes | 差值 |
|---|---:|---:|---:|
| buffer_bytes | 81,634,148 | 90,138,152 | **+8,504,004（约 8.11 MiB）** |
| video_bytes | 175,522,200 | 184,026,204 | **+8,504,004（约 8.11 MiB）** |
| texture_bytes | 93,888,052 | 93,888,052 | 0 |
| static_bytes | 457,514,924 | 457,279,490 | −235,434 |

这些是引擎报告的资源峰值计数，不是进程 RSS 峰值，也不直接等于物理显存驻留。当前证据没有将增长归因到具体分配路径。新增三个共享层 helper 与 fixed 的节点峰值增加 3 相符；不能把“不新增逐弹节点”写成“不增加任何节点”。上述指标需在收益结论旁披露，目前没有证据将它们视为功能失败。

## 3. 统计实现及运行条件

已阅读 `analyze_optimization.py`、`optimization_metrics.py`、`optimization_aggregate.py` 及其实际引用的 `native_diagnosis_audit.py`。结论如下：

1. **验收集合明确。** 只有 `accept_` 组进入重复统计；恰好三次、全部可汇总、组内来源/条件相同才标记完整。18 轮探索没有混入 12 轮主验收。
2. **业务比较不放宽。** `LOGIC_FIELDS` 包含 shots、hits、trace_sha256、hp、positions，使用稳定 JSON 精确比较。缺字段不会被判为相同，数组逐目标记录不一致索引。
3. **周期边界正确保留。** 原分析器从连续相同 post_draw 边界组成周期，物理补步中的全部 `1→0` 间隔参与累计；阶段未知边、顺序/物理计数异常与记账误差都有检查。没有将各阶段 P95/P99 相加。
4. **重绘分母合理。** 按完整周期 `end_process_frame` 选择，零重绘周期仍占样本；没有只用发生绘制的帧作分母。本次三层均只有一个连接节点，因此多次 draw 可解释为同层本周期的重复构建。
5. **CPU 口径没有偷换。** 主线程 CPU 取外部线程累计值除对应墙钟；普通/物理/draw 阶段是墙钟区间，不能与 CPU 占比相减或标为独占 CPU/GPU 时间。
6. **跨组条件由本次补核。** 分组器只检查组内条件一致，没有自动阻止 baseline/final 使用不同条件进行 delta 比较；本次独立检查实际 12 轮，同一模式跨组完全相同。因此当前结果不受此工具泛化缺口影响，不要求为本次结果另写测试。

实际条件均为同一官方 Godot 4.7.2 可执行路径、`profile=false`、`ablation=full`、夹具 revision 5、60 physics Hz、max physics steps 8、35 株植物与 48 只僵尸。fixed 每轮 report 为 300 个物理步，完整周期范围是 299 周期/299 物理步/0 补步；不应将这两个窗口混写为同一计数。

free 的完整周期数 baseline 为 241/249/243，final 为 293/294/295；补步总数 baseline 为 238/231/236，final 为 188/186/185。该模式的事件数与 trace 随实际运行演化不同，不能把自由组当作逐击业务等价验证，或将全部自由组收益归给一个动画函数。

其他 Godot 进程没有关闭，验收各轮可见累计 CPU 增量约 0.531–1.062 秒，且有非零活动。before/after WMI 窗口覆盖整个 runner 和预热，只是观察证据；不是后台负载受控，也不排除 GPU 或其他未测竞争。不能把它写成“没有其他 Godot 干扰”。

## 4. 业务与源码范围

### 共享重绘 helper

最终三层只将事件入口的物理阶段重绘请求合并；原 `_process` 的 elapsed/age 推进、过期剔除、清空后的 `queue_redraw()` 和处理开关保留。helper 不读取或推进业务时钟，普通阶段仍立即请求 redraw，暂停仅提交已经发生的脏状态，离树清 pending。晚普通发射、暂停、过期空画布、隐藏恢复、离树/入树和 `request_ready()` 边界已有局部运行覆盖。

helper 的所有者是对应画布私有子节点；本结论不覆盖独立 reparent/free helper、新增强制 `force_draw` 调用或未审计线程模式。其在暂停时可能有无工作的普通回调，不能宣称暂停零开销。

主验收中的每周期 draw 均值中位数支持实际减少重复命令构建：

| 层 | fixed baseline | fixed final | free baseline | free final |
|---|---:|---:|---:|---:|
| Torchwood | 1.6923 | 1.0000 | 2.2691 | 1.0000 |
| Cactus | 1.5017 | 1.0000 | 1.9506 | 1.0000 |
| Umbrella | 1.6154 | 1.0000 | 2.1070 | 1.0000 |

这是命令重建次数证据，不是每层节省毫秒的独占归因。

### 护卫竞选前置

最终代码保留原有 `distance < closest or (is_equal_approx(...) and ...id...)` 的完整谓词、遍历顺序和更新条件，只把不能胜出的候选资格读取提前跳过。无资格的近候选不会更新胜者；近似同距的略近/略远两个方向没有被简化成普通排序。静态等价依赖被跳过的资格 getter 没有业务副作用，已有 `final_source_review.md` 对正式实现的审计支持这一条件。

独立读取 `protector_baseline_01/engine.log` 与 `protector_combined_01/engine.log`，各 11 个案全部 PASS；两个日志中每案 receiver、四角色 losses、单次 received 通知相同。六个 fixed 性能报告另全部满足：961 shots、4022 hits、trace `4e0ef35898f4407dc2a3ff3f5203a0ebcc88c682c24a246484fe70605cbd3e1b`，48 项 HP/positions 无差异。

### 火命中资源

独立解析原/候选资源得到 21→11 轨，只删除原索引 `1,2,3,4,8,9,10,11,16,18`；按路径归一轨号后，11 个保留轨块完全相同。删除项是 Anim_flame/Anim_done 的 position、rotation、scale、skew 及 Layer 1 的 rotation、skew。未改场景默认值与这些恒值一致。

这证明改动范围准确；真实消费者运行门禁也已按第 1 节完成。当前探索中的单项 impact 或 combined/combined_impact 短窗差值不足以给该资源单独声称净收益；本次可报告的是最终组合的重复结果。

## 5. 视觉原始结果与允许的表述

独立读取四份原始 `visual_equivalence_report.json`，全部 state 字段存在；逐案 `same_state=true`，每轮实际时序覆盖均 21/21。原始状态如下，不能互相覆盖：

| 目录 | capture 数 | 原严格结论 | 非同字节案例 | 全部案例最大 RGBA 差 |
|---|---:|---|---:|---|
| visual_coalesced_01 | 105 | PASS | 0 | [0,0,0,0] |
| visual_fixed_primitives_01 | 105 | **FAIL** | 1 | [1,1,1,1] |
| visual_combined_precision_01 | 105 | **FAIL** | 1 | [0,1,0,1] |
| visual_final_density_01 | 119 | PASS | 0 | [0,0,0,0] |

第一次 primitive 失败为 `timing_umbrella_ready_reenter_2`，334 个差异像素；combined precision 失败为 `timing_umbrella_reenter_2`，295 个差异像素。后者已从保存的两个 PNG 独立复算：384×288 RGBA8、295/110592 像素变化、最大 [0,1,0,1]，仅一侧 alpha>0 的像素为 0/0。

追加 density 覆盖 69 个几何案，其中 15 个 dense：torch 的两个 morph 各 3 相位、每侧实际 48 记录；umbrella 三种 kind 各 3 相位、每侧实际 40 记录。不是只有 dense 名称而没有达到容量。其 strict PASS 只增加容量/相位证据，不会使旧 FAIL 失效。

源码审查已经指出 Compatibility primitive 与 polygon 的颜色通路存在 half/float 精度差异；上述非零结果与此相符。可接受的结论是“本设备、Godot 4.7.2 Compatibility 的已测案例，颜色误差不超过 2/255，状态/时序保持一致；两次逐字节失败仍保留”。不能外推为所有颜色、所有相位、任意叠加量或其他 renderer 的数学误差上界，也不能用历史 R5 的阈值自动宣布本候选通过。

## 6. 证据身份与追溯

远端证据根：`D:\Dev\PvZ\_review\native_optimization_20261203`。

- 主分析生成时间：`2026-12-03T02:24:13.735276+00:00`；`optimization_analysis.json` SHA-256：`21afa1d85e83fe306cee679b0e2ad5a1b1f91bbfa0f45be32f3e6428ada12805`。
- `analyze_optimization.py`：`957781c23fcc9586d509816a27f3351ae916c000f1f750864b0e23f12b33ebf5`。
- `optimization_metrics.py`：`e46ad5173aaf9db2e68c3158daca31d52679567208694a77656af54e54bd3489`。
- `optimization_aggregate.py`：`9ce89dc9f21b6ddd85024f171abad3083d301400425f85e11468f535424e779a`。
- 上述三脚本的本地实文件 SHA 与分析报告记录一致；本地 `final/` 六文件 SHA 与 `final_source_identity.json` 及六轮 final 的来源映射一致，六轮 baseline 的五个原文件 SHA 与本地原版副本一致，helper 在 baseline 中不存在。
- coalesced 视觉报告 SHA：`0874758134eeff3be89c475c3ddac46e69a3d82aec86307cea2d1eea2abe53db`。
- fixed primitive 视觉报告 SHA：`9bffdd13320a1b9496cb23ac266b5ce3c52df55fdac74d13500d52e3af53c7c4`。
- combined precision 视觉报告 SHA：`4a6dac65380b9517be22591cedfc8b1d927411f2ba486a3eec222b9ecf2900f6`。
- final density 视觉报告 SHA：`74f67cb0781916cecda0d1d78b3538c30296075aacb6dbd1754e60c48003718c`。
- 火命中第三轮 `impact_final_03/impact_equivalence_report.json` SHA：`8a2e8d3bab541dd7b7435d5aa393f049177e2c21ea4d9a743e37c0f5db543d28`；保留的第二轮 FAIL 报告 SHA：`ff62e416f2fb08ea66ed40d32efeabeeabf81804b84919d23afaccab102c9216`。
- 五事件检查器 `impact_lifecycle_cases.gd` SHA：`0d2fddbb62d1cb05ce8e2ebeb93e70a99e28b7c61058f36157b9a164d5c41cce`；像素与总门禁 `impact_equivalence_probe.gd` SHA：`7b08f3be6a667b0cd7f5899f3c806c710932a23ee54db2690d918fdb003023a1`；输入与轨元数据核验 `impact_validation_support.gd` SHA：`2075ab9ba565124804e542acaa8d1ece0b93c18154a4c5e7057e97863ef9b01d`。
- 原始轨所有权与官方实现审计见 `optimization_candidates/final_source_review.md`；本报告独立复核差异、实际报告与计算口径，没有重复在线检索。

本报告不执行正式接入。协调者应将已关闭的火命中专项结论、最终输入核验与明确的 primitive 有界接受决定写入同一归档，并保持 P5/R5 冻结范围不变；fixed 最大帧与引擎 buffer/video 峰值的反向指标继续如实披露。
