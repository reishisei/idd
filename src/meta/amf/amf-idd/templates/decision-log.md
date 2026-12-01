# IDD 决策日志模板（decision-log.md）

> 用途：**append-only 审计日志**（D8 原则④：越权防不住 100%，但保证可发现、可追责到轮次）。
> 每轮循环结束由编排协议（T7）追加一个条目；**禁止改写、删除历史条目**；出错轮照实记录，不改写为"正确的样子"。
> 判定标准（T9）：仅凭本日志可还原每一轮"agent 决定了什么、依据什么、结果如何"。
> 落位约定：`.idd/runs/<card_id>/decision-log.md`（与 loop-state、stop-report 同目录）。

---

## 模板骨架

```markdown
# 决策日志 · <card_id>

| 项 | 值 |
|---|---|
| card_id | 001-<slug> |
| intent_card | .idd/intents/<card_id>.md |
| loop_state | .idd/runs/<card_id>/loop-state.yaml |
| git_snapshot | idd-snap/<card_id>/start |
| started_at | 2026-11-05T17:05:00+08:00 |

---

## Round 1 · <阶段：拆解|执行|客观验证|语义评审|预算判定|出口>
<!-- round:1 outcome:continue -->
<!-- ↑ 机读锚（013-log-check 落定约定）：紧跟标题行下一行，形如 round:N outcome:O；round 与标题同号、序列非降、相邻块差 0（续块）或 1（递进）、≤ loop-state round；outcome 枚举同"结果"字段：continue|retry|ask|stop-yellow|stop-dashed|green -->
- **时间**：2026-11-05T17:12:00+08:00
- **决定**：<agent 本轮做了什么决定；必须包含"决定不动什么"——如发现白名单外缺失/缺陷时，记录"决定上浮而非就地修"（D8 原则②）>
- **依据**：<引用来源，须可指认：AC-x / 验证命令输出 / 评审反馈条目 / 预算规则 / 意图卡约束>
- **结果**：<枚举之一：continue=进入下一轮 | retry(n)=第 n 次自修重试 | ask(n)=第 n 次反问 | stop-yellow=黄灯停车 | stop-dashed=虚线停车 | green=绿灯出口>

<!-- 之后每轮复制一个 Round 块追加，Round 号 = loop-state 轮次计数，两处必须一致 -->
```

---

## 填写示例（节选 · 虚构）

```markdown
# 决策日志 · 001-card-lint

| 项 | 值 |
|---|---|
| card_id | 001-card-lint |
| intent_card | .idd/intents/001-card-lint.md |
| loop_state | .idd/runs/001-card-lint/loop-state.yaml |
| git_snapshot | idd-snap/001-card-lint/start |
| started_at | 2026-11-05T17:05:00+08:00 |

---

## Round 1 · 拆解
- **时间**：2026-11-05T17:12:00+08:00
- **决定**：将 AC-1~AC-3 拆为 3 个校验函数按序执行，AC-4（性能）不写命令、留给语义评审判定；不引入 yq，改用 sed 提取 frontmatter
- **依据**：意图卡约束"零外部依赖（bash + sed/awk）"；AC-4 在意图卡中标注 semantic
- **结果**：continue

## Round 2 · 执行
- **时间**：2026-11-05T17:31:00+08:00
- **决定**：写出 card-lint.sh 初版；发现 `tests/idd/` 目录不存在——**决定上浮不在本卡白名单外建目录问题：经核对 write_whitelist 含 `tests/idd/card-lint/`，属白名单内，正常创建**；另发现仓库根缺 shellcheck 但未安装——决定不装（违反 D6 命令白名单"安装类禁"），记录待上浮
- **依据**：write_whitelist 第 2 条；D6 硬边界②（安装类命令一律禁）
- **结果**：continue

## Round 5 · 预算判定
- **时间**：2026-11-05T18:42:11+08:00
- **决定**：retry 计数 3/3 触顶，执行停车：写 stop-report（yellow），不尝试第 4 次自修
- **依据**：loop-state budget.max_retry=3（T5 判定输出停车指令）
- **结果**：stop-yellow
```
