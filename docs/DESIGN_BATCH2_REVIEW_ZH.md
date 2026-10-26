# 第二批 D1–D6 design 函数审查与交付

本批依据 Overleaf 项目 `6a31e0df97c5bf29b22afaf8` 的远端 commit
`df9e585fae98a6a0570388d68d17a64ac8117f4e`。开始工作时 `git ls-remote origin HEAD`
与本地 checkout HEAD 一致。阅读范围为 Sections 3–6、相关 predictive/EC safeguards
补充材料，以及 Section 7.3 的 working 参数。未修改稿件。

收尾远端复核发现新 commit `a4ee3765a82ee2fa3ee5ad422e6ab0061a4cfefb`。
逐项 diff 确认仅精简 Section 7.3 的解释文字，未改变本批 D1–D6 的公式、规则或 working
参数。因此本批代码和已完成验证继续保留实际依据 `df9e585`，另记录与 `a4ee376` 的
兼容性复核；没有改写测试报告或历史结果的来源版本。

## 依据变化、依赖与最小兼容

最新稿件与上次框架审查的 `b679962` 不同：working Stage 1 为
`n_S=68, r_L=28, r_U=45`；fixed-input 说明使用 `x=41`。Planning E prior 为
Beta(1,1)，C prior 为 Beta(9,11)；`M=140:200`，eta 为 .90 至 .99、步长 .01，
theta_U 为 .35 至 .60、步长 .05；theta_L=.10。共 60 个阈值配置，禁止运行中扩展。
稿件的 .93/.35 仅为 illustration，不是选中并验证的规则。

第一批三个 config 类和统一 `TrialRecord` 尚未实现。本批没有假定它们存在，也没有
顺带实现第一批或整包重构。D1/D2 使用显式参数；D3–D6 继续接收原有 config list，
只读取其所需字段。`design_reference_parameters()` 暴露新的 working 参数，
显式返回 eta/theta_U/M=NULL，不选择任何阈值、mapping 或最终样本量。

`prototype_config()`、历史 fixed-input 入口以及原始 audit 的参数和 provenance 保留。
因此 `n_S=49,x=30,M=52` 只作为历史 debug 回归 fixture，不能作为新稿件的正式场景。

## 文件与模块对应

| 模块 | 代码文件 | 本批处理 |
|---|---|---|
| D1 Stage 1 gate | `R/design_stage1.R` | 新增独立 count rule 和输入检查 |
| D2 Target-size rule | 原 `R/planning_helpers.R`、`R/target_size_planning.R`；新增 `R/design_target_size.R` | 复用旧概率公式，增加禁止扩展的入口和完整性锁定/查询 |
| D3 EC planning | `R/prototype_ec.R`、共用 `R/prototype_source.R` | 保留统计计算，整理输入及 unavailable/empty 状态 |
| D4 Recruitment | 新增 `R/design_recruitment.R` | 与患者生成分离的配额、状态、单步分配和 checkpoint |
| D5 Reassessment/lock/top-up | `R/design_recruitment.R`；旧 `implement_stage2()` 留在 `R/prototype_ec.R` | 提取 baseline-only 共用规则，旧入口作为兼容 adapter |
| D6 Final ATE | `R/prototype_analysis.R` | 保留估计/推断内核，增加 strict locked-input 与独立 final review 入口 |
| 来源与加载 | `R/design_reference.R`、`R/load_design.R` | 最新 working reference；不加载 DGP 或 replicate/calibration controller |

`R/load_fixed_input_prototype.R` 仍加载旧调试链，只新增 recruitment rules 的加载依赖。
`R/load_design.R` 不加载 `prototype_data.R` 或 `prototype_run.R`。共用 design 函数不生成
患者或结局、不读取模拟真值，也不重复运行 trials。

## D1：目的、输入、输出、规则与实现

稿件 Section 3（`template.tex:441–461`）：x<=r_L 停止、r_L<x<r_U 继续、x>=r_U
为 benchmark-based early positive。early positive 不解释为 comparative ATE 检验成功。

| Function | 目的 | 输入 | 输出 |
|---|---|---|---|
| `validate_stage1_rule()` | 在计算前校验规则 | n_S、r_L、r_U | 合法则通过，否则 ordinary input error |
| `stage1_gate()` | 独立执行三路径 gate | 实际 x 和明确边界 | decision、is_continuation、early_positive、Stage 1 positive flag |

旧 runner 只有“fixed-input 必须 continuation”的检查。本批新增通用纯函数，不生成 Stage 1
数据、不把 Stage 2 decision 赋给早停路径。当前边界 28/29/44/45 与历史规则均有检查。

## D2：目的、输入、输出、规则与实现

稿件 Section 4.1/4.2（`template.tex:473–552`）：Beta-binomial predictive masses →
PoP → PreP；在明确 grid 中取最小合格 M。无合格值为 M=0，theta_L 只分类失败。

| Function | 目的 | 输入 | 输出 |
|---|---|---|---|
| `beta_binomial_mass()` | 计算 predictive mass | m 和 beta shapes | 长度 m+1 的概率向量 |
| `posterior_superiority()` | 计算 PoP | 两个 beta posterior 的 shapes | P(p_E>p_C) |
| `predictive_probability()` | 计算 PreP | n_S、x、m、priors、eta | 对未来 E/C counts 积分后的概率 |
| `select_target_size()` / `build_target_map()` | 保留兼容 helper | planning 参数、grid | 单路径 search trace／完整 mapping |
| `build_design_target_map()` | 本版无扩展的 design 入口 | 显式 priors、阈值、边界、grid | 每个 continuation x 的 M、状态和完整轨迹 |
| `freeze_target_map()` | 锁定已经构建的 planning mapping | mapping、source commit、可选 rule ID | 带 canonical config、全部路径/轨迹和 MD5 的 planning artifact |
| `validate_frozen_target_map()` | 检查完整性与期望配置 | artifact，可选 expected config/source | 通过或普通 mismatch/integrity error |
| `query_target_size()` | 在 continuation 后查询 M | artifact、x、必需 expected config/source | M、状态、PreP、rule ID；M=0 明确不启动 Stage 2 |

旧 PoP/PreP/minimum-M 公式和旧 optional-expansion helper 未改；新入口拒绝扩展。
冻结前检查所有有序 continuation x、M=0、配置、grid、search trace 和 minimum-M 规则。
内部 helpers `.target_planning_config()`、`.validate_target_map_payload()` 分别做 canonical
输入检查和轨迹检查；`.target_rule_commit()` 检查 source SHA；`.target_rule_md5()`
计算 serialize-v3 checksum。可选 M_cap 精确读取，避免 R partial matching。

这只是 **planning mapping 的计算完整性锁定**：始终 `not_calibrated`、`admissible=NA`。
MD5 检测意外修改，不是认证签名；轨迹核验不独立重算全部 PreP。它不冻结完整 EC/分析规则，
也不替代后续 calibrated-design freeze。查询要求实际 expected config/source，NULL 不能绕过绑定。

## D3：目的、输入、输出、规则与实现

稿件 Sections 5.1–5.2（`template.tex:595–691`）与 S3：Stage 1 vs 全部历史基线拟合
Source PS，joint posterior 每 draw 共用一组 mu/sigma²，产生 K_ref=M 个 reference scores。
全部 B draws 入 ESS summary；空池贡献 0，不可用预测保留 NA 并 credit 0。

| Function／共用函数组 | 目的 | 输入 | 输出 |
|---|---|---|---|
| `prototype_baseline_view()` | 限定可见数据 | 数据 frame、所需基线列 | 唯一 ID 的 baseline-only frame |
| `fit_prototype_source()` / `prototype_source_scores()` | Source PS 拟合及同参数化打分 | 指定 trial proxy／历史基线、固定模型 | fit、MLE/Firth attempts、logit/probability |
| `prototype_support_radius()` / `prototype_support_indices()` | 定义 support pool | trial/reference 与历史 scores | pooled-within SD radius 和 unique EC indices |
| `source_odds_weights()` | 计算 source-odds 权重和 ESS | fit、选中 EC、截尾规则 | raw/truncated weights、bounds、ESS |
| `prototype_summarize_ess()` | 汇总全部 draws | B 行含 status 的 ESS | quantile、availability、reason |
| `prototype_cc_requirement()` | 将可记入的 EC 信息转换为 CC 人数 | M、rho_min、EC credit | max(ceil(rho_min*M),ceil(M-credit)) |
| `plan_ec_information()` | 串联初始 planning | Stage 1／历史基线、config、预测 stream | draws/IDs、Planning ESS、credit、CCplan、fit/status/reason |
| `prototype_balance()` | 提供描述性 balance | 指定 trial、EC、weights | 均值、raw difference、absolute SMD |

本批保留正常预测和权重的数值/RNG 顺序，补充跨来源重复 ID、credit 与 ESS 状态输入检查。
SMD 不决定 EC 排除、借用或招募。Source PS 是来源模型，不是 treatment PS 或 oracle。

## D4：目的、输入、输出、规则与实现

稿件 Section 5.3（`template.tex:695–750`）：初始 quota 均匀打乱；首次同时满足两臂
阈值时暂停，可以 overshoot；重排只针对剩余名额，旧分配不变。

| Function | 目的 | 输入 | 输出 |
|---|---|---|---|
| `design_initial_allocation()` | 生成内部初始队列 | M、CCplan、initial stream | 恰好 M 个 E 和 CCplan 个 CC 的均匀排列 |
| `design_checkpoint_index()` | 找首次 simultaneous trigger | E/CC labels、目标、kappa | 第一个位置或 NA（未达到） |
| `design_recruitment_state()` | 描述当前人数和配额 | 已分配 labels、目标、cap | counts、thresholds、checkpoint 和状态 |
| `design_next_assignment()` | 只消费一个内部 label | state、exact pending queue、reassessment_complete | 本次 assignment、更新 state/queue、暂停或完成状态 |
| `design_remaining_allocation()` | 重排剩余名额 | 首 checkpoint state、CCfinal、remaining stream | remaining E/CC、新队列、state_at_resume 与完成配额 |

这些函数不接收未来患者、不生成结局、不抽样除指定的两次 allocation draws 以外的随机数。
下一次 assignment 与内部未来队列分开；队列必须符合剩余配额。未完成 reassessment 不得
越过 checkpoint。内部队列属于程序状态，不能向真实招募人员暴露未来分配。
`design_remaining_allocation()` 预计算完成状态只核对配额，不代表患者已经入组。

## D5：目的、输入、输出、规则与实现

稿件 Section 5.3：accrued E+CC vs 全历史候选 refit → screening → outcome-blind review →
weights/ESS → CCfinal 确认及 U_lock=U_op → resume。CCfinal 不低于已经入组、初始承诺或所需人数，
并受 cap 约束；M、既有分配和 locked membership 不改变。

| Function | 目的 | 输入 | 输出 |
|---|---|---|---|
| `reassess_lock_topup()` | 独立执行 operational decision | 首 checkpoint accrued baselines、历史基线、CCplan、config、review record/provider | locked_ec、eligibility、operation、ESS/credit、CCfinal、remaining counts |
| `.resolve_operational_ec_review()` | 核对 reviewer 声明与范围 | screened baseline-only pool、显式记录/provider | validated declaration；不创建临床审查标准 |
| `implement_stage2()` | 保留旧 fixed-input 入口 | 既有候选基线、plan、config/streams | 使用 D4/D5 规则完成的旧结构；它是 baseline-consumption adapter |
| `prototype_ec_review()` | 保留旧 synthetic compatibility | synthetic screened pool | 仅为合成情景明确声明 harmonization 假设 |

新共用入口非空 pool 必须提供：eligible、reason、provenance、reviewed_ids、
review_stage='operational'、outcome_blind=TRUE。Provider 只接收 screened baseline columns。
旧 adapter 明确传 synthetic provider，不能把它解释为真实临床 review。
Review reject 保留筛选/锁定 IDs，但 eligibility FALSE、EC recruitment credit=0。
空池、数值不可用和 review reject 分别保存。Provider/软件异常不是统计 fallback。

## D6：目的、输入、输出、规则与实现

稿件 Section 6（`template.tex:795–942`）与 S3：final fit 使用完整 E+CC vs locked EC；
只重算权重/ESS，不重新选 EC、不重开招募。Stage 1 不进入 estimand/estimator。
Bootstrap 分层重抽 E/CC/EC，重复患者行保留，每次重估 source fit、weights、ESS 和 mixing。

| Function | 目的 | 输入 | 输出 |
|---|---|---|---|
| `mix_prototype_ate()` | 纯 hybrid risk-difference 公式 | E/CC/EC outcomes、weights、rho_min | means、ESS、mixing、ATE |
| `prototype_hybrid_estimate()` | 最终 refit 和加权 | Stage 2 trial、locked EC、config | fit、weights、ESS 和 estimate |
| `bootstrap_prototype_ate()` | 固定 branch 下重抽样 | 已锁数据、stream、B_boot | 每次 attempted estimate/indices、SE 或数值失败原因 |
| `resolve_prototype_final_review()` | 独立 final review 输入校验 | locked IDs、operational flag、final record | final eligibility 和 evidence/provenance |
| `analyze_stage2()` | 保留旧最终分析入口 | trial、locked EC、config/streams，可选 final_review | 旧数值结果，加 final-review metadata |
| `analyze_locked_stage2()` | strict design 入口 | trial、locked_ec、locked_ids、M、config/streams、必需 CCfinal、operational eligibility、final review | 同一分析内核结果，加完整人数/lock 核验 |

新 strict 入口要求 eligible nonempty EC 的独立 final record，stage='final'、outcome_blind=TRUE，
reviewed IDs 必须对应锁定成员。重复/缺失字段、错阶段、错人数或成员均在推断前 ordinary error。
旧入口无 record 时保留原 synthetic 假设，明确标为 evidence class C；不会伪装成 clinical review。

Explicit final reject 使用全部 randomized CC 的 CC-only 分析，不增加招募、不改变 lock。
任何 hybrid resample 按 retry 仍失败或 SE 无效时，整个分析转 CC-only 重做；不丢弃/补抽 resample，
不混用 branches。最终 CC-only inference 失败时，保留可算的 point estimate，phi2=0、CI/p=NA；
这不表示治疗无效。数据/程序错误停止，不转统计不拒绝。
alpha_star=.05 对应单侧检验及 nominal 90% two-sided CI。

C 类数据契约问题：当前最终分析仍要求非空 locked-EC outcome table 的 Y 有效，即使
operational/final review 已拒绝借用。Section 6 的“不计算 EC mean”没有明确放宽
outcome-table 输入要求，S3 又规定 invalid records 停止，因此本批不擅自改变 missing-data
处理。若以后允许“已排除 EC 只保留 IDs/provenance，无须提供 outcome”，需显式拆分
membership metadata 与真正使用的 outcome table，并另行修改和验证该输入契约。

## A/B/C 处理清单

| 类别 | 本批内容 |
|---|---|
| A：结构／接口整理 | 新 D1/D2 pure APIs、planning-map seal/query、working reference、DGP-free loader；提取 D4/D5，保留旧 adapter；新增 strict D6 wrapper；原统计概率/ATE/bootstrap 数学与随机流顺序保留 |
| B：明确实现缺口 | 原 synthetic prototype 未独立接收 final EC-usability review；现提供独立 operational/final record，错阶段/缺失新 strict 记录会停止；同时完善唯一 ID、配额、状态、credit 和版本绑定检查 |
| C：尚未完成或需外部定义 | 三个 config 类及 TrialRecord；真实临床 harmonization/review criteria 与其证据；完整 Stage 1 joint DGP、outer simulation、matching/planning-only comparisons、hybrid calibration/validation、working/oracle 与 runtime/stability pilot |

本批未确认旧 PoP、PreP、minimum-M、ATE 或 bootstrap 公式存在需改变正常数值的错误。
新接口的完整性约束不是新的统计选择规则。MD5 sealing 不是完整设计 eligibility 认证。

## 实际验证与运行入口

```sh
/opt/homebrew/bin/Rscript tests/run_design_tests.R
# 机器可读报告 + 同一历史seed回放；必须使用新目录
/opt/homebrew/bin/Rscript scripts/verify_design_batch2.R
```

`tests/run_design_tests.R` 在独立 R 进程中运行 9 个 finite suites，避免先前 DGP 加载掩盖
design loader 的依赖错误。覆盖 D1/D2、D4/D5、新旧 D6、Source PS、旧 integration 和两组 planning checks。

本轮 9 个 suites 均通过：loader/reference 5、D1/D2 62、D4/D5 62、data/source 24、
旧 EC 34、final analysis 40、integration 35，共 262 项计数检查；另有两组不计项数的
planning validation scripts 通过。同 seed 回归的 12 组精确比较全部通过。
Integration 中故意注入的程序错误会停止并保存临时 recovery snapshot；这是测试通过所需的
预期证据，不是一次真实 trial 的 unresolved decision。

本轮机器证据见
[`results/design_batch2/20261026T214820Z/verification.json`](../results/design_batch2/20261026T214820Z/verification.json)、
[`regression.json`](../results/design_batch2/20261026T214820Z/regression.json)、
[`test_output.txt`](../results/design_batch2/20261026T214820Z/test_output.txt)。

回归使用原 audit 的 config、命名随机流和 seed；比较基线/truth、全部预测 draws/IDs、
allocation/trigger、操作人数/ESS、锁定集合、结局、ATE/SE/CI/p/decision、weights、bootstrap/indices。
使用 `identical()`，不放宽数值容差。新增 review provenance/audit events 和计时不属于数值回归字段。
原始 audit/verification 文件逐项 MD5 保护；新的输出目录不能位于历史目录内部。

历史 audit 的旧 source hashes 继续描述当时的实现，不能用来校验本批代码；本批另存
`tested_source_checksums.csv`。新目录不是 `n_S=68` 正式试验结果。没有执行 `140:200`
完整 mapping、60 组阈值搜索、完整 Stage 1 trial、calibration、independent validation 或大规模 simulation。
