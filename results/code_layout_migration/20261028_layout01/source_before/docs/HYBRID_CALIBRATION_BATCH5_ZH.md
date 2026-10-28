# 第五批：hybrid calibration 小规模流程调试

依据 Overleaf `6a31e0df97c5bf29b22afaf8`，远端与本地 commit
`386214537f8dac33967dbc7576053ab533f0e262`，本轮运行前后核对一致。
实现候选初筛、完整 hybrid 评价、MC 条件检查和规则选择；实际仅执行授权子网格/R20调试。
未运行正式大规模校准或 independent validation。

## 文件与接口

| 文件 | 目的、输入、输出 |
|---|---|
| `R/calibration_candidates.R` | 输入固定 Stage 1/priors/grids/reference 条件；输出真实 PreP mapping、完整向量去重/aliases、feasibility、exact Binomial reference 及最多三条 shortlist |
| `R/calibration_selection.R` | 输入全部请求记录及 candidate metadata；复用第四批汇总，输出 CP bounds、H1招募均值/MCSE及 debug selected ID/空结果 |
| `R/calibration_controller.R` | 输入已筛选准备、固定下游 design/scenarios 和小预算；输出专用配对随机流、候选批量评价、搜索级 checkpoint/partial outputs/选择及 resume |
| `R/calibration_debug_inputs.R` | 预定六组 pair/五个 M 的调试配置；不自适应扩展 |
| `R/simulation_reservoir.R` | 输入最大 capacity、scenario/streams；输出一次生成的 baseline-only 共用历史/未来候选池及不同 M 的共同前缀 |
| `R/simulate_complete_trial.R` | 原参数位置保留，尾部追加 `stage2_reservoir=NULL`；默认路径不变 |
| `R/simulation_replicates.R` | 追加 `calibration_context=NULL`，绑定 search/candidate/显式流/reservoir，复用原批量 checkpoint/failure/resume |
| `R/load_calibration_debug.R` | 独立控制器 loader；design/普通 simulation 不隐式加载 controller |
| `scripts/run_batch5_debug.R`、`examples/run_hybrid_calibration_debug.R` | 有限真实运行及显式 resume 入口 |

函数内保留目的、输入、输出和稿件短注释；没有扩展为正式 config/TrialRecord 类。

## 统计规则与结构整理

PoP、PreP、minimum-M、Stage 1、EC、招募、ATE、bootstrap 的统计公式未变。
相同 PreP 参数仅作缓存，不改变精度或全局函数。Mapping 保留全部 continuation x 和 M=0，
按向量去重并保存全部 aliases；代表 pair 按升序 eta/theta_U。

Feasibility 检查 Stage 1 null early-positive 下限和 alternative maximum-positive 上限。
Reference 使用独立 Stage 2 Bin(m,pE)/Bin(m,p0)，不合并 Stage 1 responders 或 EC。
严格 Z_ref>z_(1-alpha_star)；零分母按 numerator 定义正/负无穷或零，m=0 的 q=0。
Reference 条件 pi_tilde0<=.10、pi_tilde1>=.80；依次按 reference enrollment、较高alternative positive、
较小最大M/含零平均M、eta/theta_U 排名，最多三条。

Hybrid 直接汇总 trial-level phi_pos，全部请求记录保留，不另加解析 Stage 1 tail。
MC 条件 U0<=.05、L1>=.80：L 使用 r，U 使用 r+u 的双侧95% CP端点。
alpha_star=.05 是独立绑定的 Stage 2 nominal level。
合格且招募完整时依次按 H1实际新招募均值、较高保守r1/R、较小最大/平均M、eta/theta_U选择，
使用未四舍五入数值。任何H1招募未知不能参与招募排名；未完成搜索不得输出winner。

新增 candidate/rule ID、实际流与 audit schedule 输入绑定检查，工程错误保存现场并停止。
选择 JSON 单独写入真正的 null，避免通用历史 writer 将 R NULL 投影为描述对象；历史 writer未改。
原 freeze_target_map 仍是计算完整性锁定，不能作为校准证书。

## 预定设置及 reference 结果

- nS=68，rL=28，rU=45；p0=.45、p1=.60。
- E prior Beta(1,1)，C prior Beta(9,11)，theta_L=.10。
- eta={.92,.93,.95}，theta_U={.35,.45}；M={140,160,180,189,200}。
- 这是子网格，未执行正式140:200完整搜索；minimum M只针对该子网格。
- Shortlist每条H0/H1各R=20，B=50，B_boot=100。
- 下游kappa=.5、rho_min=.1、CC cap=M、alpha_star=.05及Source PS/分析/fallback保持稿件固定。
- nH=230、lambda=.5；DGP coefficients在scenario层固定。

六组 pair 得到六条 unique mapping，六条均通过 reference 初筛，推进：

| Rank | eta | theta_U | Reference E(N_ref) | pi_tilde0 | pi_tilde1 |
|---|---:|---:|---:|---:|---:|
| 1 | .93 | .45 | 280.5912 | .0092742 | .8014431 |
| 2 | .95 | .45 | 283.3960 | .0091585 | .8039618 |
| 3 | .92 | .45 | 289.6862 | .0130047 | .8233235 |

稿件 illustration(.93,.35)的 M(32)=189、x29:31为0、x33:44为140及
reference pi0=.02208022397、pi1=.84253667845均复现，但该pair没有进入成本排名前三条。
这些 reference 数值不是 hybrid calibration 结果。

## 实际 hybrid 结果

120/120候选级trial executions完成，程序错误/未知决策为0；50次进入Stage 2、70次未进入。
不同候选有意配对，不能将120次合并为独立重复。
总driver elapsed126.734秒，其中准备56.331秒；逐条kernel elapsed合计66.577秒。
环境、逐阶段成本及实际draw/retry数量另存audit。

| eta / theta_U | H0 positive/20 | U0 | H1 positive/20 | L1 | H1 E(N_new) ±MCSE |
|---|---:|---:|---:|---:|---:|
| .93 / .45 | 0 | .1684335 | 12 | .3605426 | 202.7 ±20.3275 |
| .95 / .45 | 0 | .1684335 | 12 | .3605426 | 202.7 ±20.3275 |
| .92 / .45 | 0 | .1684335 | 13 | .4078115 | 217.7 ±20.6282 |

结果为 no_candidate_met_debug_MC_criterion，selected_candidate_id=null。
即使0/20，规定U0也不可能<=.05；没有放宽条件、追加R、换seed或扩大grid。
这是“调试预算未支持选择”，不能据此否定正式设计；未产生临床可用的冻结设计。
成功选择和各层并列分支使用人工计数fixtures检查，不充作真实模拟结果。

## 共同数据、随机流和续跑

专用calibration_debug使用master seed20261027及单独substream root、两情景十一组件交错保留；
第四批四槽位和44-stream stride未变。与第四批已登记550个状态检查无重用。
同一scenario/replicate共用Stage 1 X/Y、历史样本和capacity_M=200的400行未来baseline池。
候选只消费所需2M前缀；未入组候选不进入design Source PS、review、final ATE或bootstrap。
不同规则的招募、allocation、lock和结局允许变化。

搜索签名绑定全部候选/aliases、shortlist、固定下游配置、预算、来源、环境及随机流。
复用第四批原子checkpoint；错误保留全部requested slots与partial bounds并停止整个搜索。
实际完成后将runner替换为立即报错trap再resume：调用0次，记录/timings/attempts/随机流及
120个单条checkpoint bytes全部一致。Manifest更新时间按正常续跑逻辑更新。

## 检查与审计范围

新增局部检查156项：candidates46、selection48、reservoir28、controller34。
第四批125项兼容检查、既有单条162项及n49/x30/M52/第三批原科学对象精确回放通过。
第四批参数断言更新为“旧参数顺序保留、新可选参数追加”，继续验证原默认随机流和科学数值。
初次接口断言及修正后的日志均保留；没有用新数值覆盖旧结果。
另有268项planning/reference算术检查、12项实际resume检查及841项artifact/数学核验通过。

完整audit预先指定为各候选H0/H1的replicate1；六条恰好都是early stop或M=0，原包保持不变。
为检查实际Stage 2链，另对保存顺序中首次进入Stage 2的任务做一次明确标记的同样本audit replay；
不按最终显著性挑选、不增加Monte Carlo记录、不参与选规则或validation。
该回放为首个候选H0的replicate3：实际E=140、CC=46、locked EC=113，保留100次bootstrap。
回放record、streams和科学内容哈希与原checkpoint一致；final Source PS只见186名RCT及113名EC。

本地结果：results/batch5_debug/20261026_batch5/；检查：results/batch5_verification/。
紧凑GitHub交付及可核验二进制transport：results/batch5_delivery/。

```sh
/opt/homebrew/bin/Rscript tests/run_batch5_tests.R
/opt/homebrew/bin/Rscript scripts/run_batch5_debug.R results/batch5_debug/new_run
/opt/homebrew/bin/Rscript scripts/run_batch5_debug.R results/batch5_debug/new_run resume
```

后续事项：正式完整grid与预算、working Source PS/oracle比较和精度稳定性、真实临床review标准、
正式hybrid calibration及independent validation。未使用本次结果临时设定这些科学选择。
