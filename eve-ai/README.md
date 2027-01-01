# 星棋对决 · 伊芙离线训练工具

此包给本地策划和开发使用。含本轮的实战规则、AI 决策、对练、统计和排序训练代码。浏览器正式游戏仍在社区。包内只有合成训练分支、已发布模型和汇总后的习惯先验，不含真人操作记录、用户标识、数据库或授权信息。

## 兵 · 转职与等阶

可升变卡牌共 120 张，每张 4 阶。新增 52 条路线，保留另 68 条原有路线。两名首领不参与升变。运行 `node --test test/path-*.mjs test/promotions.mjs test/pawn-training.mjs` 可检查本包收录的升变与复盘场景。

升变估价比较预计完成帧的两种状态。新晋钟楼卡从完成升变时开始计算折扣，织布机独立累计，普通僵尸的额外储备也从完成四阶时生效。当前版本已重新测量 125,400 个升变对位场景，复用上一版网络权重。新旧版本按规则编号分开统计。

## 兵 · 升变时间

升变用时依次为 10、20、40、80 秒。双方分别计时，同一方每次只能升变一张卡。常规棋技第 60 秒首次出现，此后每 45 秒刷新。连续四轮获得兵并立即升变同一张牌，依次在第 70、125、190、275 秒完成。第四次读条跨轮，刷新保留进度。已部署单位保留原等阶。

用 `node --test test/pawn-training.mjs test/promotions.mjs` 核对计时和效果。升变收益使用实战计时表，模型沿用上个版本的权重。评估新计时下的胜率需要用新规则重新采样。

## 伊芙 · 完整阵容的开局估值

在标准难度「伊芙」下，树搜索会把每组模拟完成的阵容放入真实开局，初始化两侧各 100 资源、冷却、塔罗、首轮棋技和生产单位。再用战局胜率模型评估这一刻的局面。阵容先验和局面分数的权重分别从两边的合成对局拟合。搜索的分数用于比较选项，玩家看到的百分数另有胜率校准。两者共用战场估值权重。

- 只有双方手牌完整才调用局面模型。未公开的世界牌靠合法续选补齐。力量首选卡影响冷却，所以同一轮内的缓存保留出牌顺序，换手即清空。
- 运行 `node --test test/eve-opening-board.mjs test/eve-matrix.mjs` 核对全部 81 种塔罗组合、旧制六卡、公开状态、首选顺序和校准分组。
- 多代对练会从当代训练集的校准分组重估两方权重。若只保留特征没有合成对局、少于 16 局或缺少一方胜例，子代继续使用亲代的选牌权重。旧模型可以通过 `node tools/eve-opening-fit.mjs 新标签 亲代标签 训练包标签` 单独生成候选。训练包取自 `eve-odds-pack.mjs`，需保留对应的合成对局和审核清单。测试集不能参与拟合。

## 平射与首领

普通平射按同路碰撞顺序结算，火炬点燃不会改变是否穿透。三线三路独立计算，双发的每颗豌豆都重新检查路上的墓碑。大喷菇、回旋镖、电能豌豆等穿透攻击仍优先锁定射界内的僵尸。黑将军与白爵士基础费用各为 1500 脑光，重卡储备减费上限为 750。可用 `node --test test/line-of-fire.mjs test/v2/aim.mjs test/long-court.mjs` 核对。

## 中线与拦截

雪人按战斗格向左推进，进入 E 列前不判回头。到达第五列后，每次原有动作周期独立判定 10%。转身时结束旧啃食，向右接敌照常造成伤害。站位、控制和受伤沿用同一条行动时间轴。

伊芙在植物选牌末段会检查第九分钟以后还能直接使用的火力。防守时会把可见掉落的到账时刻、目标抗性、土豆雷出土、喷火距离和解除压力所需时间一起考虑。仅能拖延但不足以守住一路的牌不能独自替代解卡。

用 `node --test test/yeti-rule.mjs test/solo-intercept.mjs test/solo-readiness.mjs` 核对。冻结本地版本后，可运行 `node tools/eve-siege-trial.mjs 试验标签 植物版本 僵尸版本 27000000 48 4 1`。标签使用英文字母或数字，试验标签需与版本标签不同。最后的 1 启用逐局重放校验。脚本保留随机发牌与正常禁选，尝试以阴霾喷火兵、阴霾步兵、滑雪僵尸起手。四组分别走边路、压一路、自由补牌、先禁反制。输出总局数、植物胜局、未分胜负局、三张牌均出过场的局数。结果只衡量这组模拟打法。

## 教皇和马

**教皇** 先点己方单位，再点斜线亮格。移动路径不能穿过单位。落地后向前折射，保持左右方向，只翻转上下。右上走就向右下打，沿线敌方可受控单位定身 8 / 10 / 12 秒。射线穿过目标直到棋盘边缘，不扣血、不消耗护盾。边缘落点没有出射格时只移动。

**马** 跳到空格，震晕周围八格的敌方单位 1 秒。原有护盾、日字位缴械和双将追击保留。邻格眩晕本身不会触发追击。

同帧移动时先落地，再按双方新位置结算。抢同一格会抵消。免疫和升阶韧性沿用战斗规则。

## 长局规则

正义每丢一辆小推车或一面靶子，全手牌剩余冷却减少 20 秒，并额外获得 100 阳光或脑光。公共后备补给另计。同帧损失会叠加，减至可立即使用为止。棋技计时和每分钟的补位机会不受影响。

战斗目标时长约十分钟。双方以 100 起手，早期低费进攻牌回转放慢，重子共享蓄积折扣，双方都能争取后备反打。第九分钟后撤除剩余后备并进入加速决胜。计时终点由实际破阵决定。决胜仍有收入与冷却加速。禁选、载入与暂停不占战斗时间。

普通棋技在战斗第 60、105、150 秒发放，之后每 45 秒一轮，决胜照常。星星首轮同样等 60 秒，每轮五枚各一次。施放依次消耗 0、25、50、75、100，间隔为当前轮时长的五分之一，追击和换回免费。每两分钟刷新速度提升 25%，最高双倍。

| 模块 | 对应文件 |
| --- | --- |
| 费用、冷却与后备 | `shared/pace.js`、`shared/guard.js`、`shared/mowers.js` |
| 升变收益与破阵压力估算 | `solo/promotion-value.js`、`solo/veteran.js` |
| 伊芙的重子选牌与留费 | `solo/endgame.js`、`solo/investment.js` |
| 棋技、两段位移与决胜集火 | `shared/chess.js`、`solo/surge.js`、`solo/siege.js` |
| 单独验证规则 | `node --test test/long-court.mjs` |

比较两轮完整自战可运行 `node tools/eve-pace-report.mjs 旧标签 新标签 输出目录`。程序核对双方起手、塔罗候选与完整重演，按开局种子配对，输出不含逐局指令的 `星棋对决-长局实测.html`。

离线样本保留采集时的版本，禁止把旧规则的结果计入本版战绩。要评估新节奏，请从当前版本重新生成对局。

规则 `cf729d1ee4e11776`　·　伊芙 `d8a0b0c606bbb927`

进入当前 `eve-ai` 目录，使用 Node.js 24.24 或更高的兼容版本。首次复现旧训练集时先运行 `node tools/eve-samples.mjs`。它校验源文件，解开合成样本到本目录的 `lab`，保留已有实验。只运行对战和回放无需展开样本。完整离线检查可用 `npm test`。

## 先跑一局

在此目录运行 `node tools/eve-demo.mjs`。脚本先核对规则和决策代码的版本，再用同一套裁判完成选牌、实战和逐帧复盘。默认开局编号为 22700000，可在命令末尾传入别的正整数。只查版本可加 `--check`。此步骤无需联网或安装依赖。

## 多代对练与胜率矩阵

战斗估值的统一入口是 `solo/equity.js`。伊芙把同一组模型作为候选分支的后续局面估值。观战胜率、行动复盘和 BP 也复用这组网络。伊芙还要处理当下合法操作、可见时序和资源机会，分数最高的局面与最终下出的牌可能不同。

在 Node.js 24 中可直接调用批量接口。每行输入对应同一口径的公开战场，按行连续存放。使用运行中模型的 `width`，避免将不同版本的特征向量混在一起。

```js
import {scoreField} from './solo/equity.js'
import {position} from './solo/position.js'
import {visiblePosition} from './solo/public-view.js'
import {encode} from './solo/equity-input.js'

const engine = scoreField(position)
export function forecast(games) {
  const rows = new Float64Array(games.length * engine.width)
  const seconds = new Float64Array(games.length)
  games.forEach((game, i) => {
    if (game.phase !== 'battle') throw Error('需战斗中局面')
    rows.set(encode(visiblePosition(game)), i * engine.width)
    seconds[i] = (game.tick - game.start) / 20
  })
  return engine.matrix(rows, seconds)
}
```

每行输出四个数，依次为植物胜率、僵尸胜率、子模型标准差、未校准的对数几率。第三列只表示模型意见分歧。单局入口为 `engine.snapshot(game)`。双方入座先按对局先验和 Elo 分差估计，私人塔罗和世界预留牌揭示之前一律遮蔽。塔罗揭示后到 BP 结束，`evaluation/draft-stream.js` 用公开信息续选并复用仍合法的分支。锁牌后切入真实初始局面。

### 一次探索四个二代与四个三代

训练使用 Python 3、NumPy 与 PyTorch。可用 `STAR_PYTHON` 指定本机已装好依赖的解释器。以下命令从包内权重开始，实战采样、回放校验、分支训练、开发集评分和交叉对战都在本机完成。目录位于 `STAR_LAB/mirror`，过程可按同一命令续跑。训练输入变更时换新名称和不重叠的种子范围。

```powershell
$env:STAR_LAB = Join-Path (Get-Location) 'lab'
node tools/eve-demo.mjs --check
node tools/eve-matrix.mjs --name=orchid --first=74000001 --branches=4 --generations=2 --train=96 --refill=48 --development=48 --pairs=8 --corrections=2 --futures=3 --epochs=24 --workers=4 --parallel=1
```

- 每个种子有两个方向。`--workers` 控制对局并发，`--parallel` 控制同时训练的网络数，`--cpu` 允许仅用 CPU。每代生成 2 至 4 个候选，分别侧重稳健拟合、应对、较长时间尺度和劣势恢复。
- `--corrections=2` 每隔两个开局尝试找一手有合法替代的操作。`--futures=3` 含实战原始未来和两个新未来，最高 33。同一未来的两条路线共享环境和策略随机流，改动发生在本帧双方指令确认之后。两条路线各保留自己的经济、出手与候场单位。训练只比较已经分化的后续局面，按决策归一化，对方向反复的样本降低权重。
- 家族树与交叉对战在 `orchid/history.json`，候选权重在各自的 `position.json`。开发排名结合对数损失、Brier 分数、分段表现、校准和对局结果。即使某一代的最好候选也可能弱于初代。训练脚本不会发布候选。
- 新模型需要单独校准局内与 BP。校准、开发、最终盲测使用互不重叠的种子。先用 `eve-treebank` 和 `eve-draft-bank` 生成同规则数据，再由 `eve-qualification` 与 `eve-draft-fit` 分别处理。最终盲测必须加 `--frozen`，不能在盲测集上重拟合。报告按开局聚类，两个方向及连续帧不当成独立玩家。

验证接口与恢复逻辑可使用 `node --test test/solo-equity.mjs test/eve-matrix.mjs test/eve-treebank.mjs test/eve-futures.mjs test/draft-stream.mjs test/eve-resume.mjs`。对局被裁判拒绝或没有自然结束时，验收报告单独记录排除原因。

## 评一手棋

运行 `node tools/eve-analyse.mjs 22700000 275 0`。参数依次为合成开局编号、要查看的战斗秒数和交换塔罗的标志（0 或 1）。脚本完整生成对局，再回到指定时刻。输出双方估计胜率和各自最后一手公开操作，附候选数、模拟分支数和胜率点差。末尾加 `--lines` 可看各走法的落点、估计均值和每种时序的结果。评估时不读取后续操作或胜负。可用 `node --test test/solo-review.mjs test/solo-odds.mjs test/solo-campaign.mjs` 验证关键分支。

| 反馈 | 主要判据 |
| --- | --- |
| 妙手 !! | 找到唯一救局手段、独有的斩杀、有效弃子或明显逆转。还要满足优势与可信度要求 |
| 好手 ! | 守住关键一路、兑现战果、抓住出手窗口 |
| 普通 ✓ | 没有足够证据判为其余六类 |
| 不准确 ?! | 另一路线稳健地高出约 5 个百分点 |
| 错误 ? | 通常损失至少 10 个百分点 |
| 失误 × | 有稳定制胜路线却错过，或把明显优势打回劣势 |
| 臭棋 ?? | 存在能守住的路线却直接败北，或损失至少 20 个百分点 |

同一个出手前快照下，评估实际出手、暂缓以及最多四个替代行动。每个候选面对同一组可能的隐藏状态，分别尝试对方已经出手、观察后回应等情形。按练习的三个决策速度，模拟 0.3 秒、0.6 秒接牌，关键局面再加入 1.45 秒的慢反应。三种时序沿用同一套合法性检查。短线用真实战斗逻辑推进 3.5、5 或 7 秒，之后用胜率模型估计长线价值。以成对差值的均值减去极差的四分之一，降低对单一预测的依赖。表中为简化说明，强制胜负和错过斩杀等情形有优先级，详见 `evaluation/classify.js`。分支数受限，不能保证找到全局最优解。

妙手和臭棋要通过二次复核。四个模型中至少三个给出相同判断，臭棋还需指向同一条可行的替代路线，否则降为好手或错误。各模型的训练数据有重叠，这项检查只能反映判断的一致性。判定直接救局时，替代路线须在所有采样中存活且平均估计胜率至少为 21%。另有独立的 20 个百分点机会损失判据。复核重用现成的分支估值。

界面参考 [Chess.com 的着法分类](https://support.chess.com/en/articles/8572705-how-are-moves-classified-what-is-a-blunder-or-brilliant-etc)。[Stockfish 的 WDL 模型](https://github.com/official-stockfish/WDL_model) 提供了基于实战结果校准估值的思路。星棋用自身对局、并发出牌和无和棋规则单独训练。计算不读取屏幕外的出兵计划、私人随机种子、未展示的塔罗备选或精确的下一次生产时刻。

### 验证一手棋对终局的影响

```powershell
$env:STAR_LAB = Join-Path (Get-Location) 'lab'
node tools/eve-review-study.mjs checkTurns 40960000 4 2 3
```

参数依次为实验标签、起始开局编号、镜像对数、并发线程数与每局续战抽样上限。脚本在决定抽样前只看当时的公开局面和评价。先逐帧验证原走法能否复现完整后续，再在同一时刻只替换这一手，双方各自继续决策。好手和妙手对照等待，负面评级对照在同一组采样下稳健收益最大的候选。隐藏目标尚未公开时，无法公正判断的操作计入 `skipped`。

`lab/mirror/checkTurns/totals.json` 包含下列结果。相同参数可断点继续，规则、评估程序或模型变动后请用新标签。

| 字段 | 含义 |
| --- | --- |
| `grades` | 实际操作的各档频次 |
| `immediate` | 在短线窗口内已经结束的对比。双方都没结束，或结局相同时计入 `undecided` |
| `total` | 续战至终局的对比。方向吻合计 `agree`，相反计 `opposite`，胜负不变计 `same` |
| `excluded` | 出现无效操作或未能正常结束的分支，不计入方向统计 |

同一对局的多处分支共享前缀。只换一步也会改变此后双方的操作与随机事件，因此不能把一次续战当作概率验证或因果结论。独立开局的预测误差和固定局面的应对能力要分开看。

## 胜率和阶段目标

胜率每 20 个战斗帧更新一次。366 个输入包括手牌组合、储备与未来收入、五路火力、攻防速度、控制、车靶和冷却。四个网络共享五路的特征提取方式，再用双方可同时行动的短搜索校正。战斗时双方相加恒为 100%，各自保留 1% 到 99%，只有裁判确认胜者才显示 100%。下列数值只衡量合成对局，无法据此推算真人胜率。

- 训练集 305 组开局、1,218 局、127,141 个局面。保留整组开局做验证，另用 154 局校准。独立测试集 512 局，按 15 秒间隔抽取 17,711 个局面，每局在最终成绩中权重相同。
- Brier 分数是预测概率和真实结果的平均平方差，越低越好。只用累计收入差和时间得到 0.2206，完整模型加搜索为 0.1382，单用局面网络为 0.1391。常规对练 400 局为 0.1231，变换禁选打法的 112 局为 0.1919，遇到少见阵容需要保留更多怀疑。
- 植物后期、僵尸中盘各自从同一阵容的多次续战学习。独立对照中，每次只替换一方，分别打 320 局。植物胜局 162 → 175，僵尸胜局 158 → 169。两组有共同开局，不能合并当作独立的真人战绩。

### 在新开局上重训

在目录下运行，机器需有 Node.js 24。只在重训神经网络时需要 NumPy 和 PyTorch，本次使用 NumPy 2.2.6 与 PyTorch 2.11.0。命令生成一批较小的独立数据演示全流程，样本规模和已发布训练集不同。每个标签只新建一次，中断后去掉对应的 `--snapshot` 继续。模型放在实验目录，与现役权重隔离。

```powershell
$env:STAR_LAB = Join-Path (Get-Location) 'lab'
node tools/eve-lab.mjs --snapshot --tag=strategyA --pairs=60 --first=43100000 --workers=4
node tools/eve-audit.mjs strategyA 4
node tools/eve-odds-pack.mjs framesA strategyA 4
python tools/eve-odds-train.py forecastA framesA
node tools/eve-odds-measure.mjs calibrationA forecastA calibration 15 4 strategyA
node tools/eve-odds-calibrate.mjs calibrationA
node tools/eve-odds-mix.mjs alternateA strategyA 43200000 30 4
node tools/eve-audit.mjs alternateA 4
node tools/eve-odds-measure.mjs holdoutA forecastA test 15 4 alternateA
node tools/eve-odds-calibrate.mjs calibrationA holdoutA
```

`lab/mirror/forecastA` 包含网络、校准参数、可独立检查的 `position.js` 和 `validation.json`。校准与测试开局不可重叠。每个种子的两局镜像及其换牌分支固定在同一分组。

```powershell
node tools/eve-campaign.mjs policyA strategyA strategyA 4 all pz all
node tools/eve-campaign-train.mjs voteA policyA
```

同一操作前缀分出四条路线，分别尝试铺开、集中突破、补防和发展经济。训练按终局胜负相对基线的变化计算，镜像开局整组留出。仅保留通过验证的阵营和阶段。候选模型写入 `lab/mirror/voteA/campaign-model.js`。小批次可能不选出任何阶段，应在新开局上成对比较后再决定是否启用。

## 代码入口

| 要核查的部分 | 从这里看 |
| --- | --- |
| 实战调用 | `client/opponent.js` 调用 `solo/session.js`，每秒 20 个逻辑帧 |
| 伊芙怎么作决定 | `solo/player.js` 的 `decision` 和 `think`。先经 `perception.js` 限定可见信息 |
| 选禁与选牌 | `solo/draft-tree.js` 逐帧展开候选，`solo/opening.js` 给先验，`solo/line-value.js` 评估成组阵容 |
| 有哪些动作能走 | `solo/options.js`、`plants.js`、`zombies.js` 和 `stars.js`。如动作没进入候选，后续策略排序无法选中 |
| 推演和决策修正 | `solo/rollout.js`、`value.js`、`turn-order.js`、`purchase.js`。最终还会检查资源承诺和落点 |
| 真实裁判 | `shared/match.js` 的 `act` 和 `advance`，与社区对局共用 |
| 对照及反事实训练 | `tools/eve-lab.mjs`、`eve-audit.mjs`、`eve-resume.mjs`、`eve-forks-core.mjs` |
| 训练产物 | `solo/pick-model.js`、`turn-model.js`、`line-model.js`、`field-weights.js`。训练来源和复用关系见 `manifest.json` 及模型自身的 `rules`、`active`、`lineage` |

选牌先验、短时推演、学习得到的估值和明确的战术判断都会影响最终动作。离线拟合不会自行覆盖线上文件。检查升级时请分别报告同规则换边成绩、历史打法模拟和真实玩家对局胜率。结局预测准确率不等于对战胜率。

## 跑一组对局

在本目录打开 PowerShell。已在 Node.js 24 验证。双伊芙对练使用 Node 内置模块，无需装 npm 包。命令中的 games 为总局数，须为正偶数。两局共享一个开局编号。

```powershell
$env:STAR_LAB = Join-Path (Get-Location) 'lab'
node tools/eve-season.mjs --create --tag=firstTry --games=16 --first=11000000 --workers=2 --chunk=2
node tools/eve-season.mjs --tag=firstTry --status
node tools/eve-season.mjs --tag=firstTry --replay=11000000
```

运行结果在 lab/mirror/firstTry/season.json。tallies.mirror.p 和 .z 是双方统计。cards 下的 chosen、played、casts、spent 分别指选入局数、打出局数、使用次数和实际消费总量。主动进攻与留解卡不能只看胜率。观察可用机会时默认每秒采样一次，--sample-ticks=1 会逐帧检查。中途退出后，去掉 --create 继续。修改参数须新建标签。

## 改价和选牌实验

```powershell
node tools/eve-season.mjs --create --tag=priceProbe --games=32 --first=11100000 --workers=4 --chunk=2 --tune=electric:cd:30 --anchor=5
node tools/eve-season.mjs --create --tag=swapProbe --games=32 --first=11200000 --workers=4 --chunk=2 --pick=melon --side=p --slot=6
```

前一项让同一组两局都用正常卡位争取第五手前拿齐豌豆、电能豌豆，其中一局改使用后冷却。若被禁或没凑齐，分别记入 unavailable。去掉 --anchor 就是自由 BP。后一项只在第六次常规选牌尝试换入西瓜投手，双方继续自行应对。一次实验只试一个改动。样本数看 matched，实际打出看 playedInBoth 与 playedInEither。没有实际打出就不能推断这张牌的战斗强度。任何调整只作用于本机实验副本。

## 大批量对练

```powershell
node tools/eve-season.mjs --create --init-only --tag=largeTry --games=250000 --first=12000000 --chunk=64
node tools/eve-season.mjs --tag=largeTry --workers=6
node tools/eve-season.mjs --tag=largeTry --merge
```

仅在需要时启动这种规模。每个批次单独压缩保存。多进程可在同一实验目录内按 --shard=0/2 和 --shard=1/2 拆分，分片总数保持一致。中断时当前批次内完成的配对可以复用。已验证分片覆盖和恢复路径，未跑完上述 25 万局。保留组、开发组和新实验不要复用相同开局编号。

## 重训已发布的两个排序模型

本轮包含 48,066 条战斗推演和 2,298 局选牌对照，分成开发集和独立留出集。使用 Python 3.12，在隔离环境中安装 tools/eve-rank-requirements.txt 对应的依赖。训练只在本机读取 lab 下的合成数据。战斗模型来自 94ad42a2625d2c9f，选牌模型来自 94ad42a2625d2c9f。本包执行规则为 cf729d1ee4e11776。若沿用旧规则的排序树，复训核对旧树所有分支与叶值，实际对局仍使用本包的规则。`manifest.json` 的 `recipes` 记录完整命令参数与来源。

```powershell
python tools/eve-rank.py localTurn voltLessonsA voltLessonsB --horizon-p=38
python tools/eve-rank.py localPick voltSlotA --picks
node tools/eve-rank-check.mjs localTurn
node tools/eve-rank-check.mjs localPick
python tools/eve-rank.py localTurn voltLessonsA voltLessonsB --horizon-p=38 --locked
python tools/eve-rank.py localPick voltSlotA --picks --locked
```

默认检查复训导出和包内正式树完全一致。如果有意调整训练算法，检查命令加 --snapshot 可单独对照 LightGBM 预测与整数树，不要求与旧版本相同。重新调参后必须换一批留出开局。排序模型只给已合法的选项打分。选牌结果还取决于前置卡、对方解牌与树搜索。

## 从新对局生成分支

```powershell
node tools/eve-lab.mjs --snapshot --tag=fresh --pairs=64 --first=13000000 --workers=4
node tools/eve-audit.mjs fresh 4
node tools/eve-classroom.mjs freshTurns fresh fresh 48 4 38
node tools/eve-draft-class.mjs freshDraft fresh fresh 14000000 96 4
```

这一组演示用于采样与核验。大规模赛季用精简统计控制体积，训练数据则要从详细局面重新推演。只有相同规则、相同特征和不重叠的开局编号才能合并。清单文件列出所有发布文件的内容摘要，复训输出写入新的目录，不会自动发布。

## 禁选、战术和预算

先完成上文的 fresh 和核验，再复用该开局组。研究副本不覆盖原来的策略文件。预算统计逐帧考虑使用后折扣、资金与可放位置。同一笔支出让两张牌买不起时，卡位计二，实际支出只计一。

```powershell
node tools/eve-budget.mjs fresh 2
node tools/eve-evidence.mjs fresh
node tools/eve-roots.mjs planStudy fresh p 20 2 quiet 'starter:paper,basic' 'reserve:paper,basic:corn,repeat,gatling'
node tools/eve-evolution.mjs localDraft fresh 15300000 2 8 4 4 2 nonSun fresh
```

第一项选禁对照在双方自然选牌时尝试指定顺序。对方仍可先禁、抢先锁定或调整后续手牌。第二项以完整对局的胜负搜索禁选权重，先给所有候选相同的开局，再让前半数在更多开局上比较。相同胜场才按破靶进度细分。示例的两代仅验证流程。参数依次为新标签、起点策略、开局起号、代数、候选数、初筛局数、复筛额外局数、并发数、塔罗条件和对手标签。多个对手标签用逗号分隔，可以重复以增加权重。未见过的新开局才适合做最终验收。

策略搜索参考 [Szita 与 Lőrincz 的带噪声交叉熵方法](https://pubmed.ncbi.nlm.nih.gov/17052153/)。轮换冻结对手的思路参考 [Lanctot 等的多智能体策略研究](https://proceedings.neurips.cc/paper_files/paper/2017/file/3323fe11e9595c09af38fe67567a9394-Paper.pdf)。默认采用固定对手配比。

可选的分层对练借鉴 [AlphaStar 论文中的优先虚拟自博弈](https://storage.googleapis.com/deepmind-media/research/alphastar/AlphaStar_unformatted.pdf#page=16)。每个对手只记录当前平均策略在每个独立开局的结果，前一代证据乘 0.83。下一代把 15% 的概率均分，再按胜率接近五五开的程度和高难对手的威胁分配其余概率。对手配比会变，局内资源、合法指令和候选间的共同开局保持一致。普通和困难对手只用于训练，正式验收另外选全难度对手和未用过的开局。

```powershell
node test/eve-cross.mjs
node test/eve-opponents.mjs
node test/eve-battle-run.mjs fresh
node test/eve-practice.mjs fresh
node tools/eve-evolution.mjs localLeague fresh 15310000 2 8 4 4 2 behind fresh:1,fresh:2,fresh --curriculum
node tools/eve-evolution.mjs localBattle fresh 15320000 2 8 4 4 2 nonSun fresh --battle
```

`behind` 只抽取僵尸有太阳而植物没有的自然开局。`--battle` 保留禁选策略，搜索 24 项局内权重。训练器在同进程复用同开局的禁选指令，仍由裁判逐条执行，恢复双方各自的决策随机流。战斗指令从头计算。两种实验的权重维度不同。对局内权重生成的分支不要再训练禁选排序。

新对照默认每四个连续开局覆盖发牌方向和偶数逻辑帧行动顺序的四种组合，奇数帧交换行动顺序。复核早期试验时可指定 `--legacy-order` 和 `--reverse-order`，两组结果分别报告。

## 同一组塔罗，分别打完三条分支

先用上面的命令生成并审计 `fresh`。以下两步只读训练分区，另外保留的整组种子不参与拟合。

```powershell
node tools/eve-redeal.mjs fresh 4 --all
node tools/eve-choice-study.mjs fresh
```

每次只替换一方实际抽到的一张塔罗。固定对手的塔罗与双方先后手，再从禁选开始重打。每个朝向单独验证，双方换边仍归同一折。三种选择都能正常结束且复演一致，才组成一组。不能用单张牌的表面胜率替代这个比较。

统计文件为 `lab/mirror/fresh/choice-evidence.json`。分数按阵营独立拟合。每组只贡献一次胜负排序，五折交叉验证的 `out` 依次记录完整组数、旧排序胜场、新排序胜场、翻胜数、翻负数，以及事后总能选到最好结果的理论胜场。拟合结果不会自动替换运行中的策略。用 `--partial` 可预览进度，预览会跳过逐帧核验且不写文件。

## 对照整副牌

禁选树会试走到阵容成型。训练把同一开局、同一对手、同一对塔罗下的不同阵容放在一组，按每组内的胜负排序。选到同样阵容时合并计数。一局中多次出牌或兵力拖满一整排都不会多投一票。

```powershell
python tools/eve-lineup.py castleSlice5
node test/eve-lineup.mjs castleSlice5 --lineage
```

校验会核对旧模型的整棵树、全部叶值和 80 组推断结果。若使用不同版本的 LightGBM，训练输出可能有差异。独立实验可把 `castleSlice5` 作为 `eve-evolution.mjs` 的最后一个参数，沿用此版初始策略。搜索中的新权重替换根节点原权重，基准分支保持原策略。需要自己建立足量完整开局才能训练新的整副牌模型。

```powershell
node tools/eve-evolution.mjs studyMore fresh 19800000 5 12 14 14 4 nonSun fresh castleSlice5
node tools/eve-slates.mjs studyMore localHands 5
python tools/eve-lineup.py localHands
node test/eve-lineup.mjs localHands
```

## 五路局面预测

在另一个 Python 环境装好 NumPy 和 PyTorch。适配过的版本为 NumPy 2.2.6、PyTorch 2.11.0，支持 `--cpu`。由实战引擎按每 3 秒取样，单局总权重相同。模型共享五路参数，用均值汇聚估计全场，用最大值保留一条危险通道。它学习整局胜负和 18 秒后的逐路车靶状态。用于分析的是模型对局面的判断，不能直接当作对真人的胜率。

```powershell
node tools/eve-lab.mjs --snapshot --tag=fieldSet --pairs=128 --first=21700000 --workers=4
node tools/eve-fieldbank.mjs tableA 4 fieldSet
python tools/eve-field.py tableA checkA --residual --epochs 12
node test/eve-field.mjs checkA
```

示例只跑通流程。正式训练应增加对手与样本。先在开发组选择轮数和架构。将下面的 8 换成开发时选定的轮数，用新标签合并训练和开发组重训，最后才用 `--reserve` 评估余下五分之一的开局。测试过的开局不应用于这一轮调参。每轮训练先验证数据摘要。再次训练时按该摘要读取单文件缓存，丢弃缓存可以从原始分组重建。

```powershell
python tools/eve-field.py tableA selectedA --residual --final 8
python tools/eve-field.py tableA selectedA --reserve
node test/eve-field.mjs selectedA
node tools/eve-field-verify.mjs selectedA
```

正式模型的 96 条数值校验用例已随工具发布，可独立运行 `node test/eve-field.mjs fiveLiveB`。另附的《星棋对决-伊芙五路局面训练集》提供压缩数值数据和完整留出组复核命令。两个压缩包可分别解压。

验收要再使用新开局比较实际胜负。只有整局打完才有胜负，触到研究时限的一组要单列。未公开的塔罗、世界预留牌和未来随机数均不进入决策。所有本地试验都不会上传成绩或发放社区奖励。

### 复核对局和继续搜索

`fresh` 建好后，可独立复跑以下检验。第一条核对固定禁选后复用开局与整局重算的指令。第二条用模拟玩家走游戏实际的人机流程，核对选牌、合法输入、结局与重演。两者均在离线环境执行。

```sh
node test/eve-battle-run.mjs fresh
node test/eve-practice.mjs fresh
node test/eve-cross.mjs
node test/eve-opponents.mjs
```

本包附带两组 23 维起点和坐标名。通用植物起点为 `castleSlice5`，植物和僵尸同为星星时使用 `pairedStar`。搜索时可把任一起点放在对手列表之后。重复使用同一个初始种子或同一个家族的镜像局都不能算成独立验证。

## 换一手再打

下面的命令从实战控制器生成一批新的双伊芙对局。原始决定的重放检查包含每条指令、双方的搜索访问次数、结局和收支。运行前请把 STAR_LAB 设为上文的目录。每次新试验取新的标签名。

```powershell
node test/eve-resume.mjs
node test/eve-encounters.mjs
node tools/eve-lab.mjs --snapshot --tag=reviewA --pairs=12 --first=29100000 --workers=2
node tools/eve-audit.mjs reviewA 2
node tools/eve-turnback.mjs moveA reviewA p train 41,65,86,112 12 2 all all 5
node tools/eve-turnback.mjs lossA reviewA p train -9,-24,-46 12 2 loss all 5
```

第一组取开战后 41、65、86、112 秒的实际决策，用于训练。第二组从终局倒数，在已知败局中找可以挽回的机会。两组都只在前后 7.5 秒内挑最近的实际出牌或施法，每次取不同决策。每个开局编号只取一局，不混用同一开局的两盘。

参数依次为输出名、完整对练集、执方 p 或 z、分区、时点、开局上限、线程数、结果条件、塔罗条件和最多替代数。分区 train 用于训练，validation 用于留出核查。结果可选 all、loss 或 win。塔罗可填 all、牌名英文标识或 fragile，最后一个排除太阳、星星和死神。

- `lab/mirror/moveA/deals` 按开局记录决策时可见的动作向量、最终结果和搜索量。候选里的第一项是原招。所有其他项只改这一手，之后两方自主出牌。保留双方当时的记忆、随机流位置与同帧先后顺序。
- 当一个多步规划仍在运行，工具会从规划开始前的检查点重算到指定时刻。对手之后的反应可以改变计划。重演过程中的真实种子、终局前剩余时间、胜方和分支后产生的数据都不能充当实战输入。
- `report.json` 里的 rescued 是至少有一种改招能转胜的开局数。它使用事后信息，只能衡量本次搜索发现了几局机会。未完局和遇到未显形占位的分支单列，不计作翻胜。
- 需要精确帧时，调用 `tools/eve-resume.mjs` 里的 collect 选择该逻辑帧，再用 verify 复核。指定出手方的实际动作才能调用 resume 换招，不会在空闲帧平添一次行动机会。参见 `test/eve-resume.mjs`。
