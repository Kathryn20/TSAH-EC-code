# TSAH-EC 核心函数目录：静态初步审核

> 2026-10-28 目录迁移说明：以下函数职责保留为原始静态目录；表中旧源码路径/行号
> 对应迁移前快照。当前模块路径和 loader 请查[代码导航](../CODE_LAYOUT_GUIDE_ZH.md)，
> 或 `R/source_manifest.R` 的显式映射。原来源标识和审核结论没有因迁移而更改。

> 历史源码链接已转向本次迁移前保存的 `source_before/` 文件；原行号与来源标签保留。当前函数位置另见[当前函数索引](../code_review/CURRENT_FUNCTION_INDEX_ZH.md)。

本目录按当前代码组织 69 个核心函数，供先看结构、再定位输入和输出。这里只阅读函数定义、注释及调用关系；本轮没有运行 R、患者生成、bootstrap、simulation、calibration 或 validation，也没有完成逐行、数值或临床正确性审查。表中的“输出”表示接口返回的内容，不表示这些内容已获得正式统计验证。

稿件定位以本地 `section4_2_revision_20261026` 的 `template.tex` 为依据；当前冻结稿件标识为 `386214537f8dac33967dbc7576053ab533f0e262`。部分旧函数的注释或返回对象仍保留自己的历史版本，这些历史标识不能改读成当前版本。下列代码链接为本地绝对路径，行号对应本次静态读取。

## 阅读前先区分的接口层次

- `prototype_` 是历史命名，不表示所有相关函数都已弃用：Source PS、ESS、ATE、bootstrap 等共用实现仍在复用。应结合调用入口、显式参数和来源标识判断用途。
- `prototype_config()` 默认是历史 fixed-input debug 配置，不是当前稿件配置，也不是正式选中的规则。`design_reference_parameters()` 是另一份带历史来源标识的工作参数快照，不提供正式 winner。
- `target_size_planning.R` 目前放的是 **mapping 构建及给定 q 的概率汇总**；PoP、PreP、minimum-M 的具体算术在 `planning_helpers.R`；完整 mapping 的锁定和查询在 `design_target_size.R`。真正的候选搜索、hybrid 评价与证据交接分别位于 `calibration_*` 文件，不能只凭旧文件名认定它已经完成 calibration。
- `evaluate_target_map()` 汇总调用者提供的 q，不会运行完整 Stage 2；Binomial reference 也只是初筛。二者均不能替代完整 hybrid simulation 产生的条件决策概率。
- 下文标为“工程”的函数服务于接口、随机流、审计或运行控制；稿件给出的是原则，并没有规定这些 R 函数名或数据结构。现有 config/record 主要通过 list 和 data.frame 传递，本目录不假定另外存在完整的包级对象系统。

## 1. 配置与随机流基础

| 实际函数 | 文件与行 | 目的 | 主要输入 | 输出 | 稿件依据／性质 |
|---|---|---|---|---|---|
| `prototype_config()` | [prototype_core.R:6](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/prototype_core.R:6>) | 创建历史 fixed-input 兼容配置 | scenario、n_S、x、M、n_H、B、B_boot、seed 等 | 经检查的扁平 config list，含历史 debug／来源标识 | 工程兼容接口；默认值不是当前正式规则 |
| `design_reference_parameters()` | [design_reference.R:7](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/design_reference.R:7>) | 提供工作参数快照，避免把网格误作已选参数 | 无 | n_S、边界、priors、网格、示例；eta／theta_U／M 为 NULL | §7.1／7.3；返回值仍保留 `df9e585` 来源标识 |
| `make_complete_trial_streams()` | [simulation_data.R:60](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/simulation_data.R:60>) | 复用旧十个流，并追加 Stage 1 outcome 流 | seed | 11 个具名 L'Ecuyer-CMRG 状态 | §7、S2 的分量随机性；具体流布局为工程实现 |
| `make_production_component_streams()` | [production_runtime.R:28](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/production_runtime.R:28>) | 按 phase 保留新分量状态，并与已登记历史状态检查重用 | master_seed、R、calibration／validation phase、prior_states | H0／H1 各 replicate 的具名 streams、schedule、scheme | S2 独立流原则＋工程；推进状态不生成患者；候选共用流由上层绑定，no-data 环境另由 preflight guard 管理 |
| `with_prototype_rng()` | [prototype_core.R:159](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/prototype_core.R:159>) | 在指定分量状态下执行表达式，并恢复调用者 RNG | stream、expr | 表达式结果 | 工程；它本身不决定科学规则，expr 可以包含随机生成 |

## 2. Design D1：Stage 1 gate

| 实际函数 | 文件与行 | 目的 | 主要输入 | 输出 | 稿件依据／性质 |
|---|---|---|---|---|---|
| `stage1_gate()` | [design_stage1.R:29](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/design_stage1.R:29>) | 按明确边界判断 Stage 1 路径 | x、n_S、r_L、r_U | `futility`／`early_positive`／`continue` 及标志 | §3；early positive 是 benchmark-based program decision，不能解释为比较性 ATE 结论 |

## 3. Design D2：PoP、PreP、mapping 与查询

| 实际函数 | 文件与行 | 目的 | 主要输入 | 输出 | 稿件依据／性质 |
|---|---|---|---|---|---|
| `beta_binomial_mass()` | [planning_helpers.R:20](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/planning_helpers.R:20>) | 积分掉 beta 随机概率，形成未来响应计数的 predictive mass | m、beta shapes a／b | s=0,…,m 的概率向量，并检查有限性与总和 | §4.1、S1；是 PreP 双重求和的计数权重，不是最终检验概率 |
| `posterior_superiority()` | [planning_helpers.R:37](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/planning_helpers.R:37>) | 计算独立 beta 后验下的 PoP | a_E、b_E、a_C、b_C | P(p_E > p_C)；整数 a_E 用有限和，其余走积分分支 | §4.1；这里没有 EC 或最终 ATE estimator |
| `predictive_probability()` | [planning_helpers.R:77](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/planning_helpers.R:77>) | 对未来两臂响应计数求和，计算 PreP | n_S、x、m、两臂 priors、eta | 单个 m 的 predictive probability | §4.1、S1 beta-binomial predictive mass |
| `select_target_size()` | [planning_helpers.R:107](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/planning_helpers.R:107>) | 找到满足 PreP 阈值的最小候选 m | x、priors、eta、theta_U、theta_L、candidates、M_cap | M、状态、完整 PreP grid、搜索配置 | §4.2；旧 helper 有显式 cap 扩展分支，当前 design wrapper 不允许扩展稿件 grid |
| `build_target_map()` | [target_size_planning.R:12](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/target_size_planning.R:12>) | 对全部 continuation x 调用 minimum-M selection | Stage 1 边界、priors、阈值、候选 grid | mapping、逐路径 trace、config；未评价校准 | §4.2；保留 M=0，不产生 hybrid winner |
| `build_design_target_map()` | [design_target_size.R:64](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/design_target_size.R:64>) | 规范化 design 输入后复用旧 mapping builder | n_S、边界、priors、阈值、candidates | 同一目标 map，搜索 cap 固定为给定 grid 上界 | §4.2／7.3；当前 design 接口 |
| `freeze_target_map()` | [design_target_size.R:184](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/design_target_size.R:184>) | 锁定完整 mapping、trace 和来源 | target_map、manuscript_commit、可选 rule_id | 带完整性 checksum 的 frozen planning map | §4.2 的预先规定原则＋工程锁；始终 `not_calibrated` |
| `validate_frozen_target_map()` | [design_target_size.R:212](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/design_target_size.R:212>) | 检查锁定对象、全部路径、配置和来源绑定 | rule、可选 expected_config／commit | 通过则 invisible TRUE，否则停止 | 工程完整性检查；不是对统计性能的独立验证 |
| `query_target_size()` | [design_target_size.R:285](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/design_target_size.R:285>) | Stage 1 continuation 后查询冻结的 M(x) | rule、x、明确 expected_config／commit | M、status、PreP、是否启动 Stage 2、来源 | §3／4.2；M=0 明确保留为不启动 Stage 2 |
| `evaluate_target_map()` | [target_size_planning.R:40](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/target_size_planning.R:40>) | 汇总 Stage 1 精确概率与调用者提供的 q0／q1 | target_map、p0／p1、alpha_star、q、q_source、c0／c1 | program positive probabilities 与点概率条件；缺 q 时 pending | §4.2；兼容算术入口，不估计 q，不处理完整 MC 资格 |

## 4. Design D3：Source PS 与 EC information planning

| 实际函数 | 文件与行 | 目的 | 主要输入 | 输出 | 稿件依据／性质 |
|---|---|---|---|---|---|
| `fit_prototype_source()` | [prototype_source.R:47](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/prototype_source.R:47>) | 拟合 baseline-only working Source PS，保留一次 Firth retry | trial／historical baselines、config、stage、audit | source fit、拟合与重试记录；预期数值失败为专门 condition | §5／6、S3 numerical recovery；重复 bootstrap 行不去重 |
| `prototype_source_scores()` | [prototype_source.R:140](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/prototype_source.R:140>) | 将已拟合 Source PS 应用于新基线 | fit、newdata | 与输入行对齐的 logit／probability | §5.1／6.2；不通过 clipping 隐藏不可用预测 |
| `source_odds_weights()` | [prototype_source.R:162](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/prototype_source.R:162>) | 计算 odds weights、既定截尾和 Kish ESS | fit、selected historical rows、config、stage | raw／truncated weights、截尾界、ESS、IDs | §5.2／6.2、S3；空池 ESS=0，bootstrap 重复观测保留 |
| `prototype_summarize_ess()` | [prototype_ec.R:76](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/prototype_ec.R:76>) | 对全部预定 predictive draws 计算既定 ESS 分位数 | draws 的 ess／available、config 的 B／xi／quantile_type | 单个 Planning ESS；有 unavailable draw 时抛专门数值失败供外层 fallback | §5.2、S3；真实空池零 ESS 保留，不删除失败 draws 或把 unavailable 改写成零 |
| `prototype_cc_requirement()` | [prototype_ec.R:58](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/prototype_ec.R:58>) | 将有限非负 EC recruitment credit 转成最低 CC 需求 | M、rho_min、ec_credit | 整数 max(ceil(rho_min·M), ceil(M−ec_credit)) | §5.2–5.3；D5 还需在外层保留既有承诺并施加 cap，不能把本函数误作完整 top-up 规则 |
| `plan_ec_information()` | [prototype_ec.R:95](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/prototype_ec.R:95>) | 用 Stage 1／历史基线预测 EC 信息及初始 CC 目标 | stage1、historical、含 M／B 的 config、prediction stream | 全部 draw 状态／成员、Planning ESS、recruitment credit、n_cc_plan | §5.1–5.2、S3；主路径为 Normal；unavailable ESS 与空池零 ESS 分开 |

## 5. Design D4：招募、分配与 checkpoint

这些函数操作分配标签和名额，不自行生成患者基线或结局。

| 实际函数 | 文件与行 | 目的 | 主要输入 | 输出 | 稿件依据／性质 |
|---|---|---|---|---|---|
| `design_initial_allocation()` | [design_recruitment.R:37](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/design_recruitment.R:37>) | 随机排列初始固定名额 | M、n_cc_plan、allocation stream | 恰好 M 个 E、n_cc_plan 个 CC 的内部序列 | §5.3、S3；隐藏分配的工程表示 |
| `design_checkpoint_index()` | [design_recruitment.R:48](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/design_recruitment.R:48>) | 找首次同时满足两臂阈值的位置 | assignments、M、n_cc_plan、kappa | 首个 checkpoint index，未达到为 NA | §5.3；不能只看总入组比例 |
| `design_recruitment_state()` | [design_recruitment.R:63](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/design_recruitment.R:63>) | 根据既有分配重建当前人数及名额状态 | assignments、固定 M／初始 CC、当前 CC target／cap | 两臂人数、阈值、checkpoint 和 assignment snapshot | §5.3＋工程状态接口 |
| `design_next_assignment()` | [design_recruitment.R:115](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/design_recruitment.R:115>) | 消费一个隐藏标签；checkpoint 后暂停 | state、pending_labels、reassessment_complete | 当前 assignment、更新 state／queue、paused／completed 状态 | §5.3；reassessment 未完成不能越过 checkpoint |
| `design_remaining_allocation()` | [design_recruitment.R:163](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/design_recruitment.R:163>) | CC 目标确认后分配剩余名额 | checkpoint state、n_cc_final、独立 remaining stream | 剩余两臂名额、标签、resume／completed state | §5.3、S3；保持既有分配、M 和初始 CC 承诺 |

## 6. Design D5：reassessment、EC lock、CC top-up

| 实际函数 | 文件与行 | 目的 | 主要输入 | 输出 | 稿件依据／性质 |
|---|---|---|---|---|---|
| `reassess_lock_topup()` | [design_recruitment.R:284](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/design_recruitment.R:284>) | 在首次 checkpoint 用 accrued E+CC 基线重新筛选、review、计算 ESS 并锁定 EC／CC 目标 | accrued、historical、n_cc_plan、config、显式 review_record／provider | locked_ec、独立 eligibility、operational ESS／credit／status、n_cc_final、剩余名额 | §5.3、S3；预期数值失败走 capped fallback，数据／程序错误停止 |
| `implement_stage2()` | [prototype_ec.R:244](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/prototype_ec.R:244>) | 将预先生成的模拟候选基线接到共用 D4–D5 engine | data、plan、config、分配 streams | 完成招募的 baseline trial、trajectory、lock／operational 记录 | §5.3＋simulation adapter；显式提供 synthetic-DGP harmonization 假设，不等于真实临床 review |

`prototype_ec_review()` 是同文件的历史兼容 helper；共用 D5 通过显式 review record/provider 处理 eligibility。锁定成员与“本次分析可否使用 EC”是两个字段，不能合并理解。

## 7. Design D6：最终 ATE 与 bootstrap

| 实际函数 | 文件与行 | 目的 | 主要输入 | 输出 | 稿件依据／性质 |
|---|---|---|---|---|---|
| `mix_prototype_ate()` | [prototype_analysis.R:7](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/prototype_analysis.R:7>) | 计算 ESS-capped control mixing 和风险差 | E／CC／EC outcomes、EC weights、rho_min | 各响应均值、ESS、mixing shares、ATE estimate | §6.1–6.2；单次估计公式，不给推断有效性结论 |
| `bootstrap_prototype_ate()` | [prototype_analysis.R:231](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/prototype_analysis.R:231>) | 执行某一个固定分析分支的分层 bootstrap | trial、external、config、stream、hybrid／cc_only branch | 所有 attempted draws、indices、SE／failure reason | §6.3、S3；保留重复观测，hybrid resample 重拟合 PS，不补抽或删失败 draw |
| `analyze_stage2()` | [prototype_analysis.R:306](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/prototype_analysis.R:306>) | 完成 final review、PS／weights／mixing、推断及 whole-analysis fallback | 完整 Stage 2 trial、locked_ec、config、bootstrap streams、eligibility／final_review | ATE、SE、CI、p-value、decision、branch、fallback 与 bootstrap evidence | §6、S3；历史入口允许未提供 review 时的 synthetic 兼容假设 |
| `analyze_locked_stage2()` | [prototype_analysis.R:460](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/prototype_analysis.R:460>) | 在共用 D6 入口先检查实际人数、固定 M 和锁定 IDs，再调用分析 | trial、locked_ec／locked_ids、M、n_cc_final、config、streams、独立 final_review | 原分析结果＋人数、lock 和 review provenance | §6、S3；非空且可用 EC 要求显式 final review，不携带自动临床批准 |

## 8. DGP、完整单条 trial、重复运行与 audit

| 实际函数 | 文件与行 | 目的 | 主要输入 | 输出 | 稿件依据／性质 |
|---|---|---|---|---|---|
| `calibrate_prototype_truth()` | [prototype_data.R:36](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/prototype_data.R:36>) | 根据目标边际风险确定 outcome coefficients | scenario、beta_X、p0／p1 | beta0、betaT、边际风险、ATE truth、求解方式 | §7.1.2；是确定 DGP truth，不是校准 trial design |
| `prepare_simulation_scenario()` | [simulation_data.R:79](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/simulation_data.R:79>) | 固定一个 stable primary DGP 情景 | H0／H1、n_H、lambda、p0／p1、beta_X | 参数、固定 truth、scenario_signature；不生成患者 | §7.1.2；当前实现限制为既定 primary baseline profile |
| `generate_stage1_cohort()` | [simulation_data.R:159](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/simulation_data.R:159>) | 联合生成 Stage 1 基线和 E 组响应 | n_S、prepared scenario、Stage 1 两个 streams | ID、X1–X6、响应概率、Y；由调用者得到 x | §3、§7.1.2、S2 complete hybrid simulation |
| `generate_stage2_baselines()` | [simulation_data.R:188](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/simulation_data.R:188>) | 生成历史基线和 Stage 2 候选容量 | M、scenario、historical／trial baseline streams | 固定 n_H 历史行及 2M candidate baseline 行 | §7.1.2；候选容量不等于实际入组，不含结局 |
| `draw_prototype_outcomes()` | [prototype_data.R:112](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/prototype_data.R:112>) | 招募／lock 完成后生成 Stage 2 与历史结局 | implementation、historical、truth、config、outcome streams | outcome-complete trial／historical data | §7.1.2；结局不参与已完成的 operational lock |
| `make_stage2_reservoir()` | [simulation_reservoir.R:8](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/simulation_reservoir.R:8>) | 为候选 mapping 比较生成共用的最大容量基线池 | capacity_M、scenario、streams | baseline-only reservoir、容量、来源／流绑定、signature | §7／S2 配对比较＋工程；调用会生成患者基线，不能用于 no-data preflight |
| `simulate_complete_trial()` | [simulate_complete_trial.R:152](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/simulate_complete_trial.R:152>) | 联合 Stage 1 → gate → M(x) → 既有 Stage 2 流程 | frozen rule、design／scenario／run specs、可选明确 streams／reservoir | data、gate、target、`plan`（EC planning 结果）、implementation、outcomes、analysis、record、audit、timings 等 | §3–7、S2；test fixtures／faults 受 test_mode 限制，旧 kernel 标签保留 |
| `prepare_trial_batch()` | [simulation_replicates.R:113](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/simulation_replicates.R:113>) | 在生成 trial 前绑定有限任务、来源和随机流 | rule、design、scenarios、phase、profiles、seed、可选 execution context | sealed batch specification、tasks／streams 等 | §7／S2；工程调度，不执行完整 trial |
| `run_trial_batch()` | [simulation_replicates.R:428](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/simulation_replicates.R:428>) | 串行执行预定任务、checkpoint、resume，程序错误保存现场并停止 | batch、output_dir、resume、progress | 全部 requested records、timings、manifest／checkpoints | §7／S2、S3；formal context 与 test runner 有独立资格检查 |
| `summarize_trial_records()` | [simulation_summary.R:122](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/simulation_summary.R:122>) | 按情景／phase／budget 分开汇总 requested trials | records、group_by | 决策与 unknown 数、入组、可评价估计／CI、fallback 等汇总 | §7.2–7.3、S2／S3；不以汇总本身宣布 admissible 或 validated |
| `write_complete_trial_audit()` | [simulation_audit.R:202](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/simulation_audit.R:202>) | 保存已完成单条 trial 的数据与完整审计包 | result、全新 path | 原始 RDS、可读 settings／records／data、audit、manifest 路径 | 工程审计；不覆盖历史目录 |
| `save_complete_trial_failure()` | [simulation_audit.R:349](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/simulation_audit.R:349>) | 为 data／software error 保存故障现场 | 原 error、context、specs、rule、streams、audit、timings、failure_dir | 新 failure RDS 路径；保存失败另给诊断 | S3 error-stop 原则＋工程；调用者仍须抛出原错误，不能据此赋 phi=0 |

## 9. Calibration：候选、算术、执行与证据

| 实际函数 | 文件与行 | 目的 | 主要输入 | 输出 | 稿件依据／性质 |
|---|---|---|---|---|---|
| `prepare_calibration_candidates()` | [calibration_candidates.R:9](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/calibration_candidates.R:9>) | 生成全部阈值对 mapping、去重、保留 aliases 并作 reference screening | 明确 search_config | 全部 pair maps／traces、unique candidates、reference diagnostics、shortlist | §4.2／7.3、S2；payload 保留 `not_calibrated`，不产生 hybrid winner |
| `exact_reference_probability()` | [calibration_contract.R:83](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/calibration_contract.R:83>) | 精确枚举 independent-Binomial Stage 2 reference rejection | m、p_e、p_c、alpha_star | q_tilde(m)；m=0 返回 0 | S2 Binomial reference；使用 Stage 2 unpooled Wald，不含 EC／Stage 1 pooled counts |
| `cp_program_bounds()` | [calibration_selection.R:26](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/calibration_selection.R:26>) | 为全部 requested program decisions 构造保守 CP 界 | positives r、unresolved u、R、confidence | 点概率（u=0 时）、[r/R,(r+u)/R]、CP L／U | S2／S3；L 按 r，U 按 r+u，不把 alpha_star 与 MC 约束混为一谈 |
| `assess_hybrid_candidates()` | [calibration_selection.R:74](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/calibration_selection.R:74>) | 从全部 records 重算候选 MC 条件和入组资格 | records、candidate_table、c0／c1、confidence、完成标志 | 每候选 counts／bounds、H1 enrollment、ranking eligibility | §4.2、S2；共用算术输出仍带 debug／未校准标签，正式资格由证据链确定 |
| `select_hybrid_rule()` | [calibration_selection.R:158](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/calibration_selection.R:158>) | 对合格候选按未四舍五入指标排名 | assessments、search_complete、限定的 debug mode | ranking、selected ID 或 NULL、debug 状态 | S2 排序；本函数公开 mode 仅 `calibration_debug`，不是正式结果入口 |
| `prepare_hybrid_calibration()` | [calibration_production.R:6](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/calibration_production.R:6>) | 准备正式或 handoff-debug search 的执行上下文 | preparation、design、scenarios、budget、seed、ID、mode、sources／registry | sealed search、batches、streams、共用 reservoirs | §4.2、S2；**会生成 reservoirs**，不是 dry-run／no-data preflight |
| `run_hybrid_calibration()` | [calibration_production.R:120](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/calibration_production.R:120>) | 执行已冻结 shortlist 并生成 evidence | search、output_dir、resume、progress | records、assessment、ranking、selection、adapter／audit | §4.2、S2；公开入口拒绝 unit fixture，错误时生成 incomplete evidence 并停止 |
| `make_calibration_evidence()` | [calibration_handoff.R:159](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/calibration_handoff.R:159>) | 从原始 requested records 生产可重算交接证据 | sealed search、全部 records、execution_complete、可选匹配 mode | raw records／search、重算 assessment／ranking／winner、来源与 signature | S2＋工程 producer；不能手工传入 winner，debug／unit 来源永久保留 |
| `adapt_calibration_evidence()` | [calibration_handoff.R:224](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/calibration_handoff.R:224>) | 重算并核对 producer 输出，再判断正式交接资格 | evidence 或 RDS path、verify_sources | readiness、重算 selection、frozen_design 或 NULL、签名 | S2 冻结交接＋工程 adapter；不只相信 passed／calibrated 字段 |
| `freeze_calibration_winner()` | [calibration_handoff.R:267](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/calibration_handoff.R:267>) | 返回 adapter 重算出的 whole-design bundle | evidence、verify_sources | frozen design；无 winner 时 NULL | S2；formal readiness 还须核对证据 mode、来源与完成状态，不能只看“有 bundle” |

`select_hybrid_rule()` 的算术被 handoff 层复用；正式 `completed_with_winner`、`no_admissible_design`、`incomplete_execution` 的资格和来源由 handoff producer／adapter 判断。第五批 `prepare_hybrid_calibration_debug()`／`run_hybrid_calibration_debug()` 是保留的独立 debug controller，不应与正式 `prepare_hybrid_calibration()`／`run_hybrid_calibration()` 混用。

## 10. Independent validation：readiness、plan 与执行

| 实际函数 | 文件与行 | 目的 | 主要输入 | 输出 | 稿件依据／性质 |
|---|---|---|---|---|---|
| `check_validation_readiness()` | [validation_frozen.R:81](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/validation_frozen.R:81>) | 在 RNG／DGP 前检查正式 winner 与 evidence／bundle | selection、可选 frozen_bundle／calibration_evidence | ready 或具体 not_ready 原因；缺 winner 时零正式 trial | S2；手工 asserted winner、debug 资格和来源不足不能代替正式 evidence |
| `make_independent_validation_plan()` | [validation_production.R:62](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/validation_production.R:62>) | 有真实正式交接后绑定独立验证任务 | evidence、bundle、显式 R／seed／ID／目录、prior registry／sources | sealed plan、新 streams／reservoirs；B／B_boot 取自被评价的实现 | S2；**会分配流和生成 reservoirs**，不是 readiness-only 检查 |
| `run_independent_validation()` | [validation_entry.R:9](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/validation_entry.R:9>) | 先做 readiness，合格且有显式 sealed plan 才执行 | selection、bundle、evidence、validation_plan、output_dir、resume | 不就绪时零执行 readiness；否则固定规则 validation 结果 | S2；不搜索／重选候选，不替 formal R／budget 猜默认值 |
| `classify_validation_counts()` | [validation_assessment.R:24](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/validation_assessment.R:24>) | 根据两情景 CP 界作分类 | H0／H1 r／u／R、执行完成标志、c0／c1／confidence | passing／failing／inconclusive 或 incomplete_execution、bounds | S2；纯计数分类函数，单独调用不能建立正式 validation 资格 |

第六批 `prepare_validation_debug()`／`run_validation_debug()` 继续服务于显式 fixture workflow。它们不接替 NULL winner，也不因跑通流程而成为正式 independent validation。

## 11. Batch 12：不生成数据的 preflight

| 实际函数 | 文件与行 | 目的 | 主要输入 | 输出 | 稿件依据／性质 |
|---|---|---|---|---|---|
| `preflight12_specification()` | [calibration_preflight12.R:15](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/calibration_preflight12.R:15>) | 声明显式正式候选范围、数值预算、MC 规则和下游方法 | 无 | preflight spec；launch_authorized=FALSE | §4.2／7.3、S2；固定工作方法与预算的工程规格，不是 winner |
| `prepare_preflight12_candidates()` | [calibration_preflight12_candidates.R:119](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/calibration_preflight12_candidates.R:119>) | 在局部 scope memoize 重复概率调用，复用原 mapping 构建 | config、可选 progress | 原 preparation payload＋独立 memoization_audit | §4.1／4.2、S2＋工程加速；不改变统计公式、搜索规则或全局函数 |
| `with_preflight12_no_data()` | [calibration_preflight12.R:53](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/calibration_preflight12.R:53>) | 阻止数据／trial／bootstrap 调用及随机变元生成 | expr | value＋guard evidence；被禁止调用时停止并恢复环境 | 工程 guard；允许确定性随机状态初始化／推进，不执行对应随机样本 |
| `preflight12_resource_plan()` | [calibration_preflight12_resources.R:77](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/calibration_preflight12_resources.R:77>) | 从已保存证据和主机快照计算工作量并列出资源缺项 | preparation、显式 budget、host_snapshot、source_version | workload／cost／storage 表、资源状态和 blockers | 工程资源规划；小 pilot 速率不是正式 runtime 保证，也不是统计校准 |

## 12. 隔离 pilots：方法与精度诊断

这些接口必须通过各自 opt-in loader 使用；它们不是正式 design 的默认替代方法。其 fixed-input 结果不能估计完整 two-stage q0／q1、pi0+／pi1+、Type I error 或 power。

| 实际函数 | 文件与行 | 目的 | 主要输入 | 输出 | 稿件依据／性质 |
|---|---|---|---|---|---|
| `oracle_population_density_ratio()` | [pilot_source_oracle.R:29](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/pilot_source_oracle.R:29>) | 用已知联合 mixture 密度计算 population oracle ratio／score | X1–X6、lambda、可选 n_trial／n_history | log densities、log ratio／ratio、可选 source logit／probability | 第八批实验诊断；对照 §5 的 working PS，不是 locked-EC final oracle |
| `pilot_source_plan_bank()` | [pilot_source_oracle.R:154](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/pilot_source_oracle.R:154>) | 保持 Normal prediction／screening，比较 working 与 oracle score provider | Stage 1／历史 baselines、config、stream、method | 最大 planning bank、逐 pool weights／ESS 等 diagnostics | 第八批隔离 pilot；B≤250，不改正式主路径 |
| `prediction_plan_bank()` | [pilot_prediction_models.R:95](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/pilot_prediction_models.R:95>) | 冻结 provider 后只改变预测 score 分布 | baselines、config、stream、provider、normal／empirical／BB、可选 frozen_provider | scores、参数、indices、BB weights、池／ESS、状态、RNG records | 第九批实验；B≤250；empirical／BB 的 observed-support 限制不等于预测正确性 |
| `true_x_plan_bank()` | [pilot_true_x_models.R:95](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/pilot_true_x_models.R:95>) | 对已知 F_trial 生成的 physical-X bank 评分并作 planning | frozen_provider、config、xbank | scores、screening masks／IDs、weights、ESS、未观察尾部成员信息 | 第十批 DGP-informed benchmark；不作为可实施主 prediction 方法 |
| `precision11_plan_bank()` | [pilot_precision11_adapters.R:21](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/pilot_precision11_adapters.R:21>) | 隔离适配较大预算的 working＋Normal bank | Stage 1／历史 baselines、config、stream、可复用 fit | 既有 bank shape＋adapter 来源记录 | 第十一批条件数值精度 pilot；B≤2000，不放宽正式入口 |
| `precision11_bootstrap_prefixes()` | [pilot_precision11_adapters.R:68](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/results/code_layout_migration/20261028_layout01/source_before/R/pilot_precision11_adapters.R:68>) | 在同一冻结完成数据包上比较 nested bootstrap budgets | trial、locked_ec、config、streams、budgets、eligibility／review | 各预算 analyses／banks／indices／requests 及 adapter provenance | 第十一批条件数值精度 pilot；保留 failure draw 与 whole-analysis CC-only fallback，不重新招募／锁定 |

第八至十一批的任务总控分别在 `pilot_precision_controller.R`、`pilot_prediction_controller.R`、`pilot_true_x_controller.R`、`pilot_precision11_controller.R`；表中列的是值得优先审查的计算边界。总控负责固定任务、来源／流登记、checkpoint 和 resume，不应被当成另一个完整 design engine。

## 初步审核时可沿着的主调用链

1. 先看 `stage1_gate()`、`query_target_size()`：明确早停、continuation 和 M=0。
2. 再看 `plan_ec_information()` → D4 allocation／checkpoint → `reassess_lock_topup()`：区分预测信息、实际锁定信息和 recruitment credit。
3. 然后看 `analyze_locked_stage2()` → `analyze_stage2()` → `bootstrap_prototype_ate()`：区分共同 design 接口与历史兼容默认行为。
4. 最后从 `simulate_complete_trial()` 追到 batch、calibration evidence 和 validation gate：区分可运行能力、debug workflow、正式 evidence 和独立验证状态。

本目录仅提供审核入口，不对任何候选规则、统计阈值、临床 review 标准或正式运行资格作新的决定。
