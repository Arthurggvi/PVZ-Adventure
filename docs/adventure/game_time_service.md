# 离线时钟服务与经济系统迁移

适用平台为 Android 和 Windows；iOS 不属于发布范围。不联网、不增加后台线程、不依赖外部程序或自定义 Android 插件。复用 SaveFileStore 和既有业务原子存档事务。所有日历经济业务均已迁移，不改变发行版本、导出设置、战斗计时、美术、奖励公式或次数上限。

## 权威接口与时间语义

- `snapshot()`：独立逻辑时钟快照（毫秒），新时间未必已持久化；失败为空字典。
- `now_unix_seconds()`：即时逻辑 UTC Unix 秒；失败返回 -1，不直接退回系统日期。
- `hot_unix_seconds()`：同帧复用读数，供击杀、拾取、装备效果等高频路径使用；读故障限频自动重试。
- `date_at(seconds)`：将有效逻辑时间转换为固定 UTC+8 的经济自然日；无效值返回空字符串。
- `period_day()`：获取当前经济日。同一已持久化日只读，跨日时先确认锚点已落盘，否则不发布新日。禁止逐帧或逐个敌人无条件写盘。
- `confirm_boundary(seconds)`：确认日界、到期等时间边界已被持久化锚覆盖；仅在必要时写盘，失败自动重试限频。
- `checkpoint_snapshot()` / `checkpoint_unix_seconds()`：正式经济事务所用的持久化时间确认；失败为空字典/-1。随后业务自身须原子提交账本与资产；单独保存时钟不等于已领取奖励。
- `last_error()`：时钟初始化或存档错误，不据此封禁玩家或自动扣除资产。

所有接口仅在主线程使用。任务、商店、图书馆、天梯、裂隙以固定 UTC+8 午夜为日界，与已有天梯规则一致；此前按设备本地日期工作的业务不再随系统时区切换。旧档已消费日期高水位、次数及原有期限保留，不清空或重复发奖。既有商店未来日期校正仍保留已购数量；其他高水位未来日期可能需要等待逻辑日期赶上。普通战斗、技能冷却、计时挑战的相对计时及菜单本地昼夜、日志、文件名继续使用原语义。

## Android 时间锚与信任边界

初次创建锚的 UTC 日期无法离线验证。Android 使用 Godot 内置 JavaClassWrapper / AndroidRuntime 读取 SystemClock.elapsedRealtime()（包含深度休眠）及 Settings.Global boot_count（可读时）。桥接检查空引用、Java 方法可用性、异常及返回值类型；开机计数不可读则保守推断，不冒充已确认连续性。

同一进程或已确认同一次开机优先单调时钟，忽略墙钟跳跃。墙钟偏差超过五分钟仅用于诊断。确认重启后，本次开机时长作为实际经过时间下界；标识缺失且时钟仍可用时，只取设备时长非负差值作为下界。原生时钟暂不可用时，同进程使用 Godot 单调时钟。

无法证明的离线时间最多使用 24 小时安装级额度；每经过 1 毫秒可信时间补充 1 毫秒，上限 24 小时。扣除已证实的经过时间后才允许补偿，退出、换档、重启不会重置额度。该策略可能允许有限额外时间，也可能使长时间关机或原生接口长期不可用的 Android 逻辑时间落后。不能声称彻底防作弊。首次安装、清除应用数据、完整存档回滚、Root/系统级篡改无法可靠防御。各业务继续保留最高已消费周期和唯一结算标识。

## Windows 兼容策略

Windows 尚无原生设备级单调时钟。为避免普通每天短时游玩的玩家因离线补偿耗尽而长期锁日，进程内只认单调时钟，跨进程按系统日期与已有逻辑高水位的较大者补齐离线时间；回拨后恢复同一日期不重复增量。Windows 玩家仍能通过退出后向前修改日期加速日常，极端未来日期也可能使自然日长时间落后。该降级不能视为与 Android 同等强度。不启动外部 PowerShell 或后台进程。

## 持久化与异常处理

安装级 `user://game_time_anchor_v1.json`，各档案共享时间锚而不共享奖励账本。复用 SaveFileStore 的 pending/backup 与原子替换。加载玩家档案时业务可首次建立锚；前后台切换、关闭、必要日界/到期和明确经济事务持久化。不存在每帧写盘或常驻计时循环。

首次写入中断、无主文件和 backup 时，可恢复完整合法 pending；损坏数据、未知版本、非法数值、无法确认提交顺序的备份不会静默重置。写盘失败时不提交新的经济日、奖励、交易或不可逆的到期删除；已知有效的逻辑时间仍可用于读效果。时钟完全不可用时暂停无法确认期限的限时效果，不误删资产，不阻止永久任务与永久装备。成功写盘解除旧故障重试限频。旧写入者发现磁盘锚不一致时拒绝覆盖；这不是跨进程文件锁，安装目录仍要求单写者。完整回滚或主动删除所有锚点不属于可完全防御范围。

## 业务迁移

| 业务 | 权威边界及行为 |
| --- | --- |
| 每日任务 | AdventureQuestService.today()/checkpoint_today()、Global.refresh_quests()；登录与事件进度按统一日历。跨日先确认锚，领奖先确认时间；旧日冻结事件不得计入未来日。时钟不可用时保留日常账本，永久任务仍可推进。 |
| 商店 | AdventureShopService：限购日期、货架及成交使用逻辑时间，提交前重新验证日期/报价/凭证，失败不扣款或改库存。 |
| 图书馆 | LibraryService：免费/付费刷新、售出状态、跨日购买统一日历；拒绝旧日货架，转换/合成不依赖时钟。 |
| 天梯 | LadderRepository：大厅、入场扣次、凭证、结算、恢复、积分兑换。三次限制及 UTC+8 保持不变，失败重试冻结结束时间和战果，胜利任务使用冻结日。 |
| 时空裂隙 | RiftRunRepository / RiftRunBattleBridge / RiftDailyRewardLedger：日收益账本、终局 UTC 秒、历史展示；结算冻结 Run 标识、版本及结束时刻，跨日重试不另计新日，防重复领取。 |
| 装备与角色效果 | PlayerEquipmentService / PlayerEquipmentState / PlayerEffects / CharacterSkillLoadout / 玩家面板：授予、装备、到期、剩余时间及战斗中限时效果。现有期限不变；不可确认期限不等于过期；允许卸下但禁止不可逆丢弃。已确认到期边界先持久化，防止重启后复活。旧无期限双倍卡按原迁移策略补发有效期，时钟故障暂缓且不提供无期限效果，恢复后重试；旧永久收集器保留永久语义。 |

生产经济入口默认绑定 GameTimeService。测试可以注入确定性 read/commit 回调；不改变运行期的唯一时钟。日界和装备到期均采用边界触发，不增加逐帧写盘。付费/领奖等离散事务可能额外进行一次小型同步锚写入。

## 验收记录（2026-12-01）

使用 Godot 4.7.2 stable / Windows，测试运行器独立 APPDATA、LOCALAPPDATA，未访问正式玩家档案。命令（替换 Godot 路径）：

```powershell
python tests/time/run_clock_tests.py --godot "C:\Users\Arthu\Desktop\Godot_v4.7.2-stable_win64.exe"
python tests/time/run_clock_tests.py --godot "C:\Users\Arthu\Desktop\Godot_v4.7.2-stable_win64.exe" --ladder
python tests/time/run_clock_tests.py --godot "C:\Users\Arthu\Desktop\Godot_v4.7.2-stable_win64.exe" --economy
python tests/time/run_clock_tests.py --godot "C:\Users\Arthu\Desktop\Godot_v4.7.2-stable_win64.exe" --quest
python tests/time/run_clock_tests.py --godot "C:\Users\Arthu\Desktop\Godot_v4.7.2-stable_win64.exe" --growth
```

- 基础测试：CLOCK_RESULT passed=85 failed=0，含 10000 步固定种子混合序列，覆盖时间上界、补偿额度、单调性、同开机改日期、模拟休眠/重启/JNI 丢失恢复、桌面连续 30 天、非法字段、真实磁盘写入故障、备份、初始 pending 与旧写入者冲突。
- 天梯集成：LADDER_CLOCK_RESULT passed=31 failed=0，覆盖三次/第四次限制、逻辑午夜、时间锚/主档故障、重试冻结日期、重复结算及时间恢复。
- 全经济集成：ECONOMY_CLOCK_RESULT passed=76 failed=0。真实业务仓库和隔离档案，覆盖任务、限购、图书馆、期限授予/旧档迁移/读写失败/持久化到期与模拟重启、正式裂隙终局和跨日重试，另验证同日 100 次轮询无锚写入。新增到期边界重启用例曾暴露旧故障限频未清除的问题；修复后重新运行全部用例，76 项通过。
- 既有任务 UI 与领奖事务回归通过（原子领奖、防重、回滚、行/详情复用、归档移动）；既有角色成长/晶石兑换全回归 GROWTH POLICY PASS，含真实园丁战斗。全部退出码 0。
- 测试中故意将 pending 路径置为目录以注入写入错误。其他脚本/引擎错误使测试失败。运行器限制日志及执行时间，成功后清理隔离数据。
- 已扫描生产脚本系统时间直接调用；剩余调用为时钟源、诊断/记录、文件名、菜单本地显示，不作为经济日期或到期依据。

## 发布验收限制

代码迁移已全部完成；Android 正式 APK 实机验收尚未完成。此前远端环境未找到可用 adb 与已连接 Android 设备；JNI 实际返回值、真实锁屏/重启、正式导出包兼容性不能以 Windows 与模拟时间域测试替代。未构建发布包、未修改正式玩家存档、未修改发布版本。Windows 跨进程兼容降级及纯离线信任上限仍存在。

参考：Godot Android API 集成 https://docs.godotengine.org/en/4.7/tutorials/platform/android/javaclasswrapper_and_androidruntimeplugin.html ； Android SystemClock https://developer.android.com/reference/android/os/SystemClock ； Settings.Global https://developer.android.com/reference/android/provider/Settings.Global 。
