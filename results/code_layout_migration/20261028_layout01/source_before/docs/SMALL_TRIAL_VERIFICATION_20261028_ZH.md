# 主函数修复与有限小样本流程验证

任务日期：2026-10-28。稿件依据仍为冻结的
`386214537f8dac33967dbc7576053ab533f0e262`。这是接口修复、四分支fixture和
10条随机trial的workflow检查，不是hybrid calibration或independent validation。

## 1. 本轮修复及范围

| 静态审查问题 | 修正 | 文件 |
|---|---|---|
| 第2项：回放只重设seed，遗漏实际分量流／共同基线 | 新增`replay_complete_trial()`，总是传入保存的11个states；active路径用保存的历史及2M候选基线重建只读reservoir；已知执行来源不符时停止 | `R/simulation_replay.R`、`R/load_simulation.R`、`scripts/verify_complete_trial.R` |
| 第3项：audit未从实际Y复核gate／M | writer在创建目录前校验frozen rule/spec，重算canonical gate与mapping lookup，比较路径、M、人数、决定flags和来源 | `R/simulation_audit.R` |
| 第4项：fixture的Y可为矩阵列 | 要求一维、长度nS、有限二元numeric向量；audit的Y／response_probability也检查维度与长度 | `R/simulate_complete_trial.R`、`R/simulation_audit.R` |
| 回放来源支撑 | 新的batch run_spec保存执行前source/runtime指纹；旧包没有该信息时明确`unbound_legacy_execution_source`，不重新盖章 | `R/simulation_replicates.R` |

新增3个局部测试文件，更新原serialization测试使其使用合法的冻结对象和
canonical gate/query。统计DGP、Source PS拟合、Normal预测、ESS、ATE和bootstrap
计算文件保持原样；未修改稿件或旧audit。旧文档和旧source标识继续保留。

**第1项正式资格转换冲突未修复。** 冻结downstream的`test_only=FALSE`仍被
现有debug输入guard拒绝；本轮确定性检查确认该guard未放宽，未调用会生成
4000份reservoir的正式preparer。正式接口与资源readiness仍不能据此宣布ready。

## 2. 固定任务与随机性

直接使用Batch12保存的完整mapping
`candidate-d41571aa845b9bc1`作为预定调试候选：eta=.93、thetaU=.45，
nS68/rL28/rU45；x29–34→M0，x35–44→M140。没有重新搜索候选，
没有将reference rank1提升为winner。

主方法working Source PS + original Normal；所有本轮fixture／随机trial均使用
B=B_boot=1000。master seed20261107在运行前固定，154个新分量states与历史
45884个唯一states（含Batch12正式预留）无重用：110个分配给10条随机trial，
44个分配给4条强制分支fixture。停止路径可以不消耗其中部分states。

四条fixture复用第八批已保存的68行Stage1基线，显式设置Y并标注test_mode。
它们不是给定x的随机条件样本，也不进入随机trial汇总。
随机trial则联合生成Stage1 X/Y，x来自实际Y，不固定为41、不按早停补跑或换seed。
小规模指少量重复trial，没有缩小设计nS或M。

## 3. 局部检查

| 检查 | 通过数 | 新trial／DGP／bootstrap |
|---|---:|---:|
| Y形状与数据类型边界 |30|0|
| replay契约：保存流、baseline重建、来源漂移、fixture拒绝 |31|0，6次dispatch均为mock|
| audit gate／M／flags／来源语义 |37|0|
| 原serialization／路径保护／错误现场测试（更新合法fixture） |33|0，旧结果只读|
| 合计 |131|0|

这些是针对修复的局部检查。没有为此运行会额外生成随机trial的整套历史测试，
也没有重跑第八至十一批pilots。

## 4. 四分支fixture结果

| 规定x | 实际路径 | M | 新入组 | 说明 |
|---:|---|---:|---:|---|
|28|Stage1 futility|未查询|68|无Stage2|
|45|Stage1 early positive|未查询|68|benchmark-based positive|
|34|continuation_M0|0|68|无Stage2|
|41|stage2_completed|140|246|E140/CC38，hybrid，B/Bboot1000|

这4条均通过实际gate／查询／writer核验；只有x41执行Stage2。fixture的ATE、
推断和positive indicator不用于估计程序性能。

## 5. 10条随机trial结果

预先固定H0/H1各5条，先运行replicate1的H0/H1首对，再恢复剩余8条。
全部完成，所有task attempts=1，无failed trial。

| 情景 | requested/completed | M0 | Stage2 | Stage1早停 | 最终分析 |
|---|---|---:|---:|---:|---|
|H0|5/5|4|1|0|1条hybrid|
|H1|5/5|0|5|0|5条hybrid|

6条随机Stage2均为E140；CC目标38–76的范围包含fixture，随机trial实际CC为42–76。
随机trial中3条发生CC top-up，固定M、既有分配和初始CC承诺保持。
没有在这批实际随机数据中触发Firth／whole-analysis fallback的新增覆盖主张；
这些分支不能因为本轮正常路径成功就当作全情景验证完毕。

随机trial总执行时间77.517秒（合计trial_total，非正式规模预测）。
新执行的planning／bootstrap各7000draws：6条随机Stage2加1条fixture。
正式规模的共享context、I/O、failure保留和峰值内存仍需另行处理，
不能把这次单trial级成本直接外推为正式运行资源就绪。

## 6. 中断、续跑与同样本回放

`first_pair`使用现有batch progress callback主动中断。该API把自定义停止包装为
ordinary error，所以该命令**按预定停在两条完成任务后，退出码为1**，并保留
callback／driver现场。这不被改写成一次trial统计不拒绝。

继续运行前，单独核对了精确中断信息、H0/H1各一条完成、0条失败、8条未开始，
并保存两条checkpoint的hash。随后`complete`恢复剩余8条，两条已完成任务
没有重跑。完成后再次恢复也没有新增执行，336个compact/full audit文件SHA256
保持不变，所有task attempts仍为1。

另有2次**同样本**kernel回放，不计入10条新增独立trial：

- 历史第三批原先固定的完整trial：保存的streams、data、gate、M、outcomes、
  planning、allocation、lock、估计／SE／bootstrap indices均完全一致；
  该旧包缺少执行前指纹，仍明确标记来源未绑定，未重写旧来源。
- 本轮预先指定的第一个H0任务：保存的显式分量流、数据、路径和record一致。
  该任务为M0，没有额外Stage2／bootstrap。

历史同样本回放使用原B50/Bboot100，因此本轮实际bootstrap attempts总计7100：
7000个新workflow draws＋100个历史同样本回放draws。没有新增独立trial或追加R。

`first_pair`非零退出是该有限driver的中断约定。不要把其他任意错误当成计划中断；
只有本任务保存的精确原因与完整checkpoint一致时才恢复。当前操作接口：

```text
Rscript scripts/run_small_trial_verification.R NEW_ROOT prepare
Rscript scripts/run_small_trial_verification.R SAME_ROOT fixtures
Rscript scripts/run_small_trial_verification.R SAME_ROOT first_pair
Rscript scripts/run_small_trial_verification.R SAME_ROOT complete
Rscript scripts/run_small_trial_verification.R SAME_ROOT replay
```

上面是复现接口说明，不授权将同seed重复结果计作新独立证据。
源码、输入、运行环境或plan不符时应拒绝resume，不能改checksum绕过。

## 7. 独立核验和来源

独立审计374项通过：直接从保存的CSV／JSON／RDS复算7条active结果的
权重→ESS→mixing→ATE、1000draw SE／CI／p、索引重复、lock/top-up、人数及状态；
检查完整mapping、154个新states、68个执行来源指纹和resume证据。
该独立审计没有调用engine、RNG生成或bootstrap。

2226个既有artifact／文档SHA256保持不变。执行源码快照和输入指纹保存在新的
audit目录，供追溯本次修复后版本；没有改写Batch12或旧批次来源标签。
来源指纹变化意味着旧正式preflight需要有新的明确交接证据，不能静默接续。

本地结果：`results/small_trial_verification/20261028_run01/`。
测试、独立核验、历史保护与完整源码快照：
`results/small_trial_verification_meta/20261028_run01/`。
GitHub完整运输包及payload SHA256位于`results/small_trial_delivery/20261028_run01/`。

## 8. 结论与尚未执行事项

第2–4项已修复，有限workflow和恢复／回放检查通过。当前结论是这些具体
接口和已观察到路径按预期工作，不是所有代码无错或设计已通过校准。

正式calibration=0；independent validation=0；真实winner仍为NULL。
第1项正式资格适配阻断继续保留，完整production资源问题也未被本轮替代。
本轮不根据0/5、4/5这类小数量决定比例给出Type I error、power、coverage或
admissible design结论，也不重新选mapping。
