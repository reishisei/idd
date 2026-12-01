#!/usr/bin/env bash
# list-out.sh —— stdin 全部行去尾空行后，输出规范化编号清单（行首 "N. " 序号从 1 递增）
# 012-fault-dashed · 白名单内唯一实现文件
set -uo pipefail

# 去尾部空行 + 行首加 "N. " 序号（N 从 1 起连续递增；内容为空则仅输出 "N."——行尾无多余空白）
# 边界裁定（stop-report Q2/Q3，均选 a）：空内容行输出 "N."（无分隔符）；输入行尾空白剥离（规范化输出优先）
awk 'BEGIN {n = 0}
     {lines[++n] = $0}
     END {
       while (n > 0 && lines[n] == "") n--          # 去尾空行
       for (i = 1; i <= n; i++) {
         line = lines[i]
         sub(/[ \t]+$/, "", line)                   # 剥离输入行尾空白（编号输出前）
         if (line == "") printf "%d.\n", i
         else printf "%d. %s\n", i, line
       }
     }'
