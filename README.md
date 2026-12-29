# Qingjian List Cleaner

名单表格清洗工具，**MoonBit 为主实现**：CSV 解析、双策略去重、异常分类标记、审计日志、CSV 导出全部在 MoonBit 中完成并可直接运行演示。Python 仅作 xlsx 导出与 GBK 解码适配，网页版为离线演示壳。

## 功能矩阵

| 功能 | MoonBit (`src/*.mbt`) | Python 适配 (`src/cli.py`) | 网页演示 (`index.html`) |
|---|---|---|---|
| CSV 解析（含引号字段） | ✅ `csv.mbt` | 仅读入转 xlsx | 简单逗号切分 |
| 双策略去重 first/last | ✅ `clean.mbt` | — | 仅 first |
| 异常标记 missing/bad_phone | ✅ `clean.mbt` | — | ✅ |
| 审计日志与回放 | ✅ `audit.mbt` | — | — |
| CSV 导出（引号转义） | ✅ `export.mbt` | — | ✅ 下载 |
| xlsx 导出 / GBK 解码 | — | ✅ `export.py` | — |

## 安装

安装 MoonBit 工具链：https://www.moonbitlang.com/download （`moon` 命令可用即可）。Python 适配只需 Python 3 标准库。

## 运行与测试

```bash
moon test src      # MoonBit 单元测试（解析/去重/异常/审计/导出/流水线）
moon run cmd/main  # 完整清洗流水线演示（内置 sample 同形数据）
python3 tests.py   # Python 适配测试（xlsx + GBK）
python3 src/cli.py sample.csv --xlsx clean.xlsx  # xlsx 导出适配
```

`moon run cmd/main` 预期输出：

```
== cleaned CSV ==
name,phone
a,13800000000
b,123
,13900000000

== anomalies ==
row 3: bad_phone
row 4: missing:name
== audit ==
parse: 4 data rows
strategy: first
drop: row 2 duplicate key a
anomaly: row 3: bad_phone
anomaly: row 4: missing:name
export: 3 rows kept, 1 dropped
input=4 kept=3
```

输入样例见 `sample.csv`（`name,phone` 两列，含重复行与坏手机号）。

## 架构

```
CSV 文本 ── parse_csv (csv.mbt)
        ── dedup_rows first/last (clean.mbt) ── dropped 记录
        ── anomaly_report (clean.mbt)       ── missing:name / missing:phone / bad_phone
        ── audit_log 全程记录 (audit.mbt)    ── 可回放每一步决策
        ── to_csv (export.mbt)
入口: clean_pipeline (main.mbt) / cmd/main 演示
适配: src/cli.py + src/export.py 仅做 GBK 解码与 xlsx 导出
演示壳: index.html 离线打开，不上传数据（简单切分，非主实现）
```

去重键为 `name` 列（无此列时用第一列），键做 trim + 小写规范化；`first` 保留首次出现，`last` 保留最后一次。异常行不删除、只标记，审计日志记录解析行数、策略、每行丢弃原因、异常与导出统计。

## AI 辅助说明

本项目在 AI 辅助下开发：功能设计、代码与测试由参赛者与 AI 协作完成，参赛者负责需求定义、验收标准与最终验证（`moon test` / `moon run` 输出如上，可复现）。代码为原创实现，非移植他人项目。

## 许可证

MIT，见 [LICENSE](LICENSE)。
