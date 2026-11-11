# 参数、对象与输出速查

> **历史参数说明。** 以下内容对应早期批次及其来源版本，保留原数值。现行参数与输出请查 [用户入口](../../user/README.md)和 [Aim 2 英文 user manual](AIM2_PACKAGE_USER_MANUAL_EN.md)。

本册配合 `RUN_GUIDE_ZH.md` 使用。内容为当前代码的静态说明；不执行任何 R。

## 1. 参数放在哪一层

| 层次 | 主要输入 | 要解决的问题 | 不应混入的内容 |
|---|---|---|---|
| Planning rule | nS、rL/rU、E/C priors、eta、thetaL/thetaU、M grid | 给每个continuation x建立M(x) | 真正观察到的Stage2 outcomes或最终ATE |
| Design specification | kappa、rho_min、xi、alpha_star、CC cap、Source PS／screening／analysis规则 | 同一M下怎样实施并分析 | 为得到更好结果临时换规则 |
| Scenario／DGP | p0/p1、H0/H1、nH、lambda、covariate分布、betaX、truth | 生成什么真实世界 | 用真值oracle替代working分析而不标明 |
| Run／numeric plan | R、B、Bboot、seed／组件流、目录、resume、来源 | 怎么计算、计算多少、如何恢复 | 把数值预算当样本量或治疗效应 |

当前多用普通R list、data.frame和少量S3对象；不是一个已经封装好全部
Config／TrialRecord类的R package。不能仅凭概念名字假设字段或方法存在。

## 2. 关键符号

| 符号／代码字段 | 当前解释 | 当前参考值／位置 |
|---|---|---|
| `n_S`／record `n_s` | Stage1新招募人数 | 当前稿件68；历史fixed-input默认49 |
| `x` | Stage1实验组responders；fixed-input中单独给定，完整trial中从联合X/Y求和 | 当前illustration41；不是所有trial都固定41 |
| `r_L`,`r_U` | x≤rL futility，x≥rU early positive，中间continuation | 当前28、45 |
| `experimental_prior` | 实验组Beta shape(a,b)，Stage1后更新(a+x,b+nS−x) | 当前(1,1) |
| `control_prior` | planning参考对照Beta shape；不是两个response rates | 当前(9,11)，mean=.45，strength k=20 |
| `eta` | 对未来数据计算PoP是否达到eta | 当前搜索.90–.99，不是alpha_star |
| `theta_U` | PreP门槛，决定grid内最小M | 当前搜索.35–.60 by.05 |
| `theta_L` | 无可行M时区分预测futility与grid内不可行 | .10 |
| `M` | Stage2实验组目标人数，也用于规划reference的两臂大小 | 当前候选140:200；不是整个trial总人数 |
| `n_cc_plan` | EC planning得到的初始实际CC目标 | 依赖预测信息量，不固定等于M |
| `n_cc_final` | checkpoint/reassessment后保留初始承诺并top-up的CC目标 | 受cap=M约束 |
| `n_H`／`nH` | 可用历史池人数 | 230；不是实际新招募 |
| `lambda` | 历史联合混合分布中的trial-like component比例 | .5；不是EC人数配额或mixing weight |
| `kappa` | 首次同时达到E、CC两臂阈值的checkpoint比例 | .5；并非简单总入组数过半 |
| `rho_min` | CC招募最低比例及最终mixing中的CC保留约束 | .1；作用位置见源码，不可只改其中一处 |
| `xi` | predictive ESS分位数的概率 | .5，中位数；不是最终mixing权重 |
| `alpha_star` | Stage2单侧comparative ATE检验nominal level | .05；不是p0，也不是PreP门槛 |
| `p0`,`p1` | 参考情景的实验组／对照响应率设定 | .45、.60；H0两组.45，H1 E=.60,C=.45 |
| `R` | 每候选每情景请求的完整trial次数 | 正式calibration2000 |
| `B` | 一次EC planning的未来score cohort draws数 | 正式冻结1000 |
| `B_boot` | 一次最终分析的bootstrap预算 | 正式冻结1000；fallback可能额外运行完整CC分支 |

实际新招募为 Stage1停止／M0时nS，进入Stage2并完成招募后为
`nS + M + n_cc_final`。历史患者与EC ESS不加入这个人数。

## 3. 三种不同的“成功概率”

1. **PoP**：给定未来实验／对照responder counts后的后验superiority概率。
2. **PreP**：在planning Beta–Binomial预测中，PoP达到eta的概率。
   它产生候选M，不执行EC招募或hybrid ATE分析。
3. **pi0+／pi1+**：完整program在H0/H1下出现任一positive decision的概率。
   包含Stage1 early positive以及continuation后Stage2 comparative positive。

`pi_tilde_0/1` 只是Binomial reference近似实验的精确枚举值。
正式hybrid calibration用完整trial records估计pi0+/pi1+并计算MC bounds。
当前条件为U0≤.05和L1≥.80，不是只看点估计。

`evaluate_target_map()` 接受外部提供的q0/q1表做路径加权；它不自动产生q，
也不代替正式producer／adapter的完整性、MC不确定性与来源核验。
其历史`admissible`字段必须结合`qualification`理解，不能直接充当正式资格。

## 4. EC信息量有三个时间点

| 对象 | 数据 | 怎么使用 |
|---|---|---|
| Planning ESS | Stage1／历史基线、预测future scores | 转换为初始CC目标；prediction只能用基线 |
| Operational ESS | checkpoint已入组E+CC基线与筛选／review结果 | 确定lock及必要top-up |
| Final ESS | 完整Stage2 E/CC及锁定、eligible EC的最终PS／weights | 最终mixing与ATE |

这三者不要求相等。锁定之后不再改变成员，不意味着最终PS参数或最终权重
不能更新。`locked IDs`和`EC eligibility`必须分别读。

当前CC初始需求公式为
`max(ceiling(rho_min*M), ceiling(M - ec_credit))`。
空池可以ESS=0；unavailable ESS保留NA／原因，recruitment credit另记0并按既定
fallback处理，不能把两种状态合并。

## 5. 常用返回对象与文件

| 入口／artifact | 主要内容 | 优先读哪里 |
|---|---|---|
| `select_target_size()` | `M,status,grid,config,calibration_status` | M及status，再读完整grid |
| `build_design_target_map()` | mapping、每x的path_results、config | 全部continuation行，不只选定x |
| `freeze_target_map()` | 完整mapping、traces、rule/source/integrity | calibration_status仍为not_calibrated；qualification说明只完成结构／完整性检查 |
| `query_target_size()` | M、PreP_at_M、stage2_should_start、状态／来源 | 是否continuation、M是否>0 |
| `run_fixed_input_replicate()` | config、streams、data、plan、implementation、outcomes、analysis、audit、timings | run_status与analysis分支 |
| `simulate_complete_trial()` | design/scenario/run、data、gate、target、plan、implementation、outcomes、analysis、record、audit | `record$path`、`phi_pos`及是否启动Stage2 |
| complete-trial `record.json/csv` | 一条trial的扁平摘要 | path、x、M、n_new、phi2、phi_pos、状态 |
| complete-trial `replicate.rds` | 完整R对象 | 需要检查中间对象或重建时 |
| batch `batch_spec.rds` | 原task plan与source／预算／随机安排 | 与checkpoint绑定 |
| batch `checkpoint.rds` | task状态、records、timings、runtime | 请求、完成、失败、未开始是否齐全 |
| batch `trial_records.csv` | 所有请求trial记录，含非成功路径 | 不删除early stop／M0／失败 |
| batch `trials/*.rds` | compact单任务checkpoint | 不保证每条都有所有原始draw |
| batch `representative_audits/` | 预先指定代表任务的完整audit | 与全部compact records合看 |
| calibration `calibration_evidence.rds` | 完整搜索、records、重算指标与selection证据 | 不能只看selected标签 |
| calibration `selection.json`,`ranking.csv` | winner或真正null、完整选择顺序 | 区分formal／debug和完整性 |
| 正式validation `validation_plan.rds` | 冻结bundle、独立R／seed／流与预算绑定 | 必须来自有效正式winner |
| 正式validation classification | passing/failing/inconclusive/incomplete_execution | 不继续择规则或追加R |
| Batch12 `manifest.rds/json` | 冻结预算、shortlist、来源、readiness、未消费reservation | 不是calibration evidence或winner |

Debug fixture也会保存同名plan和classification文件，分类使用
`debug_classification`，`formal_validation_status`保持`not_validated`。
不能仅凭文件名或passing分类认定完成正式验证。

原始RDS可保留fit等R对象；CSV／JSON用于阅读。读取artifact不应调用runner。
某些早期通用JSON sanitizer把R NULL呈现成描述对象，须结合RDS与字段语义；
当前Batch12专用JSON writer已单独保证winner为真正JSON null，未改写历史文件。

## 6. 参数变更与resume

探索性单次planning可以显式给新的输入，但输出需另存并说明用途。
正式冻结任务的grid、priors、分析规则、B/Bboot、来源不能在resume中偷偷更换。
R、seed、输出目录和续跑信息属于运行计划，改变后也不能当同一原任务恢复。
新的独立simulation需要新的预登记任务与不重用流；改目录不构成独立性。

当前统计主方法为working Source PS + Normal，BB为敏感性，empirical为基准。
oracle population ratio只用于隔离诊断／planning provider；未接入locked-EC
final estimator。true-X是DGP-informed benchmark，不是正式预测默认。
