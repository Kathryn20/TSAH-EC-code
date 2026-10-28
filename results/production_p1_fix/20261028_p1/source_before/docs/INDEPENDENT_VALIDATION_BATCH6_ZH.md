# 第六批：冻结交接与 independent validation workflow

依据 Overleaf `6a31e0df97c5bf29b22afaf8`，本轮核对远端/本地 commit
`386214537f8dac33967dbc7576053ab533f0e262`。未修改稿件或D1–D6统计公式。
本批完成正式readiness gate、完整冻结交接对象和独立workflow调试；没有正式calibration/validation运行。

## 当前衔接状态

第五批真实selection仍为null。`run_independent_validation()`先调用readiness，返回
`not_ready_no_selected_rule`：formal trials planned/executed均为0、streams_allocated=false、
patient_data_generated=false。该检查在fixture准备、流分配及患者生成之前完成。
不会自动使用shortlist第一名或成本最低者；没有force/override入口。

正式上游production calibration artifact producer与evidence adapter尚未连接。
`validation_handoff_contract()`列出未来必须提供的完成校准、可追溯winner、MC证据、完整排序、
冻结设计及来源字段；手工calibration_passed/admissible字段不能替代这些证据。
本批正式入口是readiness gate，不是已开放的生产验证执行器。
接通前置证据后仍须明确配置正式运行，不能将本批debug结果升级为正式通过。

## 文件与接口

| 文件 | 目的、输入、输出 |
|---|---|
| `R/validation_frozen.R` | 输入第五批保存的mapping/固定scenario常数及统计引擎来源；输出完整冻结debug bundle、验证函数、readiness及future handoff contract；不复制患者/旧随机流 |
| `R/validation_entry.R` | 输入真实selection及可选bundle/evidence；输出正式readiness/0执行证据，不生成数据 |
| `R/validation_assessment.R` | 输入全部请求记录或人工r/u/R；复用CP和汇总，输出debug三分类、保守界限、可用性及独立execution状态 |
| `R/validation_controller.R` | 输入冻结bundle、固定scenario、R及新seed；输出独立计划/新数据运行、audit、分类和resume；不搜索或选规则 |
| `R/simulation_replicates.R` | 尾部追加validation_context=NULL和validation_debug phase，保留旧参数/调度；绑定validation/frozen/plan身份并复用原批量引擎 |
| `R/load_validation_debug.R` | 只加载simulation、汇总、纯CP算术及validation模块；不加载候选搜索或calibration controller |
| `scripts/run_batch6_debug.R`、`examples/run_independent_validation_debug.R` | 正式0执行检查和预定40条debug入口 |
| `tests/test_validation_frozen.R`、`test_validation_assessment.R`、`test_validation_controller.R`、`test_validation_interfaces.R` | 冻结/readiness、分类、故障恢复、旧接口及loader隔离检查；总入口tests/run_batch6_tests.R |

所有函数保留目的、输入、输出和稿件短注释，没有扩展为整包重构。

## 冻结内容与来源

外层bundle保留完整M(x)、Stage1规则、priors/grid/thresholds、alpha_star、kappa、rho_min、
CC cap/allocation/checkpoint/top-up、SourcePS/EC筛选/weights/ESS/review/lock、mixing/ATE/bootstrap和fallback。
planning map仍是原计算完整性对象，calibration_status仍为not_calibrated；没有修改其严格schema。
冻结debug来源为manuscript illustration，不是calibration winner。

13个固定统计引擎文件的MD5同时匹配第五批归档和当前文件。新增wrapper来源另行记录；
没有重新盖章旧sources或修改历史audit。B=50、B_boot=100绑定于冻结implementation，调用者不能覆盖；
R是另一个validation plan中的预算。统计引擎版本改变时会停止，不能静默视为兼容。
Synthetic operational/final review仍明确是DGP harmonization假设，不代表真实临床review已完成。

## 预定fixture与独立性

直接复用第五批保存的(.93,.35) pair mapping，不重新计算候选或初筛：
nS=68、rL=28、rU=45；E prior Beta(1,1)、C prior Beta(9,11)、theta_L=.10。
原子网格M={140,160,180,189,200}，全部continuation为x29:44；
M29:31=0、M32=189、M33:44=140。该子网格fixture未选中、未校准。
下游与原稿固定设置一致，nH=230、lambda=.5、p0=.45、p1=.60，复用固定truth常数。

H0/H1各R20，B50/boot100，master seed20261028；共40条validation_debug。
独立namespace使用新的seed/substream2和全十一组件流；不改变第四批44-stream stride或第五批调度。
与第四/五批已登记990个状态检查无重用。新生成Stage1 X/Y、历史数据、未来baselines、预测、
randomization、outcomes和bootstrap；不复用旧患者/reservoir/draws。
每条任务绑定validation ID、frozen-design ID、plan和rule；实际入组范围及锁定EC限制保持不变。

## 分类与实际结果

所有请求trial保留在phi_pos分母，early stop或M0的phi2=NA仍可有已知phi_pos。
L用r、U用r+u的双侧95%CP对应端点。对完整统计输出：
passing要求U0<=.05且L1>=.80；failing要求L0>.05或U1<.80；其余inconclusive。
执行错误单列incomplete_execution，可保存诊断界限但不充作统计failing。
任何分类都不触发追加R、换seed、换规则、调参数或回流calibration。

40/40完成，程序错误与未知决策均为0。总driver elapsed35.881秒，其中准备1.295秒；
逐条kernel elapsed合计32.703秒。时长仅描述本次机器与调用，不作为正式计算预算预测。

| 情景 | Program positive/R | CP L | CP U | Stage2数量 | E(N_new) ±MCSE |
|---|---:|---:|---:|---:|---:|
| H0 | 0/20 | 0 | .1684335 | 9 | 170.05 ±26.7596 |
| H1 | 19/20 | .7512672 | .9987349 | 16 | 226.55 ±18.3987 |

H0另有6条futility、5条M0；H1有4条early positive。25条Stage2均按hybrid分支完成，15条未进入。
debug_classification=inconclusive；formal_validation_status=not_validated。
H1点概率.95包括Stage1早期positive，不能称为comparative power或正式validation passing。
R20即使H0为0/20，U0也不满足.05；没有为获得passing追加样本或改变阈值。

## 验证、resume与audit

新增152项局部检查：freeze/readiness50、assessment52、controller32、interfaces18。
第四批125项、第五批156项及原单条162项/历史n49-x30-M52和第三批同样本精确回归均通过。
正式入口在RNG/DGP/simulator traps下调用0次且caller RNG不变。
另有341项readiness/freeze、15项实际resume及965项独立数学/artifact核验通过。

实际40条完成后，把runner替换为立即报错trap再resume：调用0次。
records、timings、attempts、40个单条checkpoint bytes、冻结bundle、plan、随机流和分类均不变。
仅正常续跑manifest/checkpoint更新时间可能更新，已记录。故障测试保留全部requested slots，
失败任务使用原ID/状态续跑，程序错误不能转成统计不拒绝。

完整audit预先指定H0/H1的replicate1，两条均进入Stage2（x33、x39），无需额外回放。
两条均完成final SourcePS/weights/ESS/mixing/ATE/SE/CI/decision复算、lock先于outcomes及
100次bootstrap重复观测保留检查。745个既有历史文件SHA256保持不变。
保存全部40个compact checkpoints、来源/环境、CP与汇总、运行/失败记录、两个完整audit和核验脚本。
本地：results/batch6_debug/20261027_batch6/；核验：results/batch6_verification/；
GitHub紧凑交付及可核验二进制transport：results/batch6_delivery/。

```sh
/opt/homebrew/bin/Rscript tests/run_batch6_tests.R
/opt/homebrew/bin/Rscript scripts/run_batch6_debug.R results/batch6_debug/new_run
/opt/homebrew/bin/Rscript scripts/run_batch6_debug.R results/batch6_debug/new_run resume
```

仍待前置工作：正式calibration/winner及证据producer/adapter、正式validation dispatch/budget、
working SourcePS/oracle与精度稳定性、真实临床review规范。本批没有运行正式大规模calibration/validation。
