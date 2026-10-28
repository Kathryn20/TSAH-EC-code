# TSAH-EC 代码架构与审查路线

> 2026-10-28 目录迁移说明：本文保留2026-10-27的架构说明和证据范围。
> 当前文件位置、主实现/开发工具边界及入口见[代码导航](../CODE_LAYOUT_GUIDE_ZH.md)；
> 旧源码路径/行号为迁移前快照，历史来源标签和结果不重新盖章。

> 历史源码链接已转向本次迁移前保存的 `source_before/` 文件；原行号与来源标签保留。当前函数位置另见[当前函数索引](../code_review/CURRENT_FUNCTION_INDEX_ZH.md)。

本文帮助我们先看清“哪一层负责什么、数据怎样流动、结果能支持什么结论”，再决定审查或修改哪个函数。逐函数的详细目录另行阅读；本文件不代替运行手册。

整理日期：2026-10-27。依据为当前本地源码，以及已保存的第十二批 preflight 和既有各批报告。稿件依据以第十二批保存的 `386214537f8dac33967dbc7576053ab533f0e262` 为准；本文没有联网重核 Overleaf，也没有重新执行 R、测试、pilot 或模拟。历史文件中的旧稿件 commit 是当时的真实来源，不能为统一标签而改写。

## 1. 目前已经写到哪里

核心统计链已经存在：D1–D6 design → 联合 Stage 1 数据的完整单条 trial → 重复运行与汇总 → hybrid calibration 的证据生成及选择 → winner 冻结与 independent validation 入口。第八至十一批的实验方法和数值精度 pilot 采用独立 loader；第十二批完成正式候选准备，但没有启动正式模拟。

第十二批保存的状态为：60 个阈值组合、59 个不同的完整 mapping、3 个 reference shortlist、12,000 个未启动 trial slots、44,000 个预留且未消费的组件 RNG states；`selected_candidate_id = null`、`readiness = not_ready`、正式 calibration/validation 执行数均为 0。来源是保存的 [delivery_summary.json](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/batch12_verification/delivery_summary.json>)，不是本文重新计算的结果。

因此，当前不是“只有框架、还不能运行”：已有单条 trial、小规模 simulation 和 planning 样本量计算能力。正式启动前的工作集中在 production 衔接和资源闭环，见第 8 节。已有 reference shortlist 也不能被称为满足完整 hybrid 条件的最终样本量。

已确定的主方法继续保持 **working Source PS + original Normal prediction**，正式数值预算为 **B = B_boot = 1000**。BB 是敏感性分析方向，empirical 是基准；已有 BB/empirical 代码主要属于 planning pilot，不能自动解释为已完成整套设计的敏感性模拟。

## 2. 三条主链，以及各自的边界

```text
设计执行链：
输入患者数据/基线
  → D1 Stage 1 gate
  → D2 查询冻结 M(x)
  → D3 EC information planning
  → D4 初始招募与首次 simultaneous checkpoint
  → D5 reassessment / review / lock / CC top-up
  → D6 最终 ATE 与整次分析 fallback

模拟调用链：
scenario + 命名随机流
  → 联合生成 Stage 1 X/Y
  → 调用设计执行链
  → 一条 TrialRecord
  → 重复任务、checkpoint/resume
  → 按全部 requested slots 汇总

规则选择链：
PreP 生成完整 candidate mappings
  → 去重与 Binomial reference 初筛
  → 少量 mappings 的完整 hybrid trial 重复评价
  → MC 约束与预定排名
  → producer evidence → adapter 独立重算
  → 真实 winner → 完整冻结 bundle
  → 新随机流下的独立 validation，不重新选规则
```

这里最重要的区别是：

- **Design** 决定观察到数据以后应该怎么做；其主要函数不负责定义模拟真值。
- **DGP** 定义试验数据从什么分布生成；它可以知道真值，但不能把真值传入实际 design 决策。
- **Simulation** 重复调用完整试验，估计性能；固定输入的 planning pilot 不等于完整试验重复。
- **Calibration** 在试验开始前选择一个完整的 M(x) 规则。实际 Stage 1 观察到 x 后，只查询已冻结规则，不现场重新选候选。
- **Validation** 评价已经选定并冻结的规则；不能把 validation 结果用于重新排名、改规则或追加 R。

`M` 是 Stage 2 实验臂目标；实际新招募人数是 Stage 1 的 nS 加 Stage 2 的 E 和 CC。历史 EC 不计入新招募。EC 的 ESS 是加权信息量，不是招募人数，也不能直接等同于历史池大小。Stage 2 的 `2*M` candidate baseline capacity 也不是实际入组人数。[generate_stage2_baselines()](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/simulation_data.R:183>)

## 3. Loader 是架构边界

Loader 的含义是“加载哪些函数定义”，不是“立即开始对应试验”。`source()` 后仍必须显式调用执行入口。

| 层级 | Loader | 加载范围与审查重点 |
|---|---|---|
| Design | [load_design.R](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/load_design.R:1>) | D1–D6、planning helpers、最小基础设施；不加载患者 DGP 或外层 controller。 |
| 完整单条 trial | [load_simulation.R](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/load_simulation.R:1>) | 在 design 上增加 DGP、共享 reservoir、单条 trial 与 audit。 |
| 重复与汇总 | [load_simulation_pilots.R](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/load_simulation_pilots.R:1>) | 增加有限任务批次、checkpoint/resume、汇总和 pilot runtime。 |
| 旧小规模 calibration | [load_calibration_debug.R](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/load_calibration_debug.R:1>) | Batch 5 debug 搜索 controller；其结果保留 debug 资格。 |
| Production calibration | [load_calibration.R](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/load_calibration.R:1>) | 增加 production context、证据 producer/adapter 和正式能力；source 本身不运行搜索。 |
| Validation debug | [load_validation_debug.R](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/load_validation_debug.R:1>) | 未选中 fixture 的独立 workflow，不加载候选生成/校准执行 controller。 |
| Production validation | [load_validation.R](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/load_validation.R:1>) | 固定规则验证；可复用纯选择算术核验证据，但不加载候选搜索执行 controller。 |
| 正式运行前准备 | [load_calibration_preflight12.R](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/load_calibration_preflight12.R:1>) | 纯候选准备、RNG reservation、资源评估和 no-data guard；没有启动正式模拟的选项。 |

这些 loader 使用 `source(..., local=FALSE)`，函数在同一 R 会话全局环境中可见。审查或运行时应从明确的 loader 开始，避免把一个已经加载多个实验方法的交互会话当作隔离证据。这个是使用和可追溯性关注，不表示目前发生了实验方法混入 production 的已知数值错误。

## 4. D1–D6：实际试验规则层

下表保留关键函数的“目的 → 输入 → 输出 → 稿件位置”。函数所在文件名含 `prototype` 不表示应另写一套 production 数学内核；现有 design 与模拟入口正在复用这些内核。

| 模块与关键函数 | 目的 | 主要输入 | 主要输出 | 稿件依据 |
|---|---|---|---|---|
| D1 [stage1_gate()](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/design_stage1.R:29>) | 将实际响应数分成三条互斥路径 | x、nS、rL、rU | futility / early_positive / continue，以及对应 flags | Section 3 |
| D2 [build_design_target_map()](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/design_target_size.R:64>) | 对每个 continuation x 计算最小合格 M | 明确 priors、阈值、边界、候选 M grid | 完整 mapping、M=0 路径、搜索轨迹 | Sections 4.1–4.2 |
| D2 [freeze_target_map()](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/design_target_size.R:184>) / [query_target_size()](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/design_target_size.R:285>) | 锁定 planning 对象，再按观察到的 x 查询 | 完整 map、来源版本；查询时显式 expected config/source | 完整性锁、rule ID；查询 M/status/PreP | Section 4.2 |
| D3 [plan_ec_information()](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/prototype_ec.R:95>) | 用基线预测可用 EC 信息，形成初始 CC 目标 | Stage 1/历史基线、固定 M/config、prediction stream | 每 draw 的池/ESS/状态、Planning ESS、credit、CCplan | Sections 5.1–5.2、S3 |
| D4 [design_recruitment_state()](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/design_recruitment.R:63>) / [design_next_assignment()](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/design_recruitment.R:115>) | 维护已入组人数、配额及下一分配，并在 checkpoint 暂停 | 已分配 labels、初始承诺、目标、内部剩余队列、reassessment 状态 | 当前状态、下一 assignment 或 awaiting_reassessment | Section 5.3 |
| D4 [design_remaining_allocation()](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/design_recruitment.R:163>) | 只安排 checkpoint 之后剩余名额 | 首 checkpoint state、CCfinal、独立 remaining stream | 剩余 E/CC 队列与配额核验 | Section 5.3 |
| D5 [reassess_lock_topup()](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/design_recruitment.R:284>) | 用 accrued E+CC 基线重评、review、锁定 EC 并确认 capped CC 目标 | checkpoint 基线、全部历史基线、CCplan、config、显式 review | locked EC、eligibility、ESS/credit、CCfinal、剩余名额 | Section 5.3、S3 |
| D6 [analyze_locked_stage2()](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/prototype_analysis.R:460>) | 核对实际人数、不可变 lock 和独立 final review，再执行最终分析 | 完成 Stage 2 E/CC、locked EC/IDs、M、CCfinal、review、config/streams | ATE、SE/CI/p、phi2、branch/fallback 和输入核验 | Section 6、S3 |
| D6 [bootstrap_prototype_ate()](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/prototype_analysis.R:231>) | 在固定 branch 下做分层 bootstrap | 固定数据、branch、B_boot、对应 stream | 每次尝试的索引/估计/失败、SE、successful | Section 6、S3 |

审查 D1–D6 时，需要沿着下面几个不变量阅读，而不只是核对函数是否返回一个数字：

1. **D1 不做 comparative ATE 结论。** x≥rU 是 benchmark-based early positive；它与 Stage 2 comparative positive 是不同路径。[stage1_gate()](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/design_stage1.R:35>)
2. **D2 的锁只保证 planning 对象一致。** 完整 map、所有 continuation 路径和 M=0 必须保留；`not_calibrated` 的 map 不能因 MD5/冻结成功而取得 calibrated-design 资格。[freeze_target_map()](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/design_target_size.R:179>)
3. **D3 只看基线。** 原 Normal 模型每个 predictive cohort 共用一组抽取的 μ/σ²；空池 ESS=0，不可用 ESS=NA；不可用时 recruitment credit=0、CCplan=M。不能删除不可用 draws 后再汇总 ESS。[plan_ec_information()](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/prototype_ec.R:143>)
4. **D4/D5 是一个必须暂停的操作过程。** 首次同时满足两臂阈值后等待 reassessment；不能继续消费分配队列后再补做 review。既有分配、固定 M、初始 CC 承诺不能减少。[design_next_assignment()](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/design_recruitment.R:128>)
5. **Membership 与 eligibility 分开。** 锁定成员记录“选中了哪些人”；review/numerical fallback 决定“这些成员是否可被借用”。final analysis 不能因为不合格而偷偷换一组 EC。[reassess_lock_topup()](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/design_recruitment.R:372>)
6. **D6 只用 Stage 2 与 locked EC。** Stage 1 Y 不进入 final ATE；bootstrap 重复行保留，每个 hybrid resample 重新拟合 Source PS。一次失败 draw 可以触发 whole-analysis CC-only fallback，不能丢 draw、补抽或混用两个 branch 的部分有效结果。[bootstrap_prototype_ate()](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/prototype_analysis.R:243>)、[analyze_stage2()](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/prototype_analysis.R:356>)
7. **数值失败与软件错误不是同一种状态。** 已规定的 numerical failure 走确定性 fallback；数据/程序错误保存现场并停止。最终 CC-only 推断仍失败时，保留可算点估计、CI/p 不可用、phi2=0，并明确 `no_valid_inference`，不能解读成有效检验证明无效。[analyze_stage2()](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/prototype_analysis.R:392>)

## 5. 从 DGP 到重复模拟

| 关键函数/对象 | 目的 | 输入 | 输出 | 稿件位置 |
|---|---|---|---|---|
| [prepare_simulation_scenario()](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/simulation_data.R:79>) | 固定 H0/H1 及 scenario-level marginal truth | scenario、历史混合、p0/p1、六协变量系数 | scenario specification、固定生成系数和真值、签名 | Section 7.1 |
| [generate_stage1_cohort()](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/simulation_data.R:159>) | 联合生成 Stage 1 X 与 Y | nS、固定 scenario、两个命名组件流 | Stage 1 cohort；由 runner 算 x=sum(Y) | Section 7、S2 |
| [make_stage2_reservoir()](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/simulation_reservoir.R:8>) | 为同一 scenario/rep 的不同候选保留相同历史与患者基线序列 | 最大 M、scenario、baseline streams | 带来源/流/数据完整性签名的基线 reservoir | Section 7、S2 |
| [simulate_complete_trial()](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/simulate_complete_trial.R:152>) | 完整执行一条 two-stage trial | 已冻结 map、design/scenario/run spec、命名流，可选 reservoir | 实际 Stage 1、路径、M、plan、implementation、analysis、record/audit | Sections 3–7、S2/S3 |
| [complete_trial_record()](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/simulate_complete_trial.R:75>) | 将该 trial 的路径和数值结果转成汇总契约 | 完成的各阶段 context 及来源/任务信息 | 一条含路径、phi_pos、入组、推断/失败状态的 record | Section 7、S2/S3 |
| [prepare_trial_batch()](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/simulation_replicates.R:113>) | 执行前固定全部 requested tasks、预算、来源和 streams | 完整规则、scenario、profile、seed、预定 audit tasks | sealed batch specification | Section 7、S2/S3 |
| [run_trial_batch()](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/simulation_replicates.R:428>) | 有限次重复、保存任务状态并原任务续跑 | batch、新目录或 matching resume | compact checkpoints、代表性 full audits、timing/失败现场 | Section 7、S2/S3 |
| [summarize_trial_records()](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/simulation_summary.R:122>) | 用全部 requested slots 汇总 | 所有 requested records，含 pending/failed | 决策概率、入组、路径、fallback 与可用性汇总 | Section 7、S2/S3 |

单条完整 trial 的关键执行点为：生成 Stage 1 X/Y → gate → continuation 才查询 M → M>0 才生成/消费 Stage 2 基线 → 复用实际 Stage 1 基线做 planning → 招募/lock → 生成 Stage 2 outcomes → strict final analysis。[simulate_complete_trial()](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/simulate_complete_trial.R:217>)

这与 fixed-input 的 `x=30,M=52` 或 `x=41,M=140` 有本质区别：fixed-input 入口把 x/M 作为外部给定值，没有联合生成并选择相应的 Stage 1 样本。它适合调试 Stage 2 或数值算法，不能仅靠重复该入口就估计完整设计的 π0+/π1+；也不能把无条件 Stage 1 基线称为给定 x 后的条件样本。

重复层保留三类审计：每条 task 的 compact checkpoint；运行前指定的少数 full representative audits；所有执行失败现场。compact checkpoint 不含每条 trial 的全部原始预测/分析轨迹，代表性审计也不能按结果临时挑选。恢复时必须核对原 batch、来源、任务和 checkpoint；完成任务不能重跑。[checkpoint 写入](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/simulation_replicates.R:583>)、[失败现场](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/simulation_replicates.R:607>)

## 6. Calibration、证据交接与 independent validation

### 6.1 校准对象是完整 mapping

完整候选范围是 η=.90,…,.99；θU=.35,…,.60；M=140,…,200；所有 x=29,…,44。正式 selection 选择一个 `Mψ(x)` 规则，不是在看到真实 x 后为同一实际试验同时招募多个候选 trial。

三个不同阶段不能合并成一个“算 M”的函数：

| 阶段 | 关键函数 | 输入 → 输出 | 结果资格 |
|---|---|---|---|
| 生成与初筛 | [prepare_calibration_candidates()](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/calibration_candidates.R:9>)、[screen_calibration_mappings()](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/calibration_contract.R:142>) | 全 grid/priors → 全 maps、aliases、完整向量去重、reference screen/shortlist | 尚未评价真实 hybrid 结果 |
| 第十二批确定性准备 | [prepare_preflight12_candidates()](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/calibration_preflight12_candidates.R:119>)、[preflight12_specification()](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/calibration_preflight12.R:15>) | 同一完整搜索，复用确定性概率计算 → 已保存的完整候选/轨迹及准备审计 | `preflight_only`；无数据、无 winner |
| 完整 hybrid 评价 | [prepare_hybrid_calibration()](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/calibration_production.R:6>)、[run_hybrid_calibration()](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/calibration_production.R:120>) | shortlist、冻结下游设计、H0/H1、明确预算/来源/流 → requested trial records、MC assessment 与 evidence | 生产能力存在；本项目当前尚未正式执行 |

`exact_reference_probability()` 对独立 Binomial E/CC counts 作精确枚举，但拒绝规则是简化 unpooled Wald reference，不含真实 EC 预测、招募、lock 和最终 hybrid ATE 流程。这里的“exact”指对 reference 分布的求和，不是“最终 hybrid error rate 已被精确计算”。[源码定义](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/calibration_contract.R:79>)

### 6.2 MC 约束和排名

校准指标是两种参考情景下任一 positive program decision 的概率：Stage 1 early positive，加上 continuation 后 Stage 2 comparative positive。π1+ 包含早期 benchmark 结论，不能称为 comparative power；这两个情景条件也不是所有 ATE-null configurations 下的 uniform Type I error control。

正式预算按每候选、每情景 R=2000。`cp_program_bounds()` 以全部 requested slots 为分母；未知结果 u 的保守下界用 r，上界用 r+u；confidence=.95 对应每端单侧 .975 的 Clopper–Pearson endpoint。要求 U0≤.05、L1≥.80，并且搜索执行完整；不能排除失败任务后重新缩小分母。[cp_program_bounds()](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/calibration_selection.R:26>)

合格候选按未四舍五入数值排序：H1 expected actual new enrollment 最小 → conservative π1+ 排名值最高 → max M 最小 → 含 M=0 的 mean M 最小 → η 最小 → θU 最小。最后两项属于稿件预定的确定性 tie-break；不是临时选择“看起来更好”的规则。[selection core 复用](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/calibration_handoff.R:13>)、[排序算术](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/calibration_selection.R:203>)

### 6.3 证据和验证链

| 关键函数 | 目的 | 输入 → 输出 | 依据 |
|---|---|---|---|
| [make_calibration_evidence()](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/calibration_handoff.R:159>) | 从完整运行上下文产生可重算交接证据 | sealed search + 全部 requested records + completion → evidence、assessments、ranking、selection | Section 4.2、S2 |
| [adapt_calibration_evidence()](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/calibration_handoff.R:224>) | 核对实际记录，不信任 asserted flags | evidence/原始 records/search/source → 重算一致性和 readiness | Section 4.2、S2 |
| [freeze_calibration_winner()](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/calibration_handoff.R:267>) | 只冻结 adapter 重算出的真实 winner | 完整有效 evidence → frozen design 或 NULL | Section 4.2、S2 |
| [make_independent_validation_plan()](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/validation_production.R:62>) | 校验正式资格后准备固定规则验证任务 | evidence、bundle、显式 R/seed/output、registry → sealed plan | S2/S3 |
| [run_independent_validation()](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/validation_entry.R:9>) | readiness 通过后才分派执行 | selection、bundle、evidence、明确 plan → 零执行 readiness 或固定规则验证结果 | S2/S3 |

Adapter 会重算 MC bounds、入组、排名和 winner，并与 producer artifact 逐项比较；完整性哈希只用于发现内容改变，不能替代原始运行记录或科学证据。`test_only/debug` 的合成成功交接不是正式 calibration，也不能让正式 validation 入口通行。[adapter gate](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/calibration_handoff.R:236>)

当前没有正式 winner。正式 validation 入口应在分配随机流/生成数据前返回不 ready；不得将 manuscript fixture、手工 winner 或 reference 排名第一名自动接替成正式规则。[formal entry](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/validation_entry.R:12>)

Validation 复用同一冻结 B/B_boot、分析规则与 design engine；R、seed、输出目录和 resume 属于独立 validation plan。输出区分 passing、failing、inconclusive 和 incomplete_execution；不重新搜索或排名。[validation assessment](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/validation_production.R:286>)

## 7. 第八至十二批旁路：它们回答什么问题

| 批次/入口 | 负责的问题 | 与主链的关系 | 不能据此宣称 |
|---|---|---|---|
| 8：[load_precision_pilot.R](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/load_precision_pilot.R:1>) | working/oracle score 与 planning；B 的下游传播、B_boot 条件稳定性 | 显式 pilot；oracle 只用于未筛选来源诊断和 planning provider | oracle 已适用于 locked-EC final Source PS；正式设计已校准 |
| 9：[load_prediction_pilot.R](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/load_prediction_pilot.R:1>) | Normal/empirical/shared-Dirichlet BB 的支持、尾部和 EC planning | planning-only；冻结同一 score provider，只改变预测分布 | 零越界或更高 ESS 证明方法更优；已经做了完整敏感性分析 |
| 10：[load_true_x_pilot.R](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/load_true_x_pilot.R:1>) | 已知 DGP 的 true-X 条件预测参考与未观测尾部 | 仅 diagnostic benchmark；不是可直接部署的方法 | true-X reference 是实际可用预测模型；更少 CC 必然更准确 |
| 11：[load_precision11_pilot.R](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/load_precision11_pilot.R:1>) | B/B_boot 的预定条件数值精度要求 | working+Normal；固定 packets/分析数据上比较嵌套预算 | 有限数据包上的 supports1000 等于所有正式情景均足够 |
| 12：[load_calibration_preflight12.R](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/load_calibration_preflight12.R:1>) | 全候选准备、R/MC 条件、RNG reservation 和资源计划 | no-data guard；规划和准备，不消耗正式 trial | 已评价 π0+/π1+ 或产生正式 winner |

Oracle 定义为完整联合总体密度比 `f_trial / [λ f_trial + (1−λ) f_shift]`，不是各变量边际 mixture 的乘积，也不能用 hist_component 标签选择分母。总体 ratio 的上界仅属于 oracle；working logistic score 没有这个已知上界。数据依赖 lock 后，调 offset 不能自动把它变成 trial-versus-locked-EC 的真实 density ratio。[oracle 实现](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/pilot_source_oracle.R:29>)

第十一批保存报告在预定固定输入下给出 B/B_boot 的 `supports1000` 条件证据；这是保留当前正式数值预算的依据之一。它没有发生新的完整 two-stage calibration，也没有检验正式运行中的罕见 Firth/fallback、所有 x/M 路径或所有数据分布。[第十一批报告](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/docs/NUMERICAL_PRECISION_PILOT_BATCH11_ZH.md>)

## 8. 当前架构审查发现：按性质分类

### A. 已观察到的实现/交接缺口

| 项目 | 当前证据 | 对正式启动的影响 | 最小处理方向 |
|---|---|---|---|
| Preflight reservation 尚未直接交给 production | 第十二批保存 `reserved_not_consumed` 及 ownership 要求；`prepare_hybrid_calibration()` 仍由 seed 重新构造 streams，没有接受封存 reservation 的参数。[manifest 写入](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/scripts/run_batch12_preflight.R:122>)、[production 准备](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/calibration_production.R:30>) | 不能把 preflight 目录直接当成已经 prepared 的 formal search；自身 reservation 与 foreign reuse 尚无统一运行接口 | 增加小范围 handoff adapter，校验同一 spec/来源/预算/任务/state 身份，直接采用该 reservation，并显式记录 consumption/ownership；不重新选 seed。 |
| Production 默认 RNG registry 范围落后 | `.production_prior_rng_paths()` 默认扫描批次 4–7、calibration/validation；第十二批 `preflight12_prior_paths()` 扫描了批次 4–11，但这不等于 production 默认已更新。[旧默认](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/production_runtime.R:6>)、[preflight 补充](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/calibration_preflight12.R:107>) | 正式启动不能只调用旧默认；若简单把自身第十二批 reservation 加入 foreign prior，又会被通用重用检查拒绝 | 启动时刷新完整历史/新 reservation ledger，区分本任务所有的未消费 states 与其他任务 states；保留严格防重用。 |
| Preflight 完成没有自动产生可启动资格 | manifest 明确 `not_ready`、`launch_authorized=FALSE`，资源函数也固定保留阻断项。[resource 状态](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/calibration_preflight12_resources.R:149>) | 不能手工改为 ready 或删掉 blocker 就启动 | 将必要测量/容量分配和上述 handoff 证据接入新的启动 gate；保留已完成 preflight 的原始来源与状态。 |

这些是现有接口之间的明确边界，不等于 PoP/PreP、ATE 或 bootstrap 公式已经发现错误。

### B. 已观察到实现形状，但实际资源影响尚未测定

| 关注 | 源码事实 | 当前不能下的结论 | 建议的局部处理 |
|---|---|---|---|
| Eager reservoir 准备 | Formal calibration preparer 在任何 trial 执行前生成 2×R=4000 个 scenario/rep reservoir，并将它们放进 payload/context。[源码](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/calibration_production.R:35>) | 不能仅凭纯 covariate payload 算术宣布 16 GiB 必然够或必然不够 | 评估按 scenario/rep 惰性生成/读取、持久化共享 reservoir；保持候选共用患者序列、命名随机流和恢复一致性。 |
| 每 trial 序列化完整 context 来求 hash | 每次 run metadata 创建时，对包含全部 shared reservoirs 的 `batch$production_context` 调 `.simulation_signature()`。[源码](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/simulation_replicates.R:521>) | 小规模 kernel timing 不能覆盖这一正式规模的 CPU、临时内存和磁盘 I/O；不能把示意工时当保证 | 将封存大对象与每任务小型 provenance 分离，复用已核验的不可变签名；修改后核验同输入/同流数值与 resume。 |
| Formal storage reserve 未分配 | 已有“所有 compact + 预定代表 full + 所有 failures”策略；正式预算的 full audit、failure、metadata/reservoir、atomic copy 体积未定。[resource 表](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/calibration_preflight12_resources.R:138>) | 不能把第十一批全部 draw 的 full audit 直接按 12000 trials 倍乘，也不能只按 debug compact 大小宣布磁盘足够 | 以真实保留策略测量正式预算的小样本路径，区分持续占用和临时峰值；再明确容量/备份/运行位置。 |
| 正式 validation 同样 eager 建 reservoir | 在 readiness 通过后，`make_independent_validation_plan()` 也一次构建全部 validation reservoirs。[源码](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/validation_production.R:101>) | 不能因正式 validation 尚未开始就认定其正式资源已就绪 | 先解决共用 production 层；等真实 winner 出现后，再按冻结 validation 计划检查资源。 |

当前资源报告的 `not_ready` 不是从一个临时发明的“至少多少 GB”阈值得出，而是正式峰值、存储 reserve 和全 context hashing 成本尚无充分证据。主流程目前串行，不存在已经测试通过的多 worker/集群执行能力；不应仅凭 CPU 核数改成并行。

### C. 科学问题、真实数据前置条件与解释边界

| 项目 | 当前实现/已确定事项 | 仍需明确的边界 |
|---|---|---|
| Review | 共用 design 接受显式 outcome-blind operational/final review；完整 simulation 为合成来源提供 scenario harmonization 声明。[simulation final review](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/simulate_complete_trial.R:268>) | 这不是实际临床/数据管理审查标准；用于真实研究前要提供外部可核验标准与记录。当前合成 DGP 校准可明确以该假设为条件，不必为临床系统另造一套默认标准。 |
| Normal prediction | 用户已确定 working+Normal 为主方法；保留共享参数不确定性和原 screening/ESS 规则 | 尾部模型误设与 Source PS 系数不确定性仍可作为敏感性研究；不在启动接线时顺带更换主预测法。 |
| BB/empirical | planning pilot 已实现；BB 做敏感性方向，empirical 做基准 | 仅有 observed-score 支持、可能漏尾；BB 不自动包含 Source PS 系数不确定性。完整设计敏感性运行需要另行冻结任务，不能把已有 planning bank 当作完成。 |
| Oracle final analysis | 已知总体 oracle 仅用于未筛选来源及 planning 对照 | Selection-adjusted final oracle 尚未解决；它不是主 working analysis 启动的必要条件，不能临时接入正式 estimator。 |
| MC 指标 | π0+/π1+ 和单侧 nominal α*=.05 已明确区分 | Reference scenario calibration 不是全 ATE-null uniform error control；正式报告必须沿用该科学解释。 |
| 无有效推断 | whole-analysis fallback 与终止状态已有定义 | `phi2=0` 且 CI/p 缺失的 trial 应报告推断不可用及频率，不能在论文中仅呈现为一次正常“不拒绝”。 |
| Config/record 形式 | 当前普通 lists、完整 trial record 和 batch contract 已能工作；历史 compatibility config 单独保留 | 无须为启动正式工作先把整项目改成三个 config class/完整 R 包；未来类型统一应作为独立、可回归的工程任务。 |

## 9. 推荐的最小剩余工作顺序

1. **先固定启动交接接口。** 直接读取第十二批保存的完整 preparation、下游规则、budget、source 和 reservation；校验同一任务 ownership，并刷新全历史 ledger。不要重建候选搜索、换 seed 或把 shortlist 误作 winner。
2. **处理正式规模的共享状态。** 以最小适配解决 eager reservoir 和重复完整 context hashing；继续复用现有 single-trial/design 内核。若采用惰性持久化，必须保持同 scenario/rep 跨候选的共用基线和同 seed 结果，保持中断恢复的 task 身份。
3. **做一轮预定小预算的正式配置资源检查。** 使用正式 B/B_boot=1000 的有限任务，测内存峰值、序列化/I/O、compact/预定 full/failure 占用和单条 runtime；任务数、情景与保留策略应在运行前声明。它是资源/工程检查，不是缩小 R 后冒充正式 calibration。
4. **资源就绪检查通过后再启动固定正式任务。** 完整 grid 和 shortlist 不临时扩展；每候选每情景 R=2000，不按中途结果追加 R/换 seed。保存所有 requested records 并严格区分 incomplete_execution、no_admissible_design 和 completed_with_winner。
5. **出现真实 winner 后再交给 independent validation。** 通过 producer/adapter 重算和 bundle 冻结，明确独立 validation plan；没有 winner 时保留 NULL，不拿 fixture 顶替。

这一顺序不要求重写 D1–D6、重新讨论已经确定的主方法，或先增加更多 planning-only 方法。工程调整使来源指纹变化时，需要建立新的执行来源链和明确兼容性证据；不能重盖旧 audit 或默认为旧 preflight 来源没有变化。

## 10. 按层人工审查清单

### 第一轮：只看契约与数据流

- [ ] 为当前任务选对 loader，明确是 planning、fixed-input、完整 trial、debug 或 formal。
- [ ] 写清每个入口目的、输入、输出、稿件 Section 和结果资格。
- [ ] 确认当前正式配置来自显式 spec；没有从 `prototype_config()` 继承历史 nS49/x30/M52 默认值。
- [ ] Stage 1 X/Y 联合生成；x 来自实际 Y；continuation 才查询完整 map；M=0 不启动 Stage 2。
- [ ] Planner/reassessment/review 只接收可用基线；truth/outcomes 没有越过这些模块边界。
- [ ] 第一次 simultaneous checkpoint 暂停；fixed M、既有分配、初始 CC 承诺保持。
- [ ] Locked IDs、screening availability、eligibility、ESS availability 和 recruitment credit 分别记录。
- [ ] Final analysis 使用完整 Stage 2 E/CC 和完全对应的 locked EC；Stage 1 不进入 final ATE。

### 第二轮：只看数值与失败路径

- [ ] PoP → PreP → 最小 M 的公式、priors、grid、所有 continuation/M=0 与稿件一致。
- [ ] MLE/Firth retry、截尾、ESS、mixing 和一侧 α* 规则没有被 pilot adapter 悄悄改变。
- [ ] Bootstrap 重复观测保留，hybrid 每 draw 重拟合 PS；失败 draw 不删除/补抽。
- [ ] Hybrid 失败后整次 CC-only 重做；最终不可用推断独立报告。
- [ ] 统计 numerical failure 进入指定 fallback；软件/数据错误停止并保存现场。
- [ ] 结构修改以原输入/原命名流回归；明确缺陷修正导致变化时另报依据，不强求旧数值。

### 第三轮：只看选择、独立性和运行完整性

- [ ] 全 candidate grid、完整向量去重、aliases、reference shortlist 和全轨迹均保留。
- [ ] Reference probability 没有被叫成完整 hybrid q/π；planning map lock 没有被叫成 calibrated design。
- [ ] Calibration 汇总使用全部 requested slots；MC bounds 和排名直接由 records 重算。
- [ ] 不完整搜索没有 winner；没有合格候选时真正 JSON null。
- [ ] Adapter 核验 search/candidate/rule/source/budget/完整 map，不只看 passed/calibrated 字段。
- [ ] RNG registry 包含全部历史及 reservation，own/foreign ownership 明确；不声称不同 cohort 有相同 bootstrap indices。
- [ ] Resume 不混入新 rule/source/budget/seed，也不重跑完成任务；每次失败现场可追溯。
- [ ] Formal validation 在有效证据、真实 winner 和显式 plan 之前零执行停止；之后只评价冻结规则。
- [ ] 内存、磁盘、full/compact/failure 保留、I/O、串行/并行能力和来源变更已有实际证据。

## 11. 配套阅读顺序

建议先读本文件，再按问题定位，而不是从旧 prototype 的第一行顺序阅读整个项目：

1. Design 规则：[第二批 D1–D6 报告](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/docs/DESIGN_BATCH2_REVIEW_ZH.md>)。该报告中“本批未完成”的事项是第二批当时状态，不能直接当作今天仍缺失。
2. 单条完整 trial：[第三批说明](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/docs/COMPLETE_TRIAL_BATCH3_ZH.md>)；重复/汇总：[第四批说明](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/docs/SIMULATION_BATCH4_ZH.md>)。
3. Calibration 及正式证据交接：[第五批说明](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/docs/HYBRID_CALIBRATION_BATCH5_ZH.md>)、[第七批说明](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/docs/CALIBRATION_VALIDATION_HANDOFF_BATCH7_ZH.md>)。
4. Independent validation：[第六批说明](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/docs/INDEPENDENT_VALIDATION_BATCH6_ZH.md>)，再结合第七批 production 交接更新。
5. 主方法与数值证据：[第九批方案](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/docs/PREDICTION_OPTIONS_BATCH9_ZH.md>)、[第十批诊断](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/docs/TRUE_X_PILOT_BATCH10_ZH.md>)、[第十一批精度](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/docs/NUMERICAL_PRECISION_PILOT_BATCH11_ZH.md>)。
6. 当前正式准备与阻断：[第十二批说明](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/docs/BATCH12_PREFLIGHT.md>)、[保存的 manifest](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/batch12_preflight/20261027_batch12/manifest.json>)、[resource plan](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/batch12_preflight/20261027_batch12/resource_plan.json>)。

审计完整、回归通过、远端文件哈希一致分别回答“证据是否保存”“受影响代码是否按预期工作”“上传内容是否一致”。它们都不能单独证明 hybrid 校准约束已满足、独立验证已通过或统计设计在所有情景下成立。
