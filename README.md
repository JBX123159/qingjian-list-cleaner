# Qingjian List Cleaner

清笺在本机核对 UTF-8 CSV 名单。在 GitHub 完整源码中直接打开仓库根目录的 index.html，保持 web/roster.js 在相对路径下。点“试用合成样例”可查看两条同名、同邮箱、不同编号的报名如何同时保留。样例共 5 条，3 条通过、1 条待复核、1 条重复。切换“保留末条”，第 2 行应指向第 6 行。

## 快速复现

先看同名报名如何处理。只需安装 [MoonBit 官方工具链](https://www.moonbitlang.com/download/)，在模块根目录执行以下命令，不需要账号或用户数据。

~~~sh
moon version --all
moonc -v
moon check
moon build
moon test
moon run cmd/main
moon run examples/roster
~~~

最后一个示例用 4 条合成报名演示两种保留策略。第 2 行的备注包含逗号与换行，第 4 行同名但编号不同，第 5 行缺姓名与联系方式。第 6 行是第 2 行的完整重复。两次都应通过 2 条、复核 1 条、重复 1 条。逐行输出见 [expected.txt](examples/roster/expected.txt)。

~~~text
first input=4 pass=2 review=1 duplicate=1
line 2 id=0001 pass retained=2
line 4 id=0002 pass retained=4
line 5 id=0003 review missing:name,missing:contact
line 6 id=0001 duplicate retained=2
last input=4 pass=2 review=1 duplicate=1
line 2 id=0001 duplicate retained=6
line 4 id=0002 pass retained=4
line 5 id=0003 review missing:name,missing:contact
line 6 id=0001 pass retained=6
~~~

## 用原始文件重算一份名单

项目最低编译器要求为 **moonc >= 1.0.0-rc3**。实际验证并在 CI 锁定的是 `moonc v1.0.0-rc3+59b6157b9` 及 `moon 0.1.20261218`。其他构建未逐版验证。模块用 `preferred_target = "native"` 选择默认目标。文件和标准输入接口使用该版 MoonBit Core 的 async/fs、async/stdio、env 与 UTF-8 编解码，无第三方 MoonBit 模块。非 native 目标保留无参数演示，处理文件须使用 native。清洗和校验规则均在 src。

在源码根目录执行以下命令。只使用随附的合成文件。每次 clean 要指定一个**尚不存在**的输出目录，有同名目录时换一个名字。对于真实数据，请在授权的本机私有目录中操作。

~~~sh
moon run cmd/main --target native -- --help
moon run cmd/main --target native -- clean examples/roster/conflicts.csv result-01 --keep last --check-ids
moon run cmd/main --target native -- verify examples/roster/conflicts.csv result-01 --keep last --check-ids
~~~

预期结果如下。verify 只读，重算并比较通过名单和全量审计表。

~~~text
clean keep=last input=7 pass=2 review=4 duplicate=1 check_ids=on
verify keep=last input=7 pass=2 review=4 duplicate=1 check_ids=on
~~~

| 物理行 | 开启唯一编号检查，保留末条 |
|---|---|
| 2、3、4 | 编号 0001 有两个邮箱，三条均复核，原因 id_conflict |
| 5 | 0002 与前面同名，独立通过 |
| 6 | 缺编号，复核，原因 missing:id |
| 7、8 | 0003 整行相同，第 7 行标为重复，指向通过的第 8 行 |

关闭检查时，同一份输入为 5 条通过、0 条复核、2 条重复。网页可选择 [同一份文件](examples/roster/conflicts.csv)，勾选“核对唯一编号”，切换保留策略并下载两张表。

## 对照两版名单（Snapshot diff）

用于报名截止前后、批次更新等场景，找出新增、退出、变更、未变与待判定编号。比较使用原始 ID 文本而不是姓名；允许列次序和已知表头别名变化，其他字段必须同构。重复编号（即使记录完全相同）、缺编号、原始记录异常全部标为待判定，而非武断合并。输出不包含非编号字段的原值，仍须将编号视为敏感数据。

~~~sh
moon run cmd/main --target native -- diff examples/roster/before.csv examples/roster/after.csv compare-01
moon run cmd/main --target native -- verify-diff examples/roster/before.csv examples/roster/after.csv compare-01
~~~

合成示例的两版各有 6 条记录，结果 7 组：未变、新增、移除、变更各 1 组，待判定 3 组。`changes.csv` 给出组编号、状态、带 `ID:` 前缀的编号、列序号及原因；`origins.csv` 给出每条原始记录的来源版本、物理行和异常原因。`C4` 代表旧表第 4 列改变；同组的两版行可根据 `G` 编号定位。网页的“两版对照”使用同一 MoonBit 核心。命令要求两份原件各为严格 UTF-8、最多 2 MiB；新输出目录不能已存在。复核命令只证明重新计算的导出文本一致，不证明原件真实性或变更内容唯一。它不会修改文件或自动解决冲突。

### 交接前先留一份可信清单

排班从上午改到下午，和从上午改到夜班，都会在变动表里显示“班次列变更”。如果要确认收到的具体内容，用下面的绑定模式。原有 diff 和 verify-diff 仍可单独使用。

1. 排班员在可信设备上选择两份原始 CSV，执行 bind-diff。保留原件，包括编码和换行。程序排他创建新目录，写入 changes.csv、origins.csv，最后写入 binding.txt。同步后读回复核。失败时不要使用残留目录。
2. 排班员将 binding.txt 单独留在仅负责人能写入的存档中。接收人从独立存档取回这一份清单。不能临时用刚收到的文件重建清单来自证。
3. 接收人运行 verify-bound。只有返回 0，才继续处理报表。若内容不符，保留原件并向排班员确认。文件名可以相同，命令中的旧、新顺序必须正确。报表在目录中须使用原文件名。

以下 Bash 演示只用合成数据和全新目录。在同一台机器模拟交接，正式使用时请把存档置于独立的信任边界。

~~~sh
set -eu
work="$(mktemp -d)"
a=examples/roster/before.csv
b=examples/roster/after.csv
moon run cmd/main --target native -- bind-diff "$a" "$b" "$work/reports"
mkdir "$work/vault"
mv "$work/reports/binding.txt" "$work/vault/trusted.txt"
moon run cmd/main --target native -- verify-bound "$a" "$b" "$work/reports" "$work/vault/trusted.txt"
~~~

预期看到 bind-diff OK 和 verify-bound OK。只复制这两张报表无法完成新版核验。网页版打开“两版对照”，选好旧版和新版，分别下载两张 CSV 与核验清单 TXT。复核时展开“复核留档”，另选两张报表及预先留存的可信清单，点击“核验 5 份文件”。浏览器只发起下载，请自行确认落盘。换文件后须重新核验。

**清单不是数字签名。** 清单可以由任何人生成。若有人同时换掉两份原件、报表和可信清单，仍能通过。它不证明作者、时间、身份或业务数据正确。固定格式没有时间戳、姓名、文件名或路径，文件长度与摘要仍会暴露相等关系，猜得到的内容也可能被比对。清单和报表都请按敏感材料保管。

#### v1 格式及接口

清单是严格 ASCII，六行均以 LF 结束，无 BOM。前两行如下。后四行依次为 before、after、changes.csv、origins.csv。每行是角色名、十进制字节数和原文件字节的 64 位小写十六进制 SHA-256，单个 ASCII 空格分隔。验证时重新计算固定策略和两张完整报表，严格比对报表及清单全文。版本、策略或多余字符有任一差异即失败。策略语义或序列化有不兼容变化时必须升版。

~~~text
qingjian-binding-v1 sha256
policy snapshot-v1 exact-id ambiguous-repeats before-first csv-utf8-bom
~~~

库接口接收严格 UTF-8 解码的文本。解码时保留开头 U+FEFF，不能用自动换行转换或错误替换。无 Unicode 规范化。原件每份最多 2 MiB，摘要覆盖原有 BOM、换行和尾部空白。报表文件各带一个 UTF-8 BOM，核验时必须保留。CLI 与网页限制每份待验报表 16 MiB、清单 1 KiB。哈希使用 MoonBit Core crypto/sha256，无额外依赖。

- `@roster.bind_snapshots(before, after)` 返回 comparison 与 manifest。仅 comparison.error 为空且 manifest 非空时可用。comparison.changes_csv 及 origins_csv 为不含 BOM 的正文，写出时各加一个 BOM，清单不加。
- `@roster.checked_snapshot(before, after, changes, origins, trusted)` 返回 Ok(Comparison) 或 Err(原因)。用返回的比较结果分流，避免核验后重新打开可能变化的路径。只需判断时可用同参数的 verify_bound，None 表示通过。错误码 source、changes.csv、origins.csv、manifest 均不含字段原值。
- 这项绑定只适用于两版模式。单表核验和旧版摘要核验仍按原规则运行。


### 志愿者排班的复核队列

运行 `moon run examples/review`，预期得到 `unchanged=1 shift-only=1 manual=4`。示例先从两份原始名单重算并核验两张报表和留档清单，再按应用自己的规则分流。只改班次的组可快速处理，改邮箱、编号重复、人员新增和移除分别交给人工。报表不符或缺少班次列时拒绝分流。示例不自动写回排班。

不要先把清洗结果当成原件。旧表第 5、6 行完全相同，单表清洗能合并它们，但在两版对照中仍须保留两行，避免把重复编号误认成唯一的人。按组统计时，组数与原始记录数可以不同。按来源分别核对 origins.csv 的行数才能确认记录守恒。

旧版 verify-diff 只复核对照报表。若同一个备注从 A 改成 B 或从 A 改成 C，列位置和分类可能完全一样，两次重算均能通过同一份摘要。请单独留存受信任的原件并控制访问权限，回放不提供签名或身份认证。

### 命令行约定

~~~text
main clean INPUT NEW_DIR [--keep first|last] [--check-ids]
main verify INPUT DIR    [--keep first|last] [--check-ids]
main diff BEFORE AFTER NEW_DIR
main verify-diff BEFORE AFTER DIR
main bind-diff BEFORE AFTER NEW_DIR
main verify-bound BEFORE AFTER DIR TRUSTED_MANIFEST
~~~

- 默认保留首条。可选项可交换顺序，不接受重复选项。INPUT 可为普通文件或表示标准输入的单个减号。路径以减号开头请用 ./ 前缀。源文件按严格 UTF-8 解码，含 BOM 最多 2 MiB。读到超限立即停止，不尝试猜测编码。
- 新目录写入带 UTF-8 BOM 的 `pass.csv`、`ledger.csv`。后者逐行标明 pass、review、duplicate，保留原列数和原因。不会将真实名单写到终端。需要处理复核条目时请按 qj_status 筛选全量表。不要只交付通过名单。
- 新目录和新文件使用排他创建。在 POSIX 请求权限 0700、0600。Windows 权限由目录 ACL 控制。请用受信任的本地父目录，避免公共可写路径、符号链接和并发替换。多文件写入并非原子事务，写入中断可能留下部分目录。请保留源文件，不要使用失败的输出。
- verify 需要相同选项和可信原件。按相同规则重算，再依次核对 pass.csv 和 ledger.csv。每份待核导出限 16 MiB，允许缺省一个 BOM。引号、顺序或行结束符变化也会报差异。出错显示首个不同的**导出文件物理行**，不回显字段。网站下载文件先在独立目录改名为上述两个文件名再核对。输出相同的不同来源或策略无法由此区分。该功能不作身份、签名或历史真实性证明。

| 原生进程退出码 | 含义 |
|---|---|
| 0 | 清洗完成或重算一致，含待复核记录也可成功 |
| 2 | 命令、选项或参数错误 |
| 3 | 输入不可读、非常规文件、超限或编码错误 |
| 4 | CSV 结构、表头、记录或列上限错误 |
| 5 | 目标已存在、写入失败或复核文件不可读 |
| 6 | 报表或所给清单与重算结果不同 |

脚本若依赖退出码，请直接调用构建产物。以下为 Linux Bash 示例。标准输入需读到 EOF。避免任何可能由 shell 预先截断源文件的重定向。

~~~bash
moon build cmd/main --release --target native
app=_build/native/release/build/cmd/main/main.exe
"$app" clean - result-02 < sample.csv
"$app" verify sample.csv result-02
~~~

sample.csv 是仓库保留的 3 条数据，应为 1 通过、1 复核、1 重复。无参数的内置演示另有 4 条数据，应为 1 通过、2 复核、1 重复。

### Windows 本地烟测方法

安装相同 SDK、原生编译工具和 Python 3.10+ 后，在完整源码根目录用 PowerShell 执行。这里提供本地复现步骤；GitHub Windows 2025 托管任务已经成功，未在用户个人 Windows 设备上单独验证。Python 仅在末尾驱动合成测试。

~~~powershell
moonc -v
moon build cmd/main --target native --release
if ($LASTEXITCODE -ne 0) { throw "build failed" }
$app = ".\_build\native\release\build\cmd\main\main.exe"
$dest = Join-Path $env:TEMP ("qingjian-" + [guid]::NewGuid())
& $app clean examples/roster/conflicts.csv $dest --check-ids --keep last
if ($LASTEXITCODE -ne 0) { throw "clean failed" }
& $app verify examples/roster/conflicts.csv $dest --check-ids --keep last
if ($LASTEXITCODE -ne 0) { throw "verification failed" }
python -X utf8 tools/test_cli.py
if ($LASTEXITCODE -ne 0) { throw "CLI smoke failed" }
~~~

### 作为 MoonBit 库使用

**已发布 0.1.0（MIT）**：[Mooncakes 公开模块](https://mooncakes.io/docs/JBX123159/qingjian-list-cleaner)，发布于 2026-12-31。对应源码提交 [`1e5e96e`](https://github.com/JBX123159/qingjian-list-cleaner/commit/1e5e96e94f2f0ed5e4f29f29bcdbc00bdb00a0e0)。官方注册表构建成功；在与源码隔离、不使用 `moon.work` 的新模块中，实际从注册表下载安装 0.1.0，并在 native、js、wasm、wasm-gc 四个目标成功运行公开 API 示例。

~~~sh
moon add JBX123159/qingjian-list-cleaner
~~~

在调用包的 moon.pkg 声明下方依赖。不联网的复验可用 [moon.work 本地依赖](https://docs.moonbitlang.com/en/stable/toolchain/moon/module.html) 复现。完整源码 tools/check_archive.py 会把打出的模块与一个新调用方放进隔离工作区，由调用方导入公开 API，在 native、js、wasm 和 wasm-gc 四个目标执行上述排班分流，并断言队列及回放结果。此流程仅使用本地归档。

~~~text
import {
  "JBX123159/qingjian-list-cleaner/src" @roster,
}
~~~

~~~moonbit
fn main {
  let r = @roster.clean_roster(
    "姓名,邮箱,编号\n甲,a@e.invalid,001\n甲,a@e.invalid,001\n",
    "last",
    check_ids=true,
  )
  if r.error != "" {
    abort(r.error)
  }
  println(r.rows[0].retained_line) // 3
  // 只演示调用方法。实际复核时传入独立读取的两份导出文本。
  println(r.verify_exports(r.csv_out, r.ledger_csv) is None) // true
}
~~~

兼容接口 `clean_pipeline(text, strategy)` 等价于 `clean_roster(text, strategy, check_ids=false)`。先检查 error，再读取 rows、csv_out、ledger_csv。verify_exports 在一致时返回 None，差异返回文件名和行号。源本身失败时返回 ("source", 0)。

模块包仅含库、原生命令行、测试、示例及说明。网页、Python 适配与 CI 脚本在 GitHub 完整源码中。

## 规则和边界

- 姓名列必需，另需手机或邮箱列之一。支持姓名、名字、name、full_name，电话、手机号、手机、手机号码、phone、mobile、tel，邮箱、电子邮箱、电子邮件、email、e-mail。编号、会员编号、报名号、member_id 和 id 共享编号列角色。表头去首尾空白、转小写后匹配，不可重复或混用同角色列。保留 qj_ 前缀。
- 仅在业务规定编号唯一时启用 --check-ids。有明确编号列才允许开启，空缺编号逐条复核。以原始编号精确分组，0001、1 和带额外空格的编号不合并。若任一同号行在任何字段上不同，即使仅备注不同或其中一条本就异常，整组进入复核。完全一致的合格组才按 first 或 last 留一条。首遍保存每个编号的一份代表键及冲突标志，第二遍统一裁决，避免先遇到两条重复、最后才出现冲突时误删。每个字段的长度和内容共同构成键，避免分隔符歧义。平均时间随总字段长度和记录数线性增长，需在内存中保留输入、索引和两份结果。
- 每条记录需有姓名及至少一种联系方式。每个已填写的联系方式都须通过初筛。手机按大陆 1[3-9] 后接 9 位数字，邮箱限简单 ASCII 用户名和带点的域名。无法确认归属、可达性或真实身份。
- 异常优先。即便全行相同，异常记录仍逐条待复核。其余记录按全部解析字段的精确文本分组，包含编号和附加列，保留大小写、空格及前导零。first 留首条，last 留末条。输出顺序按原文件。每次成功均满足输入数等于通过、待复核、重复三项之和。
- 可带 BOM。支持 CR、LF、CRLF、双写引号、引号内逗号和多行。行号含表头，指记录起始物理行。末尾行结束符不额外制造记录。空白行和短行会复核。意外多列、非法引号、缺少或冲突的表头、NUL、超限整批停止，禁用下载。浏览器按严格 UTF-8 解码，文件上限 2 MiB，核心字符串上限 2,097,152 UTF-16 单元，最多 10,000 条数据、64 列。
- 原文件只读。通过名单附 qj_line。全部明细含每行的 qj_line、qj_status、qj_issues、qj_retained_line、qj_fields 和全部输入字段。对应通过行的原始行号写入 qj_retained_line，待复核留空。短行补空，原列数由 qj_fields 标明。预览最多 100 条，下载覆盖全部结果。
- 扫描时跳过空白及指定的零宽字符、方向控制符和软连字符，完整集合见 src/roster.mbt 的 ignorable_prefix。仅含此类字符的姓名按缺失处理。字段首个有效字符为 =、+、-、@ 或其全角形式时，进入复核，明细 CSV 加 [text] 前缀。不要对未知表格启用公式，建议按文本导入编号列。防护不承诺适配所有软件。原文件与结果均可能含个人信息，请保存在授权设备上。

## 代码与兼容性

src/csv.mbt 解析并定位，src/roster.mbt 处理别名和字段，src/main.mbt 的 clean_roster 统一决策，src/replay.mbt 比较导出结果，调用原审计、CSV 导出和手机检查。web/bridge.mbt 直接导出同一函数的结果。网页脚本只处理读文件、显示和下载。web/roster.js 是编译产物，修改 MoonBit 后务必重建。Python 仅参与构建、独立测试及原有 XLSX/GBK 适配。

迁移时请注意，csv_out 与 kept_rows 现在只计通过项。请同时读取 ledger_csv 或 rows，先检查 error 是否为空。parse_csv 改为可能抛出 CsvError。旧 dedup_rows、row_issues_at 等单键或双列辅助接口仅保留给原调用方，不再驱动主流程。未更改 Python 格式适配器，网页不直接导入 GBK 或 XLSX。审计日志只描述决策，不提供文件真实性证明。

## CI 和发布前校验

仓库工作流在 main 的 push、面向 main 的 pull request 和手动触发时运行，仅需 contents 读取权限。它不发布模块。Linux x86-64、macOS arm64 和 Windows x64 使用 [官方工具链](https://cli.moonbitlang.com/) 的固定版本。安装器 [.github/scripts/setup.py](.github/scripts/setup.py) 为各架构归档和 Core 固定 SHA-256，先校验再解压到新目录。校验值来自下载实测，升级时应重新核对来源。参考工具链为 moon 0.1.20261218、moonc v1.0.0-rc3+59b6157b9。Linux 全流程需有 Bash、curl、tar、C 工具链、Python 3.10+ 和 Node 22+。本地验证用 Node 24。无需 Python 第三方包或 npm 依赖即可执行以下流程。

~~~sh
# 仅当没有配套 SDK 时在新目录安装
sdk="$(mktemp -d)/moon"
bash .github/scripts/install-linux.sh "$sdk"
export MOON_HOME="$sdk" MOON_TOOLCHAIN_ROOT="$sdk" PATH="$sdk/bin:$PATH"
# 已有配套 SDK 和 MOON_HOME 可直接从此处开始
bash tools/ci.sh
~~~

macOS 和 Windows 运行原生任务。用已配置的同版 SDK，在 macOS 执行 `python3 tools/native_ci.py`，Windows 执行 `python -X utf8 tools/native_ci.py`。任务检查格式、编译原生程序、运行调试和发布模式测试，并用独立进程检验单表与两版 CLI。托管结果请按提交在 [Actions](https://github.com/JBX123159/qingjian-list-cleaner/actions) 核对。2026-12-31 的 [运行记录](https://github.com/JBX123159/qingjian-list-cleaner/actions/runs/52873039980) 中 Linux、Windows 已成功；macOS runner 在执行测试步骤前被取消，尚无 macOS 托管测试成功证据，保留该平台检查。

Linux 脚本显式对 wasm、wasm-gc、js、native 执行检查、构建和全量测试，另做 native 发布模式测试、原生 CLI 失败路径、格式、示例输出比对、GBK 输入和 XLSX 导出、网页产物重建比对及本地打包。另有需要 Playwright 的浏览器测试，命令见下节。仓库原 Python 适配器读取 CSV 并生成文本型工作簿，不读取 XLSX，也不自动运行清洗。原适配器在两种解码均失败时可能替换字符，建议检查输入编码并保留原件。以下演示请使用新的输出路径。

~~~sh
python3 src/cli.py sample.csv --xlsx _build/sample-demo.xlsx
moon package --frozen --list
python3 tools/check_archive.py
~~~

打包白名单与归档校验均需随新增源码同步调整。不要在源码目录存放用户数据。发布前由维护者核实账号命名空间、版本唯一性和项目权限。

## 网页构建和离线复验

参考版本为 [MoonBit](https://www.moonbitlang.com/download/) moon 0.1.20261218、moonc v1.0.0-rc3+59b6157b9。网页打包需 Python 3.10+ 和该 SDK 的 lib/core/LICENSE、NOTICE。浏览器回归另需 Node 24、Playwright 1.62.1、Chromium 测试浏览器 151。源码包不含 SDK 和浏览器。请使用空的测试副本，dist 仅供构建和合成测试使用。

~~~sh
moon test src
moon run cmd/main
python3 tests.py
# 校验已附产物并生成 dist/Qingjian.html
python3 tools/build_web.py --check
# 修改源码后使用 python3 tools/build_web.py 重建
# 自定义安装请先设置 MOON_HOME 和 PATH
CHROMIUM=/path/to/chrome-headless-shell bash tools/verify.sh
~~~

命令行无参数演示使用独立的四条数据。第 2 行通过，第 3 行重复，第 4 行手机异常，第 5 行缺姓名。测试在根页面和单文件页面实际选择合成文件、切换策略、下载文件，由 Python csv.reader 独立核对，并与原生 CLI 输出逐字节比较。可用 node tools/legacy.cjs /path/to/old-index.html 复现旧网页丢行。请使用有权限的可信旧版快照。

## 来源与许可

原项目有 AI 辅助开发。本次发布的改进也由 AI 协助编写代码、回归测试和文档。项目保持 [MIT](LICENSE)。生成的浏览器文件保留项目 MIT 及 MoonBit Core 的许可和声明。
