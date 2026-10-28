# 单条 fixed-input prototype 交付记录

本次提交的是调试 prototype。没有运行 complete-design calibration、independent validation 或大规模 simulation。

## 输入与目的

n_S=49、x=30、M=52；reference H1；seed=20261026；n_H=230；lambda=.50；kappa=.50；rho_min=.10；CC cap=M。
B=50、B_boot=100 仅用于单条调试，不能视为正式预算。Stage 1 baselines 无条件生成，x 独立提供，因此不能用此例估计条件 q_j。

## 实际运行输出

- Planning ESS：94.25260535；初始 CC 目标：6。
- Operational trigger：E=27、CC=3；operational ESS：83.22440859。
- 最终随机化人数：E=52、CC=6；锁定 EC unique IDs：109。
- 新招募总人数：n_S+M+CC=107；历史 EC 不计入新招募。
- 最终 analysis branch：hybrid；final EC ESS：90.36802828；EC mixing share：0.90000000。
- 本条 ATE=0.16493710；bootstrap SE=0.09318753；90% CI=[0.01165726, 0.31821695]；phi2=1。
这些是单条随机样本的结果，不是 power、coverage、bias 或设计合格性的估计。

## 测试与审计

- 新增四组 base-R 测试，共 112 项 check 通过：data/source 24、EC 32、final analysis 21、integration 35。
- 原 planning 数值验证与 Section 4 路径分解验证通过。
- 覆盖真实 separation→Firth、空 EC、不可用 ESS、outcome blindness、first simultaneous trigger、lock 不变、one-way cap、重复 bootstrap 行、whole-analysis fallback、terminal no_valid_inference。
- 检查同 seed 回放、caller RNG 恢复及 Box-Muller 预先拒绝、invalid input/software error 不转为统计不拒绝、JSON/RDS reload、全部 artifact/source hashes。
- 故障注入仅为测试，需显式 test_mode=TRUE。

审计包：[summary](../results/fixed_input_prototype/seed_20261026/summary.json)、[events](../results/fixed_input_prototype/seed_20261026/audit_events.json)、[完整 RDS](../results/fixed_input_prototype/seed_20261026/replicate.rds)。
测试报告：[verification](../results/prototype_verification/verification.json)。
Function 的目的/输入/输出见 [审查指南](PROTOTYPE_FUNCTION_GUIDE_ZH.md)。

## 运行与边界

使用 /opt/homebrew/bin/Rscript；依赖仅安装到 .prototype-lib（不上传），版本与 session 已记录。
单条计时文件只记录这一次执行，不是代表性的 runtime pilot，也不能据此冻结生产预算。
Working-vs-oracle density-ratio pilot、B/B_boot 稳定性、正式预算、Stage 1 joint trial generation、calibration/independent validation 仍待完成。
当前 planning grid 的可行性问题仍在；本次没有修改 priors、搜索范围、稿件或宣称获得 validated M。
