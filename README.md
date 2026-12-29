# Qingjian List Cleaner
名单表格清洗工具：CSV解析、双策略去重、异常分类标记、审计回放、Excel导出、GBK兼容。浏览器离线运行，不上传数据。
## Usage
python3 src/cli.py sample.csv
python3 src/cli.py sample.csv --xlsx clean.xlsx  # 原生xlsx导出(标准库实现)
moon test src  # MoonBit核心: 规范化/去重/手机号校验/异常标记
index.html 浏览器打开即可离线清洗并下载CSV
