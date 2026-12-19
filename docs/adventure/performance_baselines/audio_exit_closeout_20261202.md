# 收尾专项｜音频退出回收与资源告警归因

2026-12-02。仅修复已复现的应用确认退出时音频生命周期问题，不重新开启R5/R6。

## 根因证据

原生当前工程12次独立复测（主菜单/肉鸽gear各3次普通及3次详细日志），11次正常，gear普通第3次再次出现36 ObjectDB/16 Resource退出告警。全部业务断言完成；原始失败保留。详细日志未捕获该次具体实例身份，不能断言历次告警同根。

同一Godot4.7.2在不含游戏业务脚本的最小工程，以实际城镇WAV及两种原音效OGG调用AudioStream*.load_from_file：

| 播放数 | 直接quit | stop后立即quit | stop并实际等待弱引用归零 |
|---:|---|---|---|
| 1 WAV | 3/3泄漏2对象 | 3/3泄漏2对象 | 3/3正常 |
| 1 WAV + 8 OGG | 3/3泄漏34对象 | 3/3泄漏34对象 | 3/3正常 |

详细日志明确识别 AudioStreamPlaybackWAV、AudioStreamWAV、AudioStreamOggVorbis、AudioStreamPlaybackOggVorbis、OggPacketSequence、OggPacketSequencePlayback；动态读取的最小工程没有常规导入资源路径，因此不声称精确复刻所有历史Resource数。实际释放80–81ms。与 Godot 已确认的异步音频退休问题相符：https://github.com/godotengine/godot/issues/76745 。stop只是提交停止，混音线程及主线程后续清理仍需要运行帧。
初次位置声部测试有2个未归零对象：在首次物理提交前play→stop，2D/3D节点自身仍持有待播放引用。独立测试先保持节点存活150ms（2个仍有效），再销毁原所有者，两者弱引用均失效。不是通过忽略告警达标；正式确认退出会按原场景退场合同销毁菜单，音频服务负责停止与等待服务器回收。

## 正式实现

- scripts/autoload/audio_exit_drain.gd：只在确认退出时遍历现存1D/2D/3D播放器，记录真实可观测播放弱引用，停止并解除流；至少100ms无新停止事务且已观察播放归零才通过。迟到音效纳入同一事务；750ms单调时钟上限，驱动停滞时警告并退出，不挂死。不能访问已经退休的全部引擎内部声部，安静期用于其清理，不声称证明所有内部资源。
- SoundManager.quit_after_audio_release 是现有服务的唯一新增退出入口；同帧重复调用拒绝，停止退出淡化任务，保持引擎帧推进。不新建Autoload/线程、不全局清缓存、不改变正常音量、混音、资源池或玩法。
- CoastalMenu._confirm_exit 保持原保存成功门禁；仅在保存成功或访客确认后锁定退出，沿用原queue_free退场；防止菜单退场恢复auto_accept_quit而被二次窗口关闭抢先结束。失败保存继续原错误界面，允许重试。未更改其他地图的系统自动退出策略。
- 现有测试默认原始直接退出不改；增加 --confirmed-exit / --exit-profile / --exit-save-failure 与 --drained-exit 明确验收真实退出合同。两个新专项测试覆盖位置音频待播所有者、暂停/倍速、迟到声部及实际弱引用。

## 最终验收

8组正式专项均正常退出，另4组常规功能回归正常；1组真实保存故障注入仅输出预期写盘错误，恢复后确认退出成功。总计12项无故障通过、1项预期故障通过。首次位置音频测试失败完整保留。

| 测试 | 停止声部 | 已观测播放对象 | 退出等待ms | 待释放 |
|---|---:|---:|---:|---:|
| audio-exit-drain-test-headless-final | 4 | 4 | 103 | 0 |
| audio-exit-drain-test-graph-final | 4 | 4 | 102 | 0 |
| audio-exit-startup-boot-test-guest | 1 | 1 | 105 | 0 |
| audio-exit-startup-boot-test-profile | 1 | 1 | 104 | 0 |
| audio-exit-rift-event-audit-1 | 5 | 5 | 105 | 0 |
| audio-exit-rift-event-audit-2 | 5 | 5 | 112 | 0 |
| audio-exit-rift-event-audit-3 | 6 | 6 | 131 | 0 |
| audio-exit-startup-boot-test-save-failure | 1 | 1 | 103 | 0 |

访客、真实存档确认及同帧重复确认通过；保存故障保留菜单、未提交退出，解除后有效档案写盘、pending不存在；gear三次14/0业务断言且退出无ObjectDB/Resource告警。普通启动、惰性音效、真实战斗重开回图、存档核心回归通过。R4 990项来源/45份成品哈希仍一致。

## 边界与收敛

该修复作用于实际确认退出入口及选择采用同一退出合同的验收场景；系统强制关闭、Android进程终止、其他地图直接系统退出和未观测历史泄漏尚未验证。不能宣称整个游戏无泄漏，也不能把所有历史2/1、36/16告警直接归为同一类。进程退出问题不同于游戏运行时持续内存增长。此次不修改资源生命周期其他部分、不升级引擎、不重启架构研发，不打包、不推送。

证据：D:/Dev/PvZ/_review/architecture_leak_closeout_20261202/；initial-status.json、audio-mrp-status.json、final-status.json、extra-status.json、真实日志、candidate及原字节备份D:/Dev/PvZ/_resource_backups/architecture_audio_exit_20261202/。独立MRP源码见audio_exit_mrp/；复制项目已有实际音频文件到town.wav、chomp.ogg、melon.ogg，使用隔离APPDATA/LOCALAPPDATA路径含audio-mrp，--headless --audio-driver Dummy --verbose --max-fps 60 -- raw|stop|drain 1|9 23|31|59。配套JSON保留原始告警及全部退出收据。
