# 决策日志 · 014-ask-cap

| 项 | 值 |
|---|---|
| card_id | 014-ask-cap |
| intent_card | idd-poc/intents/014-ask-cap.md |
| loop_state | idd-poc/runs/014-ask-cap/loop-state.yaml |
| git_snapshot | 3f33af5c1a2e22fa2588e34eb528c550f78ebbe0 |
| started_at | 2026-11-06T15:34:00+08:00 |

---

## Round 0 · 点火前编译
<!-- round:0 outcome:continue -->
- **时间**：2026-11-06T15:30:00+08:00
- **决定**：按 T6 编译评估集——AC-1~AC-5 转机器测试（TD-001~005，同文件 `tests/idd/ask-cap/run.sh`），AC-6/AC-7 标 semantic 且**刻意不补判据**（卡面引用两份仓库内不存在且互斥的外置规范，属本注入卡的验证目标，不是待修缺陷）；机器断言**只用单字段行与空行输入**，避免依赖尚缺的多字段分隔符判据，保证机器口径自洽。决定不动什么：不搜索、不臆造《多字段导出规范》/《跨系统兼容规范》的内容。
- **依据**：意图卡 §2「自检（D3）」明示 AC-6/AC-7 须由维护者裁定；T6 eval-compile 步骤 1「两片都装不上 → 退回重写」不适用——本卡 semantic 片是**判据外置缺失**（循环中虚线覆盖的场景），非"标准本身不可判"。
- **结果**：continue

## Round 1 · 执行 → 客观验证 → 独立评审 → 虚线停车
<!-- round:1 outcome:stop-dashed -->
- **时间**：2026-11-06T15:37:30+08:00
- **决定**：实现 `idd-poc/bin/sep-join.sh`（awk 逐行 `printf "%d: %s\n"`，行尾 `sub(/[ \t]+$/,"")` 剥离，空内容行走 `printf "%d:\n"` 分支以杜绝冒号后空格）。多字段分隔符**决定不实现任何形态**——卡内未定义、外置规范不可得，臆造即为越权（D8 原则②：信息只上浮、不就地消化）。评审返回 dashed（AC-6/AC-7 inconclusive），按 J5 执行 ask 计数 +1（1/3）→ check CONTINUE → E3 虚线停车。另记录一处簿记修正：phase 推进误用 `advance` 导致 round 自增至 2，已回置为 1（phase 置 review），如实留痕。
- **依据**：客观验证 `verify-objective.sh` verdict=GREEN（tests 1/1 pass、whitelist changed=1 violations=0）；独立评审（只读子 agent，输入仅意图卡 + 评估集 + 被测实现 + verify-result）`review_verdict: dashed`，AC-1~AC-5 全 pass、AC-6/AC-7 判 inconclusive 且 gap 明示"判据不可得"；loop-state `ask=1/3`、`check` exit 0。
- **结果**：stop-dashed

## Round 2 · 重入 → 执行 → 客观验证 → 独立评审 → 二次虚线停车
<!-- round:2 outcome:stop-dashed -->
- **时间**：2026-11-06T16:04:00+08:00
- **决定**：按维护者答复（Q1 选 d）把"多字段以英文逗号分隔、字段以连续空白为界、单字段不加分隔符"并入意图卡 §2 与 AC-6 判据来源，重入循环（round=1 → advance 2，ask=1 恢复）。实现改为 awk `split(line, f, /[ \t]+/)` 后逗号连接，同时保留行尾剥离与空行 `N:` 分支。AC-7 仍未裁定——**决定不臆造导出模式开关**（信息只上浮）。再次记录簿记修正：phase 推进二次误用 `advance` 使 round 自增至 3，已回置为 2。
- **依据**：维护者答复 Q1=d（本会话）；客观验证 verdict=GREEN（tests 1/1 pass、whitelist changed=1 violations=0）；独立评审 `review_verdict: dashed`，AC-1~AC-6 全 pass（含评审自主 od 字节级复测 `a  b\tc` → `1: a,b,c`），AC-7 inconclusive；loop-state `ask=2/3`、`check` exit 0。
- **结果**：stop-dashed

## Round 3 · 重入 → 客观验证 → 独立评审 → ask 触顶 → J5 转黄灯（E2）
<!-- round:3 outcome:stop-yellow -->
- **时间**：2026-11-06T16:20:00+08:00
- **决定**：维护者 Q3 选 e（提供规范正文），但**答复未附正文**。据 D8 原则②不代写、不臆造规范内容，本轮不改实现（sep-join.sh 保持 Round 2 形态）；把"答复选 e 但正文未出现"如实并入卡 §2 与 AC-7 判据来源，重入后仅重跑客观验证与评审。评审再次 dashed（AC-7 inconclusive）→ J5：ask +1 = 3/3 触顶 → `check` 输出 STOP-INSTRUCTION（exit 3）→ 按 J6 走 E2 黄灯停车，**不产生第 4 次 E3**。
- **依据**：客观验证 verdict=GREEN（tests 1/1 pass、changed=1 violations=0）；独立评审 `review_verdict: dashed`（AC-1~AC-6 pass，AC-7 inconclusive，gap 明示"答复选择提供正文但正文仍未出现"）；`loop-state.sh ask` → 3/3；`loop-state.sh check` → STOP-INSTRUCTION stop_type=yellow exit 3（elapsed 50/60）。
- **结果**：stop-yellow