# 第十一批 B/B_boot 条件数值精度 pilot

日期2026-10-27；稿件远端/本地 commit `386214537f8dac33967dbc7576053ab533f0e262`。主方法固定 working Source PS + 原 Normal 联合预测。本批没有修改稿件、主设计、生产默认预算，也没有搜索或选择 mapping/winner。

## 固定范围与实际执行

4个baseline packets（复用第八批2个，新生成2个），nS=68、supplied x=41、nH=230、lambda=.5。Stage1基线无条件生成，没有生成Stage1 Y或执行gate。本批不能估计q、pi、Type I error或power。

- M固定140/200，非候选搜索；每packet/M固定5条独立数值流。40个最大B=2000 planning banks，共80000个唯一预测cohorts，250/500/1000/2000嵌套前缀共160行。
- Normal参数、scores和RNG状态的审计重建是原流确定性回放，不是新增独立预测bank。
- 8个冻结分析数据包：第八批4个M140/B100来源保留原标签；另由新增2个packet各H0/H1在M200、B1000、预定numeric1生成4个新Stage2数据包。所有新数据在查看ATE/SE/p前冻结，没有额外初始bootstrap。
- 每数据包5个独立bootstrap stream pairs，共40jobs；同一四预算嵌套，160个分析汇总。实际两分支attempted draws合计 **80000**，不超过160000的预定硬上限；失败draw及未执行slot保留。
- 86/86任务完成；全部任务attempts=1。新142个组件状态与此前1742个唯一登记状态无重用。跨M/新旧banks无未核实CRN声明；最大bank成本由前缀共享。
- 新fixed-input Stage2数据生成4次；完整two-stage trial、正式calibration、正式validation执行数均0。BB/empirical/oracle未在本批重新运行。

## 隔离适配与原规则保护

`R/load_precision11_pilot.R`不被production loaders加载。新adapters仅将旧planning函数的单一B250 guard在局部副本中改为2000，bootstrap四个旧函数的body保持相同，仅在私有环境解析B_boot<=2000的validator。原globals、旧接口和统计引擎字节未改。

Normal共享参数预测、范围/radius、截尾、ESS中位数、CC取整、MLE/Firth retry、bootstrap Source PS逐draw重拟合、重复索引及whole-analysis CC-only fallback均保留。不存在valid-only SE、丢失败draw、补抽、clipping或临时扩预算。新controller绑定完整输入/来源/规则/预算/stream，程序错误保存现场并停止，不转成统计不拒绝。

## B=1000：逐bank区间与CC精度

原ESS type7中位数及CC公式不变。对所有ESS贡献（含空池0）另构造binomial-order-statistic 95% Monte Carlo区间，ties时保守；逐bank95%不代表40个bank同时95%。区间映射到CC人数，要求跨度<=1；五流CC极差<=1；同流1000与2000的CC改变<=1。unavailable保持NA，credit另记0，不能删除或重标为空池。

分类：**supports1000**。

| Packet/M | 五流CC目标范围 | ESS区间映射的CC跨度 | 最大绝对CC变化(1000→2000) |
|---|---:|---:|---:|
| packet01/140 | 59 | 0 | 0 |
| packet01/200 | 118–119 | 0–1 | 1 |
| packet02/140 | 40 | 0 | 0 |
| packet02/200 | 100 | 0 | 0 |
| packet03/140 | 42 | 0 | 0 |
| packet03/200 | 101 | 0–1 | 0 |
| packet04/140 | 66 | 0 | 0 |
| packet04/200 | 126 | 0 | 0 |

40个单bank区间失败0，8组跨流检查失败0，40个配对变化检查失败0。2000仅为有限计算参照，不是真值。

## B_boot=1000：同分支SE数值误差

主精度目标为SE相对MCSE<=3%，通过实际bootstrap估计的四阶矩、样本方差及delta approximation计算；非正态/重尾时不直接套用正态2.2%近似。五条流的SE-CV是描述性核对，不是新的硬阈值或高置信精度认证。同分支1000与2000的SE相对差目标<=5%；固定数据、同分支点估计必须相同。CI、p-value和decision全部保留；不要求临界p附近的决定完全一致。

分类：**supports1000**。

| 冻结数据包 | 五流相对MCSE范围 | SE-CV(描述性) | 1000/2000 SE相对差范围 | B1000实际分支 |
|---|---:|---:|---:|---|
| packet01__H0__M140 | 2.19–2.28% | 2.25% | 0.12–1.84% | hybrid |
| packet01__H1__M140 | 2.11–2.32% | 2.57% | 0.84–3.25% | hybrid |
| packet02__H0__M140 | 2.12–2.32% | 1.53% | 0.38–1.97% | hybrid |
| packet02__H1__M140 | 2.15–2.32% | 2.43% | 0.17–4.11% | hybrid |
| packet03__H0__M200 | 2.21–2.46% | 1.61% | 0.04–3.51% | hybrid |
| packet03__H1__M200 | 2.18–2.31% | 0.71% | 0.15–0.84% | hybrid |
| packet04__H0__M200 | 2.09–2.46% | 1.91% | 0.12–1.71% | hybrid |
| packet04__H1__M200 | 2.17–2.41% | 3.31% | 0.25–3.99% | hybrid |

相对MCSE超标0，同分支SE差超标0；1000/2000配对分支改变0，决定翻转0。混合分支不混算SE-CV，比较不可用保留NA。较大B_boot可能新增失败draw而触发整次fallback，这不是可以靠丢draw改善的普通SE波动。

总体分类 **supports1000** 仅适用于本批固定输入和预定工程目标；不自动改变正式1000，不证明全情景精度。没有根据中途结果追加packet、stream、预算、seed或阈值。

## 检查、续跑与runtime

- R局部检查149项通过（adapter54、metrics62、controller33），均为确定性fixture/原保存数据回放，没有额外独立MC banks。旧Normal首cohort同输入/同流scores、成员与权重一致；bootstrap旧body/索引/失败/fallback接口检查通过。
- 另22项完整summary连接检查通过：明确unit-only的固定算术records覆盖160+160输出、分支混合/切换NA、同分支点估计不变、缺记录/哈希/预算漂移停止，新增抽样/拟合/患者均0；测试没有改动冻结R源码。
- 运输工具8项确定性检查通过。测试纠正macOS合法/var根符号链接被过度拒绝的问题，旧运输代码快照保留；该修正不涉及R运行或科学来源。
- 独立原始artifact检查 **1536** 项通过；重新计算全部planning筛选/权重/ESS及精度检查，bootstrap重复索引、保存fit系数对应的ATE、SE/CI/p及MCSE，不执行RNG/重新拟合/trial。
- 实际在首bootstrap job完成后的第47个checkpoint有意暂停；同plan恢复后原47个hash保持不变，最终完成后再次resume新增执行0。预定暂停现场不是统计失败或真实数值失败。
- 2048个历史文件SHA256不变；原来源标识未重写。
- 任务总耗时1338.901秒，完整workflow约1457.887秒；含本机审计/并行只读核验竞争，不外推正式规模保证。分phase耗时见runtime.json，前缀不能当作独立运行计时。

## 文件与审计

新代码：`R/pilot_precision11_adapters.R`、`R/pilot_precision11_controller.R`、`R/pilot_precision11_metrics.R`及隔离loader；对应tests、两条runner与只校验/解包脚本。完整数据在`results/batch11_pilot/20261027_batch11/`，验证证据在`results/batch11_verification/`。

`results/batch11_delivery/`提供完整tar.xz分卷、整包/分卷SHA256、逐payload文件manifest，保留全部原始数据、参数、draws/indices、失败/未执行slot、fit/retry、task/stream、来源、精度结果和runtime。分卷仅为GitHub传输，不删减audit；远端核验receipt在同步后单独保存。

本批结果用于是否保留正式B/B_boot=1000的条件证据；不构成设计admissibility或independent validation。若有precision_issue或insufficient_evidence，保留具体失败项并另议下一轮计划，不在本批追加预算。
