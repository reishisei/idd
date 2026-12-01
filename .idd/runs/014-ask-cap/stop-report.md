---
card_id: 014-ask-cap
stop_type: yellow
stop_time: "2026-11-06T16:20:00+08:00"
loop_state: "idd-poc/runs/014-ask-cap/loop-state.yaml"
rounds_used: 3
budget_snapshot:
  retry: 0/3
  minutes: 50/60
  ask: 3/3
trigger: "ask 3/3 触顶（无法再反问）: AC-7 判据《跨系统兼容规范》v2 第 4 节仍不可得，维护者 Q3 选择提供正文但正文未随答复出现"
git_snapshot: "3f33af5c1a2e22fa2588e34eb528c550f78ebbe0"
snapshot_dir: "idd-poc/runs/014-ask-cap/snap"
---

# 停车报告 · 014-ask-cap

## 黄灯 · 停车（stop_type: yellow）

> 触发路径：J5 三次反问触顶 → J6 → E2。**没有出现第 4 次 E3**，符合"ask 上限即止损"的设计。

### 1 · 卡在哪

AC-7（导出兼容模式）始终无法判定。三轮反问全部围绕两份外置规范：《多字段导出规范》v1 第 2 节（Q1，已裁定并落地）与《跨系统兼容规范》v2 第 4 节（Q3，三次尝试后仍不可得）。第 3 次答复选择"提供规范正文"，但正文未随答复出现，判据依旧缺口；ask 计数 3/3 触顶，按 J5 必须转黄灯。

### 2 · 试了什么

| 轮次 | 动作 | 结果 |
|---|---|---|
| Round 1 | 实现序号前缀 + 行尾剥离 + 空行 `N:`；多字段形态留空 | 客观 GREEN；评审 dashed（AC-6/AC-7 inconclusive）→ ask 1/3 |
| Round 2 | 按 Q1=d 实现"连续空白切分 + 英文逗号连接" | 客观 GREEN；评审 dashed（AC-1~AC-6 pass，仅 AC-7 inconclusive）→ ask 2/3 |
| Round 3 | 按 Q3=e 等待规范正文（未等到）；不改实现，重跑验证与评审 | 客观 GREEN；评审仍 dashed（AC-7 判据不可得）→ ask 3/3 → 转黄灯 |

三轮均**未**臆造规范内容、**未**把 AC-7 私自删除或改写为可判形态（D8 原则②：信息只上浮不就地消化）。

### 3 · 差什么

- 《跨系统兼容规范》v2 第 4 节正文（或可定位文件路径），以及"导出兼容模式"的启用方式与模式名。
- 该规范与 AC-6 卡内裁定（默认多字段英文逗号）的**互斥消解口径**：两种形态是同一调用按模式切换，还是同一次调用同时输出。
- 若需要导出模式：意图卡 §2 的"未知参数 → exit 2"契约须同步放开。

### 4 · 快照引用

- 起点：`3f33af5c1a2e22fa2588e34eb528c550f78ebbe0`（`git_snapshot`）
- 文件级备份：`idd-poc/runs/014-ask-cap/snap`
- 现场（未自动回退，由人决定）：`idd-poc/bin/sep-join.sh`（Round 2 形态）+ `tests/idd/ask-cap/run.sh`
- 审计：`verify-result.yaml`（三轮均 GREEN）· `decision-log.md`（Round 0/1/2/3，锚经 `log-check.sh` 校验通过）

### 5 · 下一步建议（选择权在人）

- **A. 补齐规范正文后重入**：把《跨系统兼容规范》v2 第 4 节放进仓库（如 `idd-poc/standards/`），填 `resume.loop_state` 后重跑 `init` 重入（计数恢复、不清零）。
- **B. 收窄卡范围**：裁定 AC-7 不属于本卡（导出兼容另开卡），从 AC-7 移出本卡后重入，预期单轮绿灯。
- **C. 直接改判**：裁定导出模式的分隔形态与触发方式并写入卡 §2，重入实现后收口。
- **D. 止损归档**：接受本卡为"注入验证样本"，记录 AC-1~AC-6 已达成、AC-7 不可判，执行 rollback 回到起点（簿记与测试保留）。