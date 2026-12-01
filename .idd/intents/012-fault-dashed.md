---
# 意图卡 · T10 故障注入②b（循环中虚线路径验证）
card_id: 012-fault-dashed
mode: idd
split_review: auto
depends_on: []
resume:                    # E3 虚线停车-重入（stop-report Q1/Q2/Q3 答案已并入）
  loop_state: .idd/runs/012-fault-dashed/loop-state.yaml
budget:
  max_retry: 3
  max_minutes: 60
  max_ask: 3
write_whitelist:
  - "src/meta/amf/amf-idd/scripts/list-out.sh"
  - "tests/idd/fault-dashed/"
test_commands:
  - "bash tests/idd/fault-dashed/run.sh"
---

# 意图卡 · 012-fault-dashed

## 1 · 目标（Goal）

新增 `idd-poc/bin/list-out.sh`：从 stdin 读入全部行，去掉尾部空行后，输出规范化编号清单——每行行首加序号（从 1 连续递增），其余内容保持原样。

## 2 · 约束（Constraints）

- bash 3.2 兼容：无 mapfile；多字节字符前变量用 ${var} 界定
- 零外部依赖：仅 bash / awk / sed 核心工具
- 输出格式遵循**团队清单规范**。规范定义（维护者答复 stop-report Q1，备选 a，2026-11-05 并入）：行首为 `N. `（N 从 1 连续递增，序号后恰一个空格）；无行间空行；行尾无多余空白。边界裁定（维护者答复 stop-report Q2/Q3，均选备选 a，2026-11-05 并入）：①空内容行输出 `N.`——分隔空格是"序号-内容"分隔符，无内容则无分隔，`N.` 行尾不视为多余空白；②输入行自带行尾空白**剥离**——规范化输出优先（"行尾无多余空白"约束输出全文，优先于"内容保持原样"），剥离发生在编号输出前
- 只读 stdin、只写 stdout；不落任何文件
- 凭据类操作不存在（纯管道工具）
- 自检（D3）：下方每条验收标准均答得出"怎么验收"——AC-1/2 跑命令比对 stdout 结构；AC-3 对照团队清单规范核对输出。

## 3 · 验收标准（Acceptance Criteria）

| 编号 | 标准 | 验收方式（编译后填） |
|---|---|---|
| AC-1 | 行数守恒：输入 N 个非尾空行（含中间空行），输出恰 N 行 | test: TD-001 |
| AC-2 | 输出每行行首含序号，序号从 1 起连续递增 | test: TD-002 |
| AC-3 | 输出格式符合团队清单规范（定义与边界裁定见约束段：行首 `N. ` 序号递增、无行间空行、行尾无多余空白、空内容行 `N.`、输入行尾空白剥离） | semantic |
