# tsahec 内部安装包

`stage_tsahec.R` 从仓库中维护的模块生成标准 R 包目录。安装包采用独立
namespace，并把源码校验清单安装到包内。仓库 loader 和历史 audit 可照常读取。

构建脚本接受仓库根目录、新的包源码目录和来源资料目录。来源资料包含
`commit.txt`（原始模块的 Git commit）、`tree.tsv`（无表头的仓库相对路径和
Git blob ID 两列）及 `maintainer.dcf`（一个 `Maintainer:` 字段）。脚本逐个
核对纳入构建的原始模块。安装版路径适配单独记录在包内源码清单。

以下变量使用绝对路径。安装库需先具备 `DESCRIPTION` 声明的依赖。把包
安装到该独立库后，从仓库外的目录启动验收脚本。

```sh
Rscript --vanilla "$repo/scripts/package/stage_tsahec.R" "$repo" "$stage" "$source_metadata"
cd "$distribution"
R CMD build --no-build-vignettes "$stage"
R_LIBS_USER="$local_library" R CMD INSTALL --library="$local_library" tsahec_0.1.0.tar.gz
cd "$outside_repo"
Rscript --vanilla "$repo/tests/test_installed_tsahec.R" "$repo" "$local_library" "$new_audit"
```

最后一条命令先从 10 条保存的记录复现 Table 8，再实际执行一条已登记
seed 的 H1 调试 trial。它需要历史参照文件和同版本 R/依赖，并把结果写到
新目录。包的正式校准及验证准备仍要求原有资格检查和一个显式的既往 RNG
登记目录，可通过 R 选项 `tsahec.rng_registry_root` 指定。
