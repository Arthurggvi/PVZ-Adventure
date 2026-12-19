# 原生密集战斗优化实施与验收记录

> For agentic workers: use executing-plans continuously; retain independent source review. 用户已授权依据诊断实施，低风险R5可接入，剩余优化由实施者决定，不再请求重复批准。

**Goal:** 在不改变伤害、事件时序和可见表现的条件下减少已确认的画布重建与命中查询工作，保留真实整帧收益。

**Architecture:** 沿既有共享特效层和DamageTransferEffect实施。物理阶段的视觉数据仍立即入账，仅将未呈现的重绘请求合并到同周期普通更新；固定三角形/凸四边形primitive为独立隔离候选；单次保护者竞选提前应用原排名谓词。不会建立新全局缓存、伤害旁路或新技术栈。

**Tech Stack:** Godot4.7.2/GDScript、Windows Compatibility/OpenGL；官方引擎，Python只用于离线验证。

**Spec:** ../native_cpu_diagnosis_20261203.md；用户2026-12-03实施授权。

## Global Constraints

- 当前冻结源HEAD为d8ced09864e9f1e224423203bc76fe483c34714d，新的A/B不复用旧版本数字。
- 正式工作区D:\\Dev\\PvZ\\PVZ-Adventure只在候选通过后接入；所有采集在本轮独立快照和隔离user://中串行运行。
- 35植物/48五阶目标负载、原攻击/碰撞/伤害和事件顺序不变；不能以减少效果/采样/画质换收益。
- 每次游戏运行150秒上限、每份日志8MiB上限；保留失败，不覆盖结果。
- 默认不运行全套测试。按既有性能协议执行针对性性能与行为/视觉验收；一次性验证源仅归档、不加入正式场景或发行包。
- 新运行文件不超过200行，新增变量和接口使用中文注释，所有权局部明确。
- 只提交本轮文件，本地commit，不push；保护并行玩法提交及原有未跟踪uid。

## Review Focus

- 物理事件后立即暂停：新视觉状态当帧仍提交，原寿命冻结。
- 普通更新之后触发事件：仍即时请求，不能延迟首帧。
- 最后效果到期、隐藏重现、出入树：清空命令及资源生命周期完整。
- 保护者近似同距、破甲与出屏：原候选遍历顺序和排名规则不变。
- 新几何路径颜色精度：不得把API数学形状相同当作最终像素一致。

## Task 1：冻结当前输入并复现基线

- [x] 冻结18552份源码/逻辑资源与14783份导入缓存，建立SHA清单，源码前后相同。
- [x] 安装既有诊断入口；不覆盖正式效果脚本。
- [x] 官方固定基线完成，961 shots/4022 hits与历史严格摘要一致；P95 28.785ms。
- [x] 后续统计完成同源三对固定/自由交错组，记录其他Godot进程与资源环境。

## Task 2：共享画布的物理阶段重绘合并

Files: scripts/adventure/research/{torchwood_pass_visual.gd,cactus_effect_layer.gd,umbrella_promotion_visual.gd,transient_visual_redraw.gd}。
Interfaces: 原emit/trigger及_process/_draw不变；私有子节点request_redraw仅处理请求。

- [x] 原生源码确认process_frame前后两次flush及pre_draw边界；排除过早/过晚方案。
- [x] 局部helper候选就绪；ALWAYS处理，连续活跃期间不反复注销以免处理组重排。
- [x] 核对固定事件与HP、每周期draw信号及未profile帧时间。
- [x] 核对暂停/迟到事件/清空/出入树和同参数画面，拒绝不等价候选。

## Task 3：独立多边形缓冲候选

Files: scripts/adventure/research/{torchwood_pass_visual.gd,umbrella_promotion_visual.gd}。
Interfaces: 固定三点与凸四点单色填充改primitive；七点外焰保留polygon，透明顺序和AA弧线不变。完整七点三角化探索未接入。

- [x] 确认原polygon的VBO/IBO/VAO生命周期与primitive路径；确认FP16颜色差异。
- [x] 分别验证单项帧时间、同状态像素与候选组合；无可靠净收益或画面超限则撤回。
- [x] 不把命令/顶点数量增加与缓冲减少混为必然收益。

## Task 4：保护者竞选的短路查询

Files: scripts/character/components/damage_transfer_effect.gd。
Interfaces: select_protector与所有调用方不变；原排名谓词在资格查询之前检查，不跨命中缓存。

- [x] 对照原生getter及唯一派生脚本；查询没有游戏同步回调，内部变换懒缓存不是玩法副作用。
- [x] 同源固定/自由A/B，检查选中者、每击结果及完整战斗事件摘要。
- [x] 若只有局部查询减少而没有可复现收益，记录限制，不夸大整帧效果。

## Task 5：组合接入与交付

- [x] 分开记录各候选作用及组合重复结果；审查互相覆盖的torchwood文件。
- [x] 独立审查最终源diff、事件/视觉结果与生命周期。
- [x] 候选通过后按源SHA检查正式工作区，接入并核对当前版本；仅修本轮冲突。
- [ ] 更新正式性能协议/交接入口，归档原始证据、失败和R5处置；本地提交。
- [ ] 保留必要复现源，清理本轮临时工程、隔离档和可重建缓存。

## Rulings / progress

- Ruling: 按项目既有协议使用独立运行快照，而非再建立另一个Git工作树；正式接入时逐文件SHA检查，保护其他施工。
- Ruling: R5-A–G未找到可以立即独立上线的低风险新增片段；部分有效闲置更新已正式存在，剩余代理有实际失败收尾缺陷，继续隔离。记录见p5_review.md。
- Ruling: 不运行全套测试；以本任务必需的真实负载、逐击和视觉/生命周期验收作为候选门槛。

## 实施结果与范围修订

- 三层合并105次精确对照通过；最终组合容量上限追加119次精确对照通过。两个较早primitive严格FAIL（原始通道最大1/255）保留，独立审查采用本设备/输入内≤2/255有界颜色精度接受，状态/时序仍须精确。
- 火命中资源额外精简10条恒定默认变换轨，21→11；92次像素/属性与36项生命周期检查通过。两次检查器失败及修前源码保存，生产源码未为迎合探针而改变。
- 12次主验收之外另有18次探索，不混入中位数。固定P95 28.617→26.006ms，自由37.787→32.885ms；固定max与buffer/video峰值反向变化均披露。
- 全量18552源码/资源、14783导入缓存核对通过，六份已测源码按原SHA守卫接入正式工程；无关torchwood_charge_ledger.gd.uid原字节保留。
- 本计划在证据封装前冻结；剩余封装/提交/清理的最终事实由archive_identity.json、cleanup_record.json及该记录的Git历史承载，不在原始计划中预写成功。
- 项目总交接与_reference原件在本轮前已分离且有不同内容，原位校验保护触发后未改两者。本轮维护性能权威协议performance_architecture.md及专门实装记录。
