# 独立指令一：R代码使用与运行文档

以下文字可单独作为任务发出；不是启动simulation的命令。

> 请整理并更新TSAH-EC的R代码使用与运行文档。

工作目录：`/Users/yixinkang/Documents/ChatGPT/Dissertation aim 2`。
原生R入口：`/opt/homebrew/bin/Rscript`。
依据当前源码、第十二批冻结spec和真实保存的artifacts；保留准确稿件commit，
不把历史debug改标为当前稿件或正式结果。

请先复用已有以下文档，再补齐缺项，不重新编写一套重复手册：

1. `docs/code_usage/RUN_GUIDE_ZH.md`
2. `docs/code_usage/PARAMETERS_AND_OUTPUTS_ZH.md`

写作对象是第一次打开项目的研究者。文档按实际任务组织，不按批次日志堆叠：

- RStudio／R Console与Terminal如何进入项目、选择R、加载现有loader。
- 哪些操作只读已有结果，哪些只计算PoP/PreP，哪些会生成患者或bootstrap。
- 给定x和priors如何调用PreP/minimum-M；如何读取完整冻结mapping与查询M(x)。
- fixed-input Stage2与联合Stage1 X/Y的完整trial如何分别调用。
- 重复运行、原任务resume与读取checkpoint／汇总如何使用。
- 各重要参数、对象字段、输出目录和文件分别代表什么。
- 当前formalcalibration／validation入口的能力、依赖和readiness；不能猜造不存在的CLI。

每个示例都说明：目的、确切输入、加载文件、R调用或shell命令、运行副作用、
输出对象／文件、结果可以支持的结论。示例代码块须区分R与bash。
识别脚本硬编码的历史nS49/x30/M52、seed、budget、输入依赖和输出覆盖风险。
普通函数返回对象与audit writer分开说明；`prepare`名称不等于不会生成数据。
正式入口未就绪时，只解释接口和缺项，不提供绕过readiness的运行方法。

本任务只读源码、写文档并做静态核对：

- 不运行R、测试、bootstrap、simulation、正式calibration或validation。
- 不安装依赖，不改统计代码、稿件、配置、RNG ledger或历史audit。
- 不改现有grid、预算、主方法或来源标签。
- 仅静态核对的示例标明未实跑，不声称已运行验证。
- 如文件/参数/函数不存在，记录真实缺项，不为使手册可运行而偷偷补代码。

交付两个文档、简短目录，以及静态核对范围。保持working Source PS + Normal；
当前正式B=Bboot1000、每候选每情景R2000与`not_ready`状态均如实说明。
本任务不自动启动计算或发布；外部同步若另行执行，单独报告状态与核验。
