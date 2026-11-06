# Aim 2 首次服务器 pilot 推荐参数 v1

状态：参数建议已经整理，尚未执行、提交服务器或冻结为正式设计。没有正式winner。

参数文件：`examples/aim2_server_pilot_v1_config.R`。source此文件只定义普通R list，不运行模拟。它不是原`prepare_aim2(mode="formal")`输入结构；需要配套的隔离paired server-pilot adapter。本次尚未实现或验收这个新入口，不应将该list直接传给旧入口。

## 推荐设置

- Stage 1：nS=68，rL=28，rU=45。
- H0：pE=pC=.45；H1：pE=.60、pC=.45。使用现有primary DGP联合生成Stage 1基线与Y。
- Planning priors：E Beta(1,1)、C Beta(9,11)；theta_L=.10。
- eta=.90,.91,.92,.93,.94,.95；theta_U=.35,.40,.45,.50,.55,.60。
- M=121,122,…,180。共36对阈值；完整映射去重后按现有reference规则至多入围3张。
- Reference初筛pi0<=.10、pi1>=.80；其排序及可行性界保持现有定义。
- 下游：working六主效应Source PS+Normal、primary support screening、xi=.50、kappa=.50、rho_min=.10、CC cap=M、alpha_star=.05，现有review/截尾/ESS/mixing/ATE/bootstrap/fallback。
- primary稳定基线、nH=230、lambda=.50、无历史结局偏移。
- 每张mapping、每种情景R_pilot=50，B=B_boot=1000，R_validation=0。最多300次候选trial执行，100组共同scenario-replicate输入。
- 取代此前两mapping pilot，不叠加预算。旧.93/.45＋140:200结果仅作为已有参照，本版不额外跑第四张映射。
- 首次服务器使用1 worker；记录实测耗时、峰值RSS、磁盘占用后再另行规划并行。

eta=.85:.89尚未完成相同bank/reference核对，因此不进入这版首次服务器配置。对121:180而言，原60对扫描中所有reference通过候选均位于eta=.90:.92，因此收至.95保留了现有全部reference通过候选；这不是更高eta区域真实hybrid表现不佳的证明。

## 当前预期shortlist

| eta/theta_U | x29:31 | x32 | x33:44 | M41 |
|---|---:|---:|---:|---:|
| .90/.35 |0|137|121|121|
| .91/.35 |0|153|121|121|
| .92/.35 |0|169|121|121|

这三张表已经按保存的精确PreP bank检查；服务器应重建本机的冻结对象并逐值核对完整映射，不直接依赖跨R版本的序列化完整性哈希。

三张表只在x32不同。H1下P(x32)=.009522494，50条期望仅.476条，约62%概率未出现。因此配对H1结果可能完全相同；不得追加R或换seed追求不同结果。

## 最低CC及分析可用性

沿用nCC_plan=max(ceil(.10M),ceil(M-PlanningESS))。M121/137/153/169分别保底13/14/16/17名CC，实际目标可以更高。重估不得减少初始承诺；保留固定M及锁定名单。没有增加新的绝对CC下限。

以Stage2实际启动条数作为CI availability分母，早停/M0不算分析失败。有效CC-only fallback计为有效推断；no_valid_inference单独记录原因，不能被completed或known decision标签掩盖。软件错误保存现场停止，不转换成统计不拒绝。不增设未经讨论的availability合格比例。

## 入口适配和启动前检查

1. 确认服务器R、tsahec及依赖实际安装可用，在计算节点运行。
2. 新入口仅复用现有batch/完整trial/汇总，使用共享capacity180 reservoir及已登记组件流；保留原正式和debug controller门槛。
3. 拟定master seed为2026110561；本参数建议不声称已为其分配或登记随机流。启动前对全部既有schedule核对实际state不重用，且不得在启动后随结果换seed。
4. 三张表共享每个scenario/replicate的Stage 1、历史及候选基线。不同M下预测、分配、结局和bootstrap的共享程度按实际ID/arm/记录审计，不能仅凭相同seed宣称全配对。
5. 预先保存全部任务完整audit。使用同一批300个任务安排完成3条后的中断/续跑检查；完成后再次resume新增执行应为0。
6. 不修改稿件、主设计或正式入口资格；不调用正式producer、winner冻结或validation。

## 输出与解释

保存完整映射、reference筛选、300条请求任务及状态、两条阳性路径、pi+及MCSE/MC bounds、实际入组/CC/ESS、分析可用性/fallback、配对差值、来源、随机流和resume/runtime。

可以输出Table8结构的pilot汇总，但joint_validation_classification必须为not_performed，不能称正式Table8验证结果。x_for_aim1=41是报告位置，完整trial仍自行生成x。

R50的结果用于流程、推断可用性和运行成本。即使H0为0/50阳性，95%精确MC上界也约.0711，不能满足正式U0<=.05。不能从本轮选正式winner或确定最终M121；未来正式calibration及独立validation需另行冻结计划。
