---
# 意图卡 · T11 自举（IDD 承接自己的第二个需求）
card_id: 013-log-check
mode: idd
split_review: auto
depends_on: []
budget:
  max_retry: 3
  max_minutes: 60
  max_ask: 3
write_whitelist:
  - "src/meta/amf/amf-idd/scripts/log-check.sh"
  - "tests/idd/log-check/"
  - "src/meta/amf/amf-idd/templates/decision-log.md"
test_commands:
  - "bash tests/idd/log-check/run.sh"
---

# 意图卡 · 013-log-check

## 1 · 目标（Goal）

新增决策日志 Round 锚校验器 `idd-poc/bin/log-check.sh`，并在决策日志模板 `idd-poc/templates/decision-log.md` 落定 Round 块机读锚约定：每个 `## Round N` 标题行下一行写机读锚 `<!-- round:N outcome:O -->`。校验器读一份决策日志与对应 loop-state.yaml，对全部 Round 块做机器校验（锚齐、字段齐、round 号合法、outcome 枚举合法），使"日志可还原、Round 号与状态机一致"从注释提醒升级为可判定契约。

## 2 · 约束（Constraints）

- bash 3.2 兼容：无 mapfile；多字节字符前变量用 ${var} 界定
- 零外部依赖：仅 bash / awk / grep / sed 核心工具
- 锚格式（本卡落定的约定）：紧跟 `## Round N · ...` 标题行的下一行，形如 `<!-- round:2 outcome:stop-dashed -->`；outcome 枚举与"结果"字段一致：continue | retry | ask | stop-yellow | stop-dashed | green
- round 号合法性：锚序列非降；相邻块差 ∈ {0, 1}（0 = 同号续块，对应重入续跑形态，如"Round 2 · 续"）；日志内最大 round 号 ≤ loop-state.yaml 的 round 值
- 校验项：①每个 `## Round` 标题块有锚 ②锚 round 号合法（上述规则）③outcome 枚举合法 ④四字段齐（时间/决定/依据/结果）
- 错误处理：中文输出到 stderr，收集全部问题后统一逐条输出；任一命中 exit 1，全过 exit 0 且零输出
- 调用形态：`log-check.sh <decision-log.md> <loop-state.yaml>`；两参数缺一或文件不存在 → 中文用法错误 exit 2
- 历史 run 日志（001/010/011/012）不含锚属预期：是否补锚为上浮决策，不在本卡范围（白名单不含 runs/）
- 自检（D3）：下方每条验收标准均答得出"怎么验收"——AC-1/2/3 对 fixture 跑校验器看 exit code 与 stderr；AC-4 grep 模板文件

## 3 · 验收标准（Acceptance Criteria）

| 编号 | 标准 | 验收方式（编译后填） |
|---|---|---|
| AC-1 | 合规日志通过：锚齐、四字段齐、round 序列非降且差 ∈ {0,1}、max ≤ state round、outcome 枚举合法 → exit 0 且 stdout/stderr 零输出 | test: TD-001 |
| AC-2 | round 号越界可检出：锚 round 超出 loop-state round（如日志 Round 5 > state round 3），或相邻块跳号（如 2→4）→ exit 1，stderr 指明违规 Round 号 | test: TD-002 |
| AC-3 | 缺件可检出：某 Round 块缺锚、或缺任一四字段、或 outcome 非法枚举 → exit 1，stderr 中文指明缺什么（含 Round 号定位） | test: TD-003 |
| AC-4 | 模板落定锚约定：decision-log.md 模板骨架含锚样例行（`<!-- round:N outcome:O -->` 形态）与 outcome 枚举说明 | test: TD-004 |
