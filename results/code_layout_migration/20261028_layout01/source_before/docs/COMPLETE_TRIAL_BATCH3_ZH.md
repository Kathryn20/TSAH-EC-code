# 第三批：完整单条 trial simulation

实现依据：Overleaf 项目 `6a31e0df97c5bf29b22afaf8`，远端和本地 HEAD 在开始时均为
`386214537f8dac33967dbc7576053ab533f0e262`。使用 Sections 3–6、Section 7 的生成模型和
Supplement S2/S3 的完整路径及 fallback。没有修改稿件或旧 design 统计函数。

## 本批代码

| 文件 | 内容 |
|---|---|
| `R/simulation_data.R` | 固定场景 truth、独立随机流、joint Stage 1 X/Y、历史和 Stage 2 基线、最小 config adapter |
| `R/simulation_debug_rule.R` | 在观察 x 前，以真实 PreP 生成一张单候选 test-only mapping |
| `R/simulate_complete_trial.R` | `simulate_complete_trial()`：joint Stage 1 → gate → query M(x) → 现有 Stage 2 → trial-level record |
| `R/simulation_audit.R` | 全新目录中的 JSON/CSV/RDS、manifest；工程错误的同 seed 恢复现场 |
| `R/load_simulation.R` | 加载上述单条 simulation 及现有 design；没有批量 driver/calibration controller |
| `examples/single_complete_trial.R` | 预先规定 seed=20261026 的一条 H1 debug trial，保留实际路径 |
| `tests/test_simulation_data.R`、`tests/test_complete_trial.R`、`tests/test_simulation_audit.R` | 联合生成、四路径、隔离、回放、错误处理和保存检查 |
| `scripts/verify_complete_trial.R` | 有限 tests、主 trial 同样本回放、旧 n49/x30/M52 回归 |
| `scripts/restore_complete_trial_audit.R` | 从 GitHub 文本 transport 恢复原始 RDS bytes；不生成 trial 或读取执行 RDS |

本批没有实现第一批统一 config 类或正式 `TrialRecord` 类。使用明确的普通 design/scenario/run lists
和一个最小 trial-level record；只有 M>0 后才构造 Stage 2 compatibility config，覆盖旧 defaults。

## 主 debug 输入与范围

- 稳定基线 reference H1：trial control risk=.45、experimental risk=.60；n_H=230、lambda=.50。
- Stage 1：n_S=68、r_L=28、r_U=45。x 从实际生成的 Y 相加，未固定为稿件 fixed-input 的 x=41。
- E planning prior Beta(1,1)、C planning prior Beta(9,11)；eta=.93、theta_U=.35、theta_L=.10。
- **仅候选 m=140**。这是正式 140:200 grid 的一个 test-only 子网格，不是完整搜索或选中规则。
- mapping 覆盖全部 x=29:44，逐条用真实 PreP 构建。此子网格中 x=29:32 为 M=0，x=33:44 为 M=140。
  例如完整正式 grid 可以在 x=32 选择更大的 M；本例没有搜索它，不能混同两套 mapping。
- kappa=.50、rho_min=.10、cap=M、alpha_star=.05；B=50、B_boot=100 仅用于 debug。
- seed=20261026 在生成 Stage 1 前已规定，没有筛 seed、丢弃早停或重抽到 continuation。

Planning mapping 的冻结只锁定结构、配置和完整性；`not_calibrated`、`admissible=NA` 保留。
不能将上述子网格、阈值对或单条结果称为最终 M_star 或已合格设计。

## 实际单条结果

| 项目 | 实际结果 |
|---|---:|
| Stage 1 n_S / x | 68 / 44 |
| 实际 gate | continuation |
| 由 mapping 查询的 M | 140 |
| Planning ESS | 90.36363737 |
| 初始 CC 目标 | 50 |
| Operational ESS | 78.05001844 |
| 最终 E / CC | 140 / 62 |
| 锁定 unique EC | 106 |
| 新增招募总数 | 68+140+62=270 |
| Final EC ESS | 99.16536541 |
| ATE / bootstrap SE | .09450264 / .05649800 |
| nominal 90% CI | [.00157170, .18743357] |
| Stage 2 one-sided p | .04719590 |
| phi2 / phi_pos | 1 / 1 |
| analysis status | hybrid |

这些是同一条随机数据的结果。真实 ATE=.15，不代表本条估计或 interval 必须等于真值；
phi_pos=1 不建立 power、coverage、Type I error 或设计 admissibility。

实际 record：[`record.json`](../results/complete_trial_debug/seed_20261026/record.json)。
患者、预测、随机化、review、weights 和 bootstrap 记录位于
[`seed_20261026`](../results/complete_trial_debug/seed_20261026/)。

## 四条路径的记录契约

| 路径 | M | phi2 | phi_pos | 新增招募 |
|---|---|---|---|---|
| Stage 1 futility | NA，未查询 | NA | 0 | n_S |
| Stage 1 early positive | NA，未查询 | NA | 1 | n_S |
| continuation 且 M=0 | 0 | NA | 0 | n_S |
| 完成 Stage 2 | 实际查询值 | 已知 0/1 | phi2 | n_S+M+CCfinal |

未运行的 ESS/inference 保持 NA/not_run，实际 Stage 2 招募为 0；历史患者与未用候选基线不计入新增人数。
每条 trial 的 phi_pos 只组合其互斥路径一次，不另加解析 Stage 1 tail probability。
罕见路径 tests 使用显式 test_mode fixtures，record 标为非随机 trial；主例 test_mode=FALSE。

## 数据、随机数与 outcome blindness

Stage 1 先生成六个 X，再按同一行 X 的 logistic risk 生成 Bernoulli Y，x=sum(Y)。
beta0/betaT 在场景级通过参考 F_trial 的确定性积分/求根确定，不对本条样本强行调到 .45/.60。
同一批实际 Stage 1 X 被传给 planning，Y 和 response_probability 不传入 planner。

新 `make_complete_trial_streams()` 保留旧十个命名 streams 的名称、顺序及状态，另加第十一条
stage1_outcomes。旧 factory 和历史 fixed-input 入口未改。调整 bootstrap 次数不改变 upstream 数据、lock 或招募。

Stage 2 adapter 只消费基线，source PS/review 仅见允许的数据。两来源 Stage 2/control outcomes 在
lock 和完成招募之后生成，Stage 1 不进入 final Source PS、ATE 或 bootstrap strata。
Synthetic operational/final review 明确记录共享 conditional outcome model/harmonization 假设，
不假定真实历史数据库已经完成临床 review。

同 M、同 seed 的逐组件生成可复现；不同 M 下当前向量化候选生成不保证逐患者 covariate 前缀一致。
将来做跨候选/跨方法 matched common-sequence 比较时，需要统一候选 capacity。本批没有进行这种比较。

## 实际验证

三组局部 tests 共 **162 项通过**：data 77、complete-trial 52、audit 33。
涵盖 conditional Bernoulli 重算、固定 truth、旧十流一致、四路径、未运行状态、配置/版本绑定、
实际 Stage 1 X 复用、Stage 1 排除、lock、fallback、同 seed、程序错误恢复和 audit 哈希。
非法原始 phi2（如 1.5、字符、NA）必须报工程错误，不能截断成合法 binary decision。

主 trial 的同 seed scientific objects、gate、lookup、完整 record 精确一致；
历史 n_S=49、x=30、M=52 的科学对象、config 和原十流精确一致。
旧 audit/verification 与本次主 packet 的 MD5 在验证前后保持不变。
机器报告：[`verification.json`](../results/complete_trial_verification/20261026T223502Z/verification.json)、
[`regression.json`](../results/complete_trial_verification/20261026T223502Z/regression.json)、
[`test_output.txt`](../results/complete_trial_verification/20261026T223502Z/test_output.txt)。

独立检查主 packet：38 个 artifact 的 bytes/MD5 匹配；lock 事件为125，outcome generation 为130。
Final Source PS 使用202名随机化患者和106名locked EC；100个bootstrap draws只引用相应最终strata。

## 运行与 GitHub 的 RDS transport

从项目根目录运行；已存在的 audit 目录不能覆盖：

```sh
/opt/homebrew/bin/Rscript scripts/install_prototype_dependencies.R
/opt/homebrew/bin/Rscript examples/single_complete_trial.R results/complete_trial_debug/new_single_trial
```

GitHub 上所有 JSON/CSV 可直接审阅，两个二进制 RDS 通过
`results/complete_trial_delivery/seed_20261026/` 的 base64 副本传输。
恢复及核验已保存的主例和历史 regression snapshot：

```sh
/opt/homebrew/bin/Rscript scripts/restore_audit_rds.R
/opt/homebrew/bin/Rscript scripts/restore_complete_trial_audit.R
/opt/homebrew/bin/Rscript scripts/verify_complete_trial.R
```

Restore 不生成新 trial，不覆盖已有不同内容；两个 RDS 恢复后的 bytes 与原文件一致，已做 smoke check。
`target_rule.rds` 不是 calibration certificate。审阅用 JSON 是完整 RDS 的投影，未执行阶段由 stage_status 明确标记。

本批未增加批量 R-loop、方法比较、敏感性分析、完整阈值/grid 搜索、hybrid calibration 或 independent validation。
工程错误停止、另存同 seed 上下文并抛出原始错误，不输出伪 phi2/phi_pos=0。
真实临床 review 标准、已排除 EC 的 outcome 数据契约、正式预算与 working/oracle/runtime pilot 仍为后续事项。
