# TSAH-EC 文档导航

当前使用请从以下入口开始：

- [用户入口与执行顺序](../user/README.md)
- [Aim 1 英文 user manual](code_usage/AIM1_USER_MANUAL_EN.md)
- [Aim 2 英文 user manual：Calibration 与 Independent validation](code_usage/AIM2_PACKAGE_USER_MANUAL_EN.md)
- [当前核心函数与文件位置](code_usage/CORE_CODE_MAP.md)

以下保留早期文档和服务器交接的历史记录；其参数、来源和当时状态不代表现行默认设置。

## 历史记录：两组文档与两项独立任务

**2026-11-05 服务器运行交接：**主范围与新范围对照的参数、preparation Job ID、
服务器目录、耗时依据、结果文件和后续命令保存在
[两组服务器校准运行交接](server_runs/20261105_PRIMARY_AND_COMPARISON_HANDOFF_ZH.md)。
换聊天时可粘贴同目录的 `20261105_RESUME_CHAT_PROMPT_ZH.txt`。
side chat完整决定已补入交接第10节；**2026-11-06审查从第11节开始**，先确认实际进度，不预设作业已经结束。
下文保留早期文档交付的历史状态；当前服务器状态以新交接和最新日志核对。

**2026-10-28 目录导航补充：**主实现与 debug/pilot 工具已按职责分组；请先看
[CODE_LAYOUT_GUIDE_ZH.md](CODE_LAYOUT_GUIDE_ZH.md)确定当前文件位置和加载入口。
下文两组文档保留2026-10-27的说明与证据范围；其中源码路径/行号对应整理前快照。
这次目录迁移不改写历史来源或 audit，也不代表正式校准已完成。

用户希望分开回答两个问题：**怎样使用现有R代码**，以及**这些代码的设计思路、
函数职责和架构是否适合后续研究**。两组文档均已生成，本轮没有执行R、测试、
simulation、calibration或validation，没有修改R源代码或历史audit。

## 第一组：运行与使用

先读 [RUN_GUIDE_ZH.md](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/docs/code_usage/RUN_GUIDE_ZH.md>)，
按“读取已有结果 → 单个x的样本量规划 → 历史fixed-input → 完整trial → 重复/恢复”选择任务。
再查 [PARAMETERS_AND_OUTPUTS_ZH.md](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/docs/code_usage/PARAMETERS_AND_OUTPUTS_ZH.md>)，
理解各参数、返回对象、文件及结果资格。

推荐第一次实际使用时，只查看RUN_GUIDE第3节的已有mapping，再按第4节
学习一次PreP/minimum-M调用。第5节以后明确列出的模拟入口会生成数据或bootstrap。
示例在本轮只做静态核对，没有新增“实跑通过”结论。

独立任务指令：
[TASK_01_USAGE_DOCUMENTS_ZH.md](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/docs/documentation_tasks/TASK_01_USAGE_DOCUMENTS_ZH.md>)。

## 第二组：架构与内容初步审核

先读 [ARCHITECTURE_REVIEW_ZH.md](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/docs/code_review/ARCHITECTURE_REVIEW_ZH.md>)，
了解design、DGP、single trial、重复、calibration、evidence与validation的边界。
再用 [FUNCTION_CATALOG_ZH.md](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/docs/code_review/FUNCTION_CATALOG_ZH.md>)
定位核心函数；各项按目的、输入、输出、源码位置和稿件依据组织。

该组列出已观察到的接口缺口、尚未测定的工程资源问题、科学／真实数据条件，
供我们挑选下一步审核对象。它没有把静态阅读当成逐行或统计正确性证明，
也没有擅自修改规则、选择新的prediction方法或补临床review标准。

独立任务指令：
[TASK_02_ARCHITECTURE_DOCUMENTS_ZH.md](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/docs/documentation_tasks/TASK_02_ARCHITECTURE_DOCUMENTS_ZH.md>)。

## 共同状态和来源

以当前代码及第十二批保存的稿件commit
`386214537f8dac33967dbc7576053ab533f0e262`为依据；本轮没有联网更新稿件。
旧例子的来源标签保留，不能与当前冻结spec混用。
正式calibration readiness仍为`not_ready`，winner为`NULL`。

这里的两条“指令”是可分别交给后续工作者执行的**文档任务说明**，不是shell命令，
不会启动R。若文档已经存在，应据当前源码复核更新，避免重复再造说明书。
本轮新增文档保存在本地；没有把它们计入第十二批已核验的138个远端文件。
