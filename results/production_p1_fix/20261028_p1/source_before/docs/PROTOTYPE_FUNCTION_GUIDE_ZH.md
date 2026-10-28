# 单条 fixed-input prototype：function 审查指南

本例只执行 `n_S=49, x=30, M=52` 的一条合成 Stage 2 路径。它不是完整 two-stage calibration，也不是给定 x 后的条件 q_j 估计。Stage 1 基线按 trial 分布生成，x 单独给定；不制造“前 30 人响应”的伪 Stage 1 数据。

## 执行顺序

`prototype_config()` → `generate_prototype_data()` → `plan_ec_information()` → `implement_stage2()` → `draw_prototype_outcomes()` → `analyze_stage2()` → `write_replicate_audit()`。

`run_fixed_input_replicate()` 串联上述流程。固定的是调试输入与实施规则，输出的人数、锁定集合、权重和估计来自这条模拟数据，不能预先指定 EC 比例。

## 1. 配置、随机数与审计

| Function | 目的 | 输入 | 输出 |
|---|---|---|---|
| `prototype_config()` | 显式构造调试配置 | scenario、n_S、x、M、历史池/overlap、checkpoint、最低 CC 比例、B/B_boot、seed | 已验证的配置 list，包含稿件 commit 和“未校准”状态 |
| `validate_prototype_config()` / `prototype_count()` | 在随机生成前拒绝无效配置 | 配置或计数 | 合法则通过；非法则 ordinary error |
| `make_prototype_streams()` | 为各部分分配独立随机数流 | 一个 seed | 10 个具名 L'Ecuyer-CMRG 状态 |
| `with_prototype_rng()` / `prototype_check_rng_caller()` | 在指定流内执行并恢复调用方 RNG | 完整 stream 与表达式 | 表达式结果；恢复 RNG kind/seed |
| `new_prototype_audit()` / `audit_event()` | 按实际执行顺序记录证据 | 配置；stage/event/details | 带递增 event_id 的事件列表 |
| `stop_prototype_numerical()` | 标记可按方案处理的统计数值失败 | stage、reason | `tsah_numerical_failure` 条件 |
| `prototype_fault()` | 有控制地测试失败路径 | 显式 test-only flags | 是否注入该失败；不作为真实设计参数 |

RNG 使用 Inversion 正态生成器和 Rejection sampling；Box-Muller 有不能从 `.Random.seed` 恢复的隐藏缓存，因此在任何修改前拒绝该调用方模式。fractional/非 L'Ecuyer stream 也会被拒绝。改变 bootstrap 次数不得改变已生成基线、随机化或 EC lock。

## 2. 数据与 truth

| Function | 目的 | 输入 | 输出 |
|---|---|---|---|
| `prototype_trial_marginal_risk()` | 确定性计算边际风险 | 截距、六个 beta_X | 枚举 8 个 binary 组合并积分连续正态部分的风险 |
| `calibrate_prototype_truth()` | 使真实 trial 风险匹配 H0/H1 | 配置、p0/p1、beta_X | beta0、betaT、达到的风险及真实 ATE |
| `generate_prototype_data()` | 生成 baseline-only 数据 | 配置、具名流 | Stage 1、历史池、2M 名候选基线与 truth |
| `draw_prototype_outcomes()` | 在 lock 和入组完成后才生成结局 | 完成的 implementation、历史基线、truth、结局流 | Trial 与历史结局数据 |
| `validate_prototype_baselines()` | 验证 ID、列名、有限值和 binary covariates | baseline frame | 合法则通过；非法则停止 |

沿用稿件六协变量分布、历史混合分布和 beta_X。历史结局与 CC 使用同一条件结局模型，其未经调整的边际风险可以因基线分布不同而不同。数值积分用于生成模型的 truth，不是 Monte Carlo 试验。

## 3. Source PS 与权重

| Function | 目的 | 输入 | 输出 |
|---|---|---|---|
| `fit_prototype_source()` | 按固定规则拟合 source membership | Trial proxy 与历史 baselines、全部六个 covariates | MLE 或一次 Firth retry 后的 fit；否则 numerical condition |
| `prototype_source_scores()` | 在同一参数化下计算分数 | Fit、new baseline rows | 每行 logit 和 source probability |
| `source_odds_weights()` | 计算截尾 source-odds 权重及 ESS | Fit、选中的 EC rows | Raw/truncated weights、ESS、分数、ID 和截尾界限 |
| `prototype_balance()` | 提供描述性 balance | Trial、EC、weights | 各变量均值、raw difference、absolute SMD |

普通 logit 先执行，再显式检测 complete/quasicomplete separation。失败后使用 `brglm2::brglmFit(type="AS_mean")` 做一次 Firth mean-bias-reduction retry。内部标准化保留全部六个变量，记录中心与尺度，不删除变量或裁剪概率。失败判据包括未收敛、rank 不足、非有限系数或 0/1 分数。数据、依赖和未知程序错误不转成统计 fallback。

bootstrap 重复抽中的 EC 行在模型和权重中保留为重复观测，不按 patient ID 去重。唯一 ID 检查用于建立原始 EC pool。

## 4. EC forecast 与 Stage 2 实施

| Function | 目的 | 输入 | 输出 |
|---|---|---|---|
| `prototype_support_radius()` | 计算 0.2×pooled within-group SD | 当前 trial proxy 与历史 logit scores | 固定 support radius |
| `prototype_support_indices()` | 同时使用范围与距离条件筛选 | Reference scores、历史 scores、radius | 历史行索引，可超过 M |
| `prototype_summarize_ess()` | 汇总全部预测 draws | 完整 B 行 ESS 表 | 固定 quantile；不可用值不能删除 |
| `prototype_cc_requirement()` | 将 EC credit 转成 CC 需求 | M、rho_min、credit | max(ceil(rho_min M),ceil(M-credit)) |
| `plan_ec_information()` | 形成第一个 checkpoint 的初始计划 | Stage 1/历史 baselines、M、prediction stream | Planning ESS、CCplan、全部 draws/IDs、fit/status/reason |
| `prototype_ec_review()` | 在信用计入前记录 outcome-blind usability | Screened IDs、合成数据来源假设 | Eligible flag 和 reason |
| `implement_stage2()` | 执行单次完整招募路径 | Candidate baselines、初始计划、配置、allocation streams | Trial baselines/arms、锁定 EC、operational ESS、CCfinal、全部分配记录 |

每个 predictive draw 共用一组 mu/sigma²，再生成 M 个 reference scores。空池 ESS=0 进入中位数；不可用 draw 保留 NA/status，不冒充空池。任何所需预测值不可用时，初始 CC=M、EC credit=0、ESS unavailable。

首次同时满足 E/CC 各自阈值时暂停，记录 overshoot。使用已入组 E+CC 合并基线 refit Source PS，然后 screening，再 review，再确定 CC 和 lock。新的分配只针对剩余名额；旧分配、初始 CC 承诺和 M 不降低。

Review 拒绝时仍保存 screened/locked IDs，另用 eligibility flag 禁止借用。Operational 数值失败锁出 EC、CC top-up 至 M。合成数据的 provenance/harmonization 由 DGP 假设满足；这不是可直接用于真实历史数据库的临床审查系统。所有未来分配仅供内部审计，真实招募人员不能看到。

## 5. Final ATE 与 fallback

| Function | 目的 | 输入 | 输出 |
|---|---|---|---|
| `mix_prototype_ate()` | 计算纯 ESS-based hybrid 公式 | E/CC/EC binary outcomes、EC weights、rho_min | Response means、ESS、mixing shares、ATE |
| `prototype_hybrid_estimate()` | 在固定 EC 成员上完成最终 refit/weighting | 完成的 Trial、locked EC、配置 | Fit、weights、纯公式结果 |
| `bootstrap_prototype_ate()` | 在固定 analysis branch 中重抽样 | 完成数据、bootstrap stream、B_boot | 每个已尝试 draw、所有 indices、SE 或失败原因 |
| `analyze_stage2()` | 执行最终检验与 whole-analysis recovery | 完成结局、locked EC、eligible flag、固定规则 | ATE/SE/CI/p/phi2、branch/status、weights、bootstrap evidence |

Hybrid bootstrap 每次分别重抽 E、CC、EC，重新拟合 Source PS 并计算权重、ESS 和 mixing。一条 hybrid resample 失败或 hybrid SE 无效，就完整转为 CC-only，重新计算 point estimate 和整套 CC bootstrap；不删除/补抽失败 resample，不在 resample 内切换分支。

最终 CC-only 也失败时，`phi2=0`、`analysis_status=no_valid_inference`、CI/p=NA。这是确定性的“无 positive decision”，不是有效检验支持无治疗效应。CC-only 的最终 ESS 不计算，记录 NA 和 `not_used_cc_only`；Planning/operational 真正空池的 ESS=0 仍单独保留。

## 6. 总控与交付

| Function | 目的 | 输入 | 输出 |
|---|---|---|---|
| `run_fixed_input_replicate()` | 按约定顺序串联一条路径 | Config、seed；测试时可显式 fault injection | 所有阶段对象、审计事件和计时 |
| `prototype_replicate_summary()` | 提取审查所需摘要 | 完成的 result | 输入、人数、ESS、估计、状态、计时与解释边界 |
| `write_replicate_audit()` | 保存完整可重放记录 | Result、输出目录 | JSON/CSV/RDS/session/source hashes |

程序错误停止，保存同 seed 的 recovery snapshot，并重新抛出错误；不会输出伪 phi2=0。完成的 result 必须有明确 phi2。运行记录见 `results/fixed_input_prototype/seed_20261026/`。

测试入口：`/opt/homebrew/bin/Rscript tests/run_prototype_tests.R`。旧 planning tests 单独保留。尚未做 working-versus-oracle pilot、预算稳定性实验、完整两阶段校准或独立验证；当前工作网格的不可行性未被此单条例子解决。
