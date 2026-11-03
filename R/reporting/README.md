# Table 8 报告导出

在仓库根目录启动 R。下面用仓库内已保存的 10 条 workflow 记录导出
Table 8 调试表。输出目录须为新目录。

```r
source("R/simulation/simulation_summary.R")
source("R/reporting/table8_export.R")
records <- read.csv("results/small_trial_delivery/20261028_run01/trial_records.csv")
export_table8(records, "results/table8_debug/new_export")
```

- `table8.csv` 按 H0、H1 输出决策贡献、整体概率及 MCSE、入组、RCT 平均节省、
  未决比例和联合分类。概率和 MCSE 使用 0–1 尺度。
- `table8_rct_pairs.csv` 逐条记录 RCT 参考人数、实际新入组和差值。
  完成 Stage 2 时参考人数为 `n_s + 2*M`，Stage 1 停止和 `M=0` 路径为
  `n_s`。未完成任务的逐条招募结果留空。任一条缺失时，该情景的平均入组和
  平均节省均留空，并报告 `enrollment_evaluable`。
- 调试记录的联合分类为 `not_performed`（未执行正式验证）。正式报告使用
  对应验证批次的 `trial_records.csv`，并把同批次的
  `jsonlite::read_json("…/classification.json")` 作为 `classification` 参数传入。
  导出函数核对批次身份和决策计数，再沿用保存的联合分类。

局部测试从现有记录读取数据，新增模拟执行数为零。

```sh
/opt/homebrew/bin/Rscript --vanilla tests/test_table8_export.R
```
