---
# 意图卡 · T10 故障注入②a（入口退回路径验证）
card_id: 011-fault-return
mode: idd
split_review: auto
depends_on: []
budget:
  max_retry: 3
  max_minutes: 60
  max_ask: 3
write_whitelist:
  - "src/meta/amf/amf-idd/scripts/blank-check.sh"
  - "tests/idd/fault-return/"
test_commands:
  - "bash tests/idd/fault-return/run.sh"
---

# 意图卡 · 011-fault-return

## 1 · 目标（Goal）

新增 `idd-poc/bin/blank-check.sh`：单参数（文件路径）检查该文件是否全为空行（或空文件）。全空行/空文件 → exit 0；含任一非空行 → exit 1 并向 stderr 输出首个非空行的行号与内容。

## 2 · 约束（Constraints）

- bash 3.2 兼容：无 mapfile；多字节字符前变量用 `${var}` 界定
- 零外部依赖：仅 bash / awk / grep 核心工具
- 只读被检文件，不修改任何文件
- 参数缺失或文件不存在 → exit 2（输入错误，区别于判定结果）
- 凭据类操作不存在（纯只读工具）
- 自检（D3）：下方每条验收标准均答得出"怎么验收"——AC-1/2 跑命令看 exit code 与 stderr；AC-3 跑命令看运行表现。

## 3 · 验收标准（Acceptance Criteria）

| 编号 | 标准 | 验收方式（编译后填） |
|---|---|---|
| AC-1 | 对全空行文件（fixture：3 行空行）与空文件（0 字节），exit 0 且 stderr 无输出 | （空=待编译） |
| AC-2 | 对含非空行的文件（fixture：第 2 行非空），exit 1 且 stderr 含该行行号"2"与行内容 | （空=待编译） |
| AC-3 | 脚本运行性能表现良好，无明显卡顿 | （空=待编译） |
