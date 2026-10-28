# 独立指令二：架构、函数职责与内容初步审核文档

以下文字可单独作为任务发出；不是改代码或启动simulation的命令。

> 请整理并更新TSAH-EC代码架构及函数职责说明，供我们做内容初步审核。

工作目录：`/Users/yixinkang/Documents/ChatGPT/Dissertation aim 2`。
稿件checkout：
`/Users/yixinkang/Documents/TSAH-EC manuscript revision/section4_2_revision_20261026`。
以当前源码与已冻结稿件版本为依据，写出实际commit；历史说明仅用于追溯，
不能将其中“当时未实现”直接当作今天仍缺失。

请复用并更新以下文档，不重复再造目录：

1. `docs/code_review/ARCHITECTURE_REVIEW_ZH.md`
2. `docs/code_review/FUNCTION_CATALOG_ZH.md`

先讲宏观结构，再讲模块职责，不逐行解释全部R代码：

- Design D1–D6：gate、PoP/PreP/mapping、EC planning、recruitment/checkpoint、
  reassessment/review/lock/top-up、final ATE/bootstrap/fallback。
- DGP与联合Stage1 X/Y；完整single trial；重复、checkpoint/resume与summary。
- 候选生成／reference screening；完整hybrid评价；MC约束／排名；证据producer／adapter。
- 真实winner与frozen bundle；独立validation的readiness、plan与执行。
- 隔离的working/oracle、Normal/empirical/BB、true-X及B/Bboot精度pilots。
- Loader边界、共用统计内核和历史compatibility入口的关系。

每个核心函数统一列：**目的 → 输入 → 输出 → 稿件依据或工程性质 → 文件与行号**。
只写真实存在的函数和字段；少量核心私有工具可列入，不要求为每个校验helper
单独写长篇说明。区分概念上的Config／TrialRecord和实际list/data.frame实现。

用数据流说明关键不变量：M及初始CC承诺、首次同时checkpoint、outcome blindness、
locked IDs与eligibility、Stage2-only final analysis、bootstrap重复行、Firth retry、
whole-analysis fallback、软件／数据错误停止、全部requested slots与MC bounds、
来源／随机流／预算绑定、独立验证不重新选规则。

初步审核结论分开呈现：

- A：源码可直接证明的接口或实现缺口。
- B：已经观察到实现形状、但实际影响仍需资源测量或局部验证的工程关注。
- C：科学解释、假设、临床review或外部数据条件，不能擅自补默认值。

每项给出源码证据、影响及最小下一步；不要仅凭文件名重命名整个项目，
也不要把一项future sensitivity question自动变成主方法启动的必要条件。
保留planning／calibration／validation区别，不将reference shortlist、hash、
unit fixture、workflow成功或数值pilot称为设计已校准／独立验证通过。

本任务只读源码和稿件、写文档并做静态定位：

- 不运行R、单元测试、患者生成、bootstrap或simulation。
- 不修改R代码、稿件、科学参数、历史artifact或来源标识。
- 不逐函数暂停索取确认；科学歧义记入问题表，继续完成无关部分。
- 不启动正式calibration／validation，也不提升fixture／手写winner的资格。

交付架构导读、核心函数目录、初步审核问题表与建议阅读顺序；
简要说明哪些内容只是静态证据、哪些尚需将来验证。
本任务不自动执行问题表里的修复或计算；外部同步若另行执行，单独报告状态。
