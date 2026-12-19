PVZ-Adventure 录制生产工具（仅开发机使用，非发行运行时）
========================================================
用途：原生 Godot MovieWriter、验收素材、宣传片、OST、角色及系统演示的有界并行生产。
依赖：Windows、Python 3.12+、Godot、FFmpeg/FFprobe。无需新增第三方 Python 包。

1. 创建独立快照：
   python tools/recording/prepare_snapshot.py <正式工程目录> <工作区目录> --overlay <导演脚本目录>
   --engine <Godot.exe> 可在启动并发之前执行一次独立资源导入。
   正式工程与工作区不得互相包含；快照文件不使用硬链接。
   overlay 只安装在快照 film/ 内，不替换生产场景或战斗逻辑。
   快照独有的 recording_gate 只接受一次性 profile 令牌，端口由系统分配。
   不应把 recording_gate 安装到正式工程的 scripts/persistence 中。

2. 工作区 jobs.json（schema=1）：
   revision: 已封存快照/导演版本身份；变更后应更新。
   workers: 并发任务上限；capacities: 各独立资源类别的额度（如 render、encode、cpu）。
   min_free_gib: 保留磁盘空间，默认 20。
   jobs: 每个任务有唯一 id、argv 参数数组、outputs、depends、resources、
         timeout_s、attempts(1-3)、inputs（工作区相对路径）。
   argv 支持 {workspace}、{profile}、{attempt} 三个显式占位符，不经过 shell。
   outputs: path 是工作区相对成品路径；attempt_path 指向隔离尝试目录中的临时产物。
   可选 min_bytes、media{width,height,fps,duration,tolerance,codec_name,audio,chapters}、
   json_equals 用于验证媒体与验收报告。每个成品只能有一个任务所有者。
   新适配器应写 attempt_path，再由队列验证后原子发布。
   旧适配器若已自行原子发布，可省略 attempt_path，但必须自己检查恢复语义。

3. 执行/恢复：
   python tools/recording/record_queue.py <工作区>/jobs.json
   已完成任务的输入指纹、上游证据及 SHA256 均匹配才跳过。
   --adopt-existing 只用于明确迁移同一轮已有通过验收的旧产物；
   job 同时标记 adopt_existing=true；不能用于跨版本盲目复用。
   持久状态：工作区/.recording/state.json。独立日志与档案在 users/<任务>/<尝试>/。
   Windows Job Object 管理任务子树；超时、取消、日志超限只回收所属进程，
   不杀正式游戏、编辑器或其他开发任务。宿主锁避免多套队列抢占同一设备。

4. 验证：
   python tools/recording/smoke.py <Godot.exe> <全新验收工作区>
   两个原生 MovieWriter 并行、正式写入端口占用、独立档案、断点复用、
   故障阻断依赖。该验收是工具层测试，不代替真实关卡及最终审片。

边界：
- 通用调度不猜测镜头、选段、阵容或美术风格，导演适配器负责真实游戏行为。
- 每个录制进程必须使用新的 private_profile；不可共享存档、关闭存档安全门。
- 根据实测 GPU 显存、编码器和主存配置资源额度；不得无限制开实例。
- 正式工程运行态无录制分支、无额外线程与 Autoload；.gdignore 隔离此工具目录。
- SHA256 与媒体契约是机器验收，不替代人工观感、乐句和内容完整性审核。
- 快照输入不能在任务执行期间修改；需要换版本时另建工作区/快照并更新 revision。
