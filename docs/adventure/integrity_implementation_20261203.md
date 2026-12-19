# 离线成长完整性实施计划与交接

日期：2026-12-03；基线 develop 2105128e8024895690e281ff73658d869c6b0cb7。
目标：同档官方客户端单写、强化同次固定抽样与持久回执、可恢复的存档提交、官方限定奖励签名及辅助来源记录。
架构：沿用 SaveService、AdventureResearchService、PlayerEquipmentService、AdventureSession；辅助协议为纯值模块，正式写入仍只有既有持久化门面。
技术栈：Godot 4.7.2 / GDScript；开发工具沿用 Python。设计依据 integrity_design_20261203.txt。

## 全局约束

- 用户已授权实现；PC 不接入新时间防护，desktop_compat 日历规则保持原样。写入门覆盖共享文件不属于时间策略变更。
- 不毁档、不自动封禁；冲突拒绝写入并保留可恢复文件。旧奖保留历史兼容资格，不自动冒充签名认证。
- 不新增技术栈、Autoload、全局资源缓存或每帧完整性扫描。新源文件 <=200 行，中文注释覆盖新增成员、函数、参数和局部用途。
- 隔离工作区 D:\Dev\PvZ\_review\integrity-20261203，分支 feat/offline-integrity-20261203。主工作区无关 .uid 文件保留。仅本轮文件本地提交，不 push、不打包、不改版本号。
- AGENTS 默认不添加/执行测试；启动接入涉及的现有七项启动测试与导航/图形验收按 AGENTS 的具体要求执行，使用隔离 user://、超时与 8MiB 日志上限。其它范围做源码/编译检查并如实记录未测项。
- 多人只编辑明确所有权文件；共享 git index 和提交由主代理串行管理。接口变化先通知相关所有者。

## 任务与文件所有权

1. 保存层：scripts/autoload/global/save_service.gd、save_file_store.gd 及提取的纯值/会话助手；scripts/persistence/*；Global 的早期写入门；UserManager / ConfigService / GameTimeService 的写入资格；cheat_backup 恢复入口。门失败必须阻止自动载入、自动保存和正常用户写入；共享端口冲突只给可重试反馈。负责事务元数据、原字节期望头、唯一候选、后台会话代际和恢复。
2. 研究与协议：AdventureState / AdventureSnapshotProtocol / PlantCardInstance；research_service / operation / transaction 及固定抽样、回执和迁移助手；research_window 最小请求上下文接入。每卡计数和回执与资产同事务，失败回滚，预览不抽样。对已有测试只改过时协议引用，不增加范围。
3. 官方奖励：player_equipment_state / service / binding / effects；reward_certificate 与信任公钥/验证投影助手；签发、验签、导入开发工具。新证书不信任仅 UID；不生成实际获奖事实，不把私钥入库。旧装备用历史兼容标记保留原效果。
4. 主代理接入：AdventureSession / ladder / rift 的有限挑战材料；修改器真实辅助入口；冻结导出副本；发行资源排除；整合评审、必要验证、文档和本地提交。

## 固定共享合同

- 保存层只调用 AdventureState.from_dict(data, profile_uid) 恢复档案。第二参数由研究任务新增且可选；v1 使用稳定 profile_uid 派生迁移随机根，v2 严格保存现有随机根。新档在第一次经济操作前完成根和身份持久化。SaveService 先 resolve 身份再构造 AdventureState。
- AdventureState 新增 integrity 域。研究任务提供纯值根/回执/来源容器，序列化 schema_version=2；旧五字段强化历史原样保留。辅助标记使用 integrity.mark_assisted(reason: String)；bounded challenge evidence 使用 integrity.record_challenge(entry: Dictionary)；来源与记录不是无作弊证明。具体字段由研究所有者集中定义。
- SaveService 提供 prepare_operation_context() -> Dictionary：等待并接纳己方后台结果后冻结 profile_uid、session_epoch、commit_id；失败为空。validate_operation_context(context: Dictionary) -> bool 仅验证当前会话与己方提交头，不接纳外部变更。重复已落盘 operation_id 先查回执再检查旧上下文。
- SaveService 的 save_now() bool 合同保持：false 表示候选未成为正式存档；清理失败不能在替换成功后返回 false。主档原字节摘要由读回与己方成功提交推进。
- 保存恢复使用 restore_profile_snapshot(path: String) -> bool；先排空旧 writer，再校验并提交恢复事务，最后重新发布状态并失效旧会话；调用方不直接复制覆盖后 reload。
- 证书数据由 PlayerEquipmentState 自己序列化。SaveService 在赋予 equipment.profile_uid 后调用 equipment.refresh_reward_authorization()；实际效果读已验证资格。不得在后台快照验证或战斗热路径加载 RSA/资源。
- 研究请求内容摘要必须规范化完整耗材与参数，但这些字段不得进入随机样本身份；全局提交号、时间、请求 ID 不参与样本。

## 预检冲突记录

| 任务组合 | 生产 / 消费关系 | 结论与裁定 |
|---|---|---|
| 保存 / 研究 | 稳定 UID、prepare/validate context、schema2 与 from_dict | 保存先解析 UID；研究集中迁移；后台完成后冻结上下文；不得读外部头后继续用旧内存 |
| 保存 / 奖励 | equipment profile_uid 与授权投影 | equipment.refresh_reward_authorization 在赋身份后调用，持久字段由装备域保存 |
| 研究 / 主接入 | integrity 来源和挑战容器 | 主接入只调用 mark_assisted / record_challenge，不自造第二份完整性状态 |
| 保存 / 主接入 | 恢复、冻结导出、退出 | 恢复走 SaveService；导出保存后冻结原字节；会话门覆盖生命周期 |
| 奖励 / 主接入 | 挑战证据和开发者人工审核 | 本地材料仅摘要；签发必须显式证据和人工依据，不自动认定达成 |
| 保存自身 | 单写门、预期头、rename、回滚 | 三者分别管并发、旧状态、文件替换；不宣称原子文件系统 CAS |
| 研究自身 | 固定样本、概率变动、失败回滚 | 每卡同次固定样本，耗材只改变概率；只有正式提交才推进计数 |
| 奖励自身 | 旧奖兼容、新认证、密钥配置 | 旧奖保留但不升级认证；未知密钥拒绝新凭证；私钥外置 |
| 主接入自身 | PC 时间排除、启动验收与默认禁测 | PC 不改时间策略；仅执行启动条款明确要求的现有验收，不新增测试 |

## 评审重点与完成记录

检查旧档确定性、保存 false 合同、并发写入门启动顺序、恢复后旧内存、重试幂等先后顺序、全部经济入口前根落盘、实际装备效果验签、私钥隔离。实现中追加实际改动、审查缺陷、验证证据与未验证边界。

## 独立审查与修复裁定

- Ruling: 原计划把 Godot 同目录覆盖更名当作单次原子替换，该前提不成立。已核对 4.7.2 Windows DirAccess 会先移除目标再 MoveFileW。改为独有旧副本、明确意图记录和向不存在目标晋升的可恢复协议；提交点仍为新主档晋升，失败只恢复确定的旧提交，不猜 pending 顺序。代价是额外小型恢复元数据和启动恢复步骤；不声称操作系统级单次原子覆盖或任意断电绝对无损。
- Ruling: 合法早期备份未持有固有 UID，字节变化会使其派生身份不同。仅当前玩家目录中约定备份、无显式 UID 且无 v2/commit_meta 的旧格式、当前明确 legacy 血缘允许重新绑定已确认身份后迁移。显式 UID 和 v2 源继续严格核对；不把该兼容入口扩大为跨档导入。代价是旧格式身份无法获得现代凭证级证明，恢复来源需明确保留。
- Ruling: 已记录的本地挑战起点属于新预期元数据。现有 battle-route 测试仅从两侧比较投影去掉 integrity.challenge_evidence，其余资产、进度、根和收据继续逐值比较；不删除原资产保护断言。两处原生产图鉴文案字面百分号必须转义，属于使当前必跑启动路径可编译的最小修复。非必跑旧测试场景 BOM 诊断保留并注明，不扩展本轮测试范围。
- Ruling: 挑战摘要是可损坏、可伪造的辅助材料。统一 JSON 数字规范化，并过滤不符合本版封装的可选记录；无效材料不能导致整个成长档案不可读，也不能当作作弊裁决。代价是损坏或缺少的历史材料不能被补造为已证明挑战。

- Ruling: 桌面导出最终路径必须经过扩展名补全、词法检查、目录身份比较与祖先链接检查。保守拒绝所有重解析目录而不引入平台扩展；代价是部分合法联接或云同步目录需要另选普通目录。系统双击在 GUI 处理前阻止第二次提交，550ms 仅承担反馈，不用固定间隔冒充所有系统双击判定。
- Ruling: 正常进程中断之外，若主文件、意图和常规备份均遗失、只剩合法命名的旧副本，不静默创建空档或重置时间锚。纯只读探测只阻止首次初始化，保留现场和显式可信备份恢复；不自动采用无法确认的候选。

Windows 交换、乱流归属、早期备份、摘要规范化、失败/放弃闭合、原生双击、图鉴回滚、回执深拷贝、导出路径及必跑路径适配均已完成。独立最终限定复审没有剩余严重或重要问题。既有时钟隔离运行器同步补齐新交换助手与身份脚本的依赖清单，未执行时钟测试。

九项现有启动、懒加载、战斗往返、导航与图形验收在首轮或定向复验中干净通过；另完成已有退出保存失败分支。最终源码再次导入和该退出分支复验通过，73个受检变更路径运行前后指纹一致。完整结果、准确边界与原有 BOM 诊断见 [integrity_validation_20261203.md](integrity_validation_20261203.md)。证据目录：D:\Dev\PvZ\_review\integrity-evidence-20261203。未运行强化、签名、并发、磁盘故障注入全套测试或 Android 真机验收。
