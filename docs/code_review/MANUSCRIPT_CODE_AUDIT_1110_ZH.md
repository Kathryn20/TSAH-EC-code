# 1110 稿件—核心设计—Aim 2 代码核对

本轮依据为用户提供的 1110 PDF，以及实时读取的 Overleaf commit `3d0b1ae7003dbf4a1f31d1f49696b991903c23bb`。审查开始时 GitHub main 为 `4b60bb0`。本地稿件 checkout 有未提交内容；本轮采用远端提交的独立只读副本核对，没有覆盖本地稿件。

结论：主统计方法基本对应，但存在正式入口版本、区间、完整搜索校验和结果资格标识等实质问题。明确问题已按稿件修正；本轮没有产生新的合格规则、正式 M 或正式 Table 8。对齐源代码不等于完成校准或独立验证。

范围包括 design、完整两阶段 DGP/执行、重复/续跑、calibration、handoff、validation 和 Table 8。函数清单覆盖 **43 个文件、237 个顶层定义**，不重复计算局部闭包。基础设施检查另索引了当前 R 目录的 279 个函数。共享 Stage 2 方法包含 Matching/Planning-only；Aim 1 专用批处理、所有 S5 敏感性和新包安装不在本轮完成范围。

## 1. 参数与输入

当前主规格如下；完整逐项表见 [parameter_alignment.csv](../../results/manuscript_code_audit/20261110_aim2_1110/parameter_alignment.csv)。

| 项目 | 当前规格 | 输入边界 |
|---|---|---|
| Stage 1 | nS=70；x<=20 futility，x>=50 early positive，21:49 continuation | exact 单臂定样本量检验的拒绝值 39 不用作 interim gate |
| Historical | nH=300；primary lambda=.50 | lambda 是混合分布比例，不是保留 EC 比例 |
| Reference | H0=.45/.45；H1=.60/.45 | DGP 真值与 planning prior 分开 |
| Priors | E Beta(1,1)；C Beta(4.5,5.5) | C 均值 .45、concentration10 |
| 搜索 | M=101:200；eta=.90:.99；thetaU=.50/.60/.70/.80 | 40 对；不临时扩大 grid，不搜索 thetaL |
| 初筛 | reference pi0<=.10、pi1>=.80 | reference quantities；不是 hybrid operating characteristics |
| Hybrid | U0<=.05、L1>=.80；最多3张 shortlist | 比较整张 M(x)，不是事后逐个提高某个 x 的 M |
| 正式预算 | Calibration R2000/情景；Validation R5000/情景；B=Bboot1000 | local_debug 的默认小预算是工程检查，必须分开标识 |
| 下游 | working Source PS+Normal；kappa=.50；rho_min=.10；xi=.50；CC cap=M | 固定 M，EC 信息决定 CC 招募 |
| 最终区间 | ATE ± z_(1-alpha_star) SE；alpha_star=.05 时90% | 与单侧 .05 decision 使用同一临界值 |

`design_reference_parameters()` 现在给出当前规格。旧 n68/nH230 只通过显式 `legacy_20261026` compatibility profile 使用，并绑定旧稿件来源；新本地正式任务只接受当前 profile。`prepare_simulation_scenario()` 的历史池默认值也对齐为300。需要旧池规模的兼容工具显式传230，保留旧任务的原数值语义。

## 2. 方法与调用链

| 层 | 主要函数 | 稿件对应与核对结果 |
|---|---|---|
| Stage 1 | `prepare_simulation_scenario()`、`generate_stage1_cohort()`、`stage1_gate()` | 7.1.2/3：固定场景系数，联合生成真实 X/Y，x=sum(Y)，两条流；不伪造固定 x |
| Target planning | `posterior_superiority()`、`predictive_probability()`、`select_target_size()` | 4.1/S1：Stage 1 更新 E posterior，独立 C prior，Beta–Binomial 双重求和，PreP>=thetaU 选最小 grid M |
| 完整映射 | `build_design_target_map()`、`freeze_target_map()`、`query_target_size()` | 4.2：保留所有 continuation 和 M=0，完整性锁与 calibrated 资格分开 |
| 候选与 reference | `prepare_calibration_candidates()`、`.prepare_calibration_candidates_cached()`、`screen_calibration_mappings()` | S2：完整向量去重，保留aliases；Wald reference 精确枚举；相同完整排序规则 |
| EC planning | `plan_ec_information()` | 5/S3：只用实际 Stage1/history baselines；每个 Normal cohort 共享一个(mu,sigma²)，pooled radius 固定，weights/ESS/xi/CC target 对应 |
| 实施 | `implement_stage2()`、`design_checkpoint_index()`、`reassess_lock_topup()` | 5.3：首次 simultaneous checkpoint，使用 accrued E+CC；outcome-blind review、operational ESS、锁定、单向 capped top-up |
| Final | `analyze_locked_stage2()` | 6/S3.1：只用 Stage2 E/CC+锁定EC，最终Source PS重拟合、权重/ESS/mixing/ATE，保留重复bootstrap行，整套CC-only fallback |
| 完整 trial | `simulate_complete_trial()`、`simulate_production_trial()` | 3–6/7.3：gate→M(x)→EC→招募/锁定→结局→ATE；Stage1 Y 不进入 planner 或 final ATE |
| 重复与汇总 | `run_trial_batch()`、`summarize_trial_records()` | S2/S3.1：全部 requested rows 做分母；未知决定保守处理；失败入组不当完成入组；同任务续跑跳过完成 checkpoint |
| 校准与冻结 | `prepare_hybrid_calibration()`、`make_calibration_evidence()`、`adapt_calibration_evidence()`、`freeze_calibration_winner()` | S2：按实际完整记录复算 CP/enrollment/ranking；无候选、无合格候选、不完整执行分开；不接受手工 winner |
| 独立验证 | `prepare_aim2_validation()`、`make_independent_validation_plan()`、`.assess_independent_validation()` | S2：先核验真实证据和冻结规则，再产生新流/新数据；不重选规则；无 winner 于 RNG/DGP 前停止 |
| Table8 | `export_table8()` | 7.3：保留两条 positive contribution、pi+/MCSE、RCT 招募差异和未决比例；再次核对联合分类 |

逐函数位置、输入和相邻目的/输出注释在 [function_inventory.csv](../../results/manuscript_code_audit/20261110_aim2_1110/function_inventory.csv)。静态调用扫描的7个未立即绑定名称均属于显式 debug/fixture loader；加载对应定义后全部可解析，不是正式引擎缺函数。

## 3. 已修正的明确问题

| 问题 | 修正 | 验证 |
|---|---|---|
| 默认 n70 已更新，正式资格仍只接受 n68/nH230 | 按明确稿件 commit 解析 current/legacy；当前正式输入、H0/H1对象身份、风险和下游设置严格检查 | 42项纯 profile 检查 |
| 新用户正式分支 source inventory 不足 | 正式分支使用完整 production scope；debug 分支维持自己的依赖；正式分支不加载 development controller | 用户入口与 source coverage 检查 |
| 本地主CI固定95%，与PDF90%冲突 | 使用1-2alpha的主CI，保留旧读取器所需ci90 aliases；不改ATE/SE/p/phi2 | 12项解析检查与41项final-analysis组件检查 |
| 只检查 pair 数目，不能发现重复/缺失参数对的重新盖章 | 精确核对完整Cartesian grid、pair ID/order、alias和trace配置 | 新12项及既有46项candidate检查 |
| 正式 summary/status 固定写test_only或not_performed | 从真实batch/record资格取值；描述性validation汇总为pending_assessment，最终分类仍由原controller决定 | 26项元数据、53项summary检查 |
| 空 shortlist 被重标为 no_admissible_design | 保留 no_candidate_advanced，winner为真实NULL | 用户入口和纯selection检查 |
| 用户/producer执行数量遗漏 failed 记录 | 正式计数保留completed+failed；不把软件失败转为phi2=0 | 原分类/错误停止机制保留 |
| Table8只核对ID/counts，未复算传入分类 | 独立复算CP/joint class；拒绝伪改passing/failing；debug仍not_performed | 历史10条及合成分类回归 |
| 当前入口依赖旧installed-package脚本取得缓存函数 | 将实际使用的exact-cache helper归到R/calibration；主调用链不再导入旧runner | 极小grid逐值对照原PreP公式 |
| 每条trial/record重复序列化整套reservoir求同一hash | 已验证immutable context每次run/每candidate只算一次；每条仍核对相同原hash | 11项纯缓存等价/防改动/续跑/RNG检查 |

此次新增的 `mode="formal_calibration"` 使用同一用户接口，但必须显式提供完整当前规格与 R2000/B1000/Bboot1000。`prepare` 只做映射/reference/计划；`run` 才进入正式 producer。独立 Validation 保持单独入口。新增能力的成功路由使用私有 unit doubles 测试，不能算正式 calibration/validation 结果。

## 4. 精简与历史边界

当前读者从 `user/aim2_calibration.R` 和 `user/aim2_validation.R` 开始。主手册只用当前40-pair参数，不再给旧155:162或旧n68输入示例；原工程用例留在development/history/results，不放入新包核心scope。

删除了未被调用的 `prototype_ec_review()`。D5继续要求显式outcome-blind review，没有用删函数改变review标准。旧user wrapper、floor scan有真实兼容依赖，因此保留路径并标为历史，不强行删除或将旧155结果改写为当前结果。旧文档加历史说明，当前导航只指向当前手册。

原source-responsibility测试曾把20261106“仅移动文件、AST必须完全不变”的一次性要求套到所有后续方法修正；这与本轮合法CI/profile修改冲突。旧测试原文保留在本轮before快照，原refactor审计不变。当前测试核对唯一函数、职责、完整imports、无加载副作用和三个当前入口，统计方法另由本轮针对性测试核对。

开始审查时本地与GitHub有9个实现/入口差异。本轮采用其中与Aim2的CI level传播相关的已核对字段；其余5个Aim1专用既有本地适配不擅自覆盖或合并，名单保留在审计中。实际经过验证的M(42)仍待真实Aim2校准和独立验证；本轮不把历史M155或旧server winner当作当前主M，也未实现新的Aim1正式handoff/全部敏感性。

## 5. 检查范围与实际执行

通过的局部检查覆盖参数、公式、gate/M0、招募/锁定/eligibility、Firth retry、whole-analysis fallback、软件错误停止、metadata、MC分类、saved-record导出及imports。成分测试会生成有限测试数据、拟合模型并执行局部prediction/bootstrap；它们不构成完整随机trial、calibration set或validation set。私有dispatcher测试使用清楚标记的合成记录。

- 新的完整随机trial：0。
- 正式calibration/validation：均0。
- 当前40-pair完整搜索：未执行。
- R package：未重建、未安装；server任务和部署未修改。
- 历史10条Table8导出仍是19.2/85.0、联合分类not_performed。
- 既有local Calibration/Validation的496个audit文件哈希保持不变。

最终检查汇总及日志见 [audit目录](../../results/manuscript_code_audit/20261110_aim2_1110/README.md)。两处旧断言和一次旧refactor AST假设导致的初次失败均保留日志，修正检查口径后通过，没有为迎合旧结果调整统计公式。

## 6. 仍需保留的限制

当前版本没有新的真实calibration winner；正式M与Table8结果尚不存在。正式运行前仍应使用当前源码做新的小规模完整workflow验收，并单独处理包版本/安装验收和Aim1正式M消费接口。

本轮没有测量R2000/B1000/Bboot1000的runtime或资源，也没有据代码阅读保证速度。缓存消除了重复整库hash开销；全体records/timings/manifest在每条任务前后整体写盘仍可能产生较高累计I/O，需下一轮工程测量，未在此重构存储。

真实临床EC-usability review仍是protocol/clinical输入。模拟中的review是稿件DGP下显式记录的来源兼容假设，不能作为真实临床review已验证的证据。主方法的有限场景校准也不等于所有ATE-null构型的uniform error control。
