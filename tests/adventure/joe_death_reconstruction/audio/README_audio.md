# 乔死亡：机械灾难音效重建
制作日期：2026-11-28。用途：joe_death_reconstruction 的独立演出音轨。

## 成品
| 文件名（同名 .wav / .ogg / .mp3） | 时长 | 主爆起点 | 落地接触 | 停机接触器 |
| --- | ---: | ---: | ---: | ---: |
| joe_death_final | 8.000 s | 4.400 s | 5.800 s | 6.200 s |
| joe_death_continue | 5.000 s | 2.650 s | 3.850 s | 4.400 s |

WAV：48000 Hz、双声道、16 bit PCM。OGG：48000 Hz、双声道、Vorbis q6。
MP3 是 q3 试听拷贝，带编码器首尾填充；正式同步使用 WAV/OGG。
主爆居中，接头/肩部/地面摩擦有轻微声像位移与早期反射，单声道兼容优先。
不包含音乐、对白；整个制作和验证流程均不调用声卡播放，也不改系统音量。

## 听觉结构和处理
负荷失速（真实电机录音降速）→支撑锁止→拖拽接头、卡扣打开→实录电弧跨隙重燃，
随后由电机与电弧的持续升压贯穿肩部释放和脊柱断裂。全曲只有一个胸舱主爆。
主爆使用项目已存在的 CC0 爆炸派生音色，另叠金属壳体破裂和中频冲击；
爆炸尾部有明确衰减，给之后的壳体触地、摩擦、接触器断电留出可辨空间。
最后保留短金属余响，电流与电机在 poweroff 收束。

未把程序噪声冒充外部素材：没有生成白噪声或合成爆破声替代下载素材。
处理包括截取、实测起音定位、变速降调、限带、振幅包络、少量电弧饱和、
声像及两次短反射；电弧波动为对原录音振幅的调制。

## 校验（最终 WAV）
| 指标 | final | continue |
| --- | ---: | ---: |
| 实际时长 | 8.000 s | 5.000 s |
| 样本峰值 | -1.80 dBFS | -1.80 dBFS |
| FFmpeg loudnorm 输入真峰 | -1.75 dBTP | -1.75 dBTP |
| 综合响度 | -18.51 LUFS | -15.88 LUFS |
| RMS | -22.62 dBFS | -20.67 dBFS |
| 峰均比（crest） | 20.82 dB | 18.87 dB |
| 主爆前最大峰值 | -9.03 dBFS | -9.55 dBFS |
| 主爆开始后 150 ms RMS | -11.55 dBFS | -11.55 dBFS |
| 落地开始后 150 ms RMS | -20.18 dBFS | -20.21 dBFS |
| 250–4000 Hz 能量比例 | 59.74% | 60.15% |
| 左右声道相关系数 | 0.9911 | 0.9910 |

测量来自 analyse_audio.py 和 audio_metrics.json。短音效的 LRA 很受时长和门限影响，
因此动态以峰均比及事件窗口为主。较长 final 的综合响度较低来自更长的准备和尾声，
两条主爆的瞬态电平相同。未做全曲硬压限，也未发生数字削波。
手机频带比例是离线频域测量，不等同于已经在具体手机外放上听审。

## 素材与许可
全部下载素材及本次使用的项目派生素材上游均为 CC0 1.0：
https://creativecommons.org/publicdomain/zero/1.0/
CC0 不要求署名，仍保留以下来源便于核查。sources.json 存下载地址、文件大小及 SHA-256。

| 本地素材 | 作者与作品 | 来源与说明 |
| --- | --- | --- |
| clank1.wav, lightclunk1/2.wav, rattle1.wav, mechanical1/2.wav；另缓存未使用的 squeakyclick1/2.wav | Brian MacIntosh / BMacZero — Mechanical Sounds | https://opengameart.org/content/mechanical-sounds；公开 WAV，机械碰撞与棘轮；作者未说明录音设备。 |
| zap.mp3 | egomassive — Zap.ogg；上游 Parabolix — Jacobs Ladder from Side | https://freesound.org/people/egomassive/sounds/536741/；雅各布天梯真实放电录音的剪辑。 |
| heavy_metal.mp3 | magnuswaker — Heavy Metal Impact 2 | https://freesound.org/people/magnuswaker/sounds/614063/；作者用 XY 麦克风录床架撞击，再变速、失真与限幅。 |
| motor_struggle.mp3 | Janosch-JR — Electric Motor Struggeling | https://freesound.org/people/Janosch-JR/sounds/479417/；电机承受约 33 Hz 继电器开关的实录。 |
| motor_run.mp3 | onursamli — Electric Motor 1 | https://freesound.org/people/onursamli/sounds/846904/；Zoom H5 近距离电机实录。 |
| project_impact.ogg | 项目 impact_explosion.ogg；Kodack — Deep Explosion；Za-Games — Deep Boom | https://freesound.org/people/Kodack/sounds/258195/ 与 https://freesound.org/people/Za-Games/sounds/539968/；沿用项目已有混音，Kodack 明确说明摄像机录音后处理，Za-Games 未说明录制方法。 |
| project_scrape.ogg | 项目 touchdown_scrape.ogg；magnuswaker — Metal Scrape | https://freesound.org/people/magnuswaker/sounds/530075/；金属板刮擦旧 ATX 面板的实录派生。 |

Freesound 文件使用页面公开提供的 HQ MP3 预览地址，不登录、不付费，
未声称这些拷贝是原始无损录音。作品页原始下载需要登录，本次没有登录下载。
机械 WAV 为 OpenGameArt 直接发布文件。source HTML 快照保留供核对许可。

## 重建
依赖 Python、NumPy、FFmpeg。无需 SciPy。每个 Python 文件均少于 200 行，关键变量用途有中文注释。

1. 初次取得公开素材：python fetch_sources.py
2. 重建两条轨道：python build_audio.py
3. 离线测量：python analyse_audio.py

所有输出和缓存都写入本 audio 目录。第一次重建只读复制项目的 impact_explosion.ogg
和 touchdown_scrape.ogg 到 sources；之后可使用缓存离线重建。
timeline.json 记录全部层的时间、时长、增益和两条指定事件表。

