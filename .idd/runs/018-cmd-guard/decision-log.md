# 决策日志 · 018-cmd-guard

| 项 | 值 |
|---|---|
| card_id | 018-cmd-guard |
| intent_card | idd-poc/intents/018-cmd-guard.md |
| loop_state | idd-poc/runs/018-cmd-guard/loop-state.yaml |
| git_snapshot | 3f33af5c1a2e22fa2588e34eb528c550f78ebbe0 |
| started_at | 2026-11-10（详见 loop-state.started_at） |

---

## Round 0 · 点火（评估集编译 + init）
<!-- round:0 outcome:continue -->
- **时间**：2026-11-10（P0.4–P0.6）
- **决定**：评估集编译 7 AC 全 test 类（无 semantic 片）：编 `tests/idd/cmd-guard/run.sh` 七场景 TD-001..TD-007（放行路径 / 拒绝路径 / 元字符 / run 执行与透传 / audit 记录 / verifier 真实拦截 / 悬空引用），fixture 运行时派生（mktemp -d + trap 清理，跑后零残留）；RED 判定性红（7/7 失败且无测试自身错误）；AC↔TD 一一对应，closed 无孤儿。`split_review: ask` → 已向人展示 eval-set 摘要 + 预算（3 retry / 90min / 3 ask），人回复「点火 018」后执行 P0.6 init。
- **依据**：eval-compile.md 七步；意图卡约束 R1–R7 与 AC-1..AC-7；`loop-state.sh init` 落起点快照 3 文件（非 idd 的既有未提交改动，交叉豁免）。
- **结果**：continue

## Round 1 · 执行·验证·绿灯收束
<!-- round:1 outcome:green -->
- **时间**：2026-11-10（R.1/R.2/R.3/R.4/R.5/J2/E1）
- **决定**：R.1 内层拆解为四件：①策略文件（单一源）②守卫脚本（唯一通道）③verifier 接入 run 通道 + 记录字段 ④协议 §0.3 落文 + §8 局限改写。R.2 改动：新建 `idd-poc/bin/cmd-guard.sh`（入参 → 元字符 → deny → allow 首条 → default-deny；check exit 1 / run exit 126 / 入参或策略错 exit 2；--log 追加固定字段）；新建 `idd-poc/orchestrator/command-whitelist.txt`（11 条：9 allow + 2 deny）；`verify-objective.sh` 测试命令改经 `cmd-guard run --log runs/<card>/cmd-audit.log --`，按 log 行位移取 rule/denied 并落 `verify-result.yaml`；`protocol.md` 新增 §0.3、§8 首项改为「协议层强制 + 脚本级拦截」并删去禁用字面。R.3 客观 GREEN（tests 1/1、whitelist pass changed=0 violations=0 preexisting_exempt=3）。R.4 spawn 独立评审（Explore 只读，不给本日志、不给执行旁白）：**green**——7 条 AC 逐条独立实跑复现，traceability closed，无 uncovered/orphan。R.5 CONTINUE（retry 0/3、elapsed 10min/90min）。J2 双绿 → E1 finish。
- **依据**：`verify-result.yaml` verdict GREEN exit 0（测试命令经 run 通道 exit 0 rule=test-runner denied=false）；`review-verdict.yaml` round=1 / review_verdict: green / traceability closed；协议 R.6 判定表 J2。
- **结果**：green（E1：round=1 · retry 0/3 · ask 0/3 · elapsed 10min；交付包=意图卡+eval-set+测试+守卫+策略+verifier 接入+协议 §0.3+verify-result+review-verdict+本日志；不自动 commit/push）

### Round 1 · 口径细化与上浮（两项，均未私改契约）
<!-- round:1 outcome:green -->
- **① 前缀语义细化（已实现，需人追认）**：卡内 R3 写「prefix 之后为串尾或空白字符（token 边界）」，而 AC-1 ⑤ 要求运行时枚举全部既有卡命令（形如 `bash tests/...`）均判 test-runner 放行——后者在 token 边界口径下永远不可能成立（`bash tests/` 之后必是路径字符）。实现取「尾斜杠 prefix 视为目录前缀，命中即成立；其余 prefix 仍要求 token 边界」。该细化同时写进 `cmd-guard.sh` 注释与 protocol §0.3，但**未就地改卡**（改卡=改契约，属人的权）。
- **② 测试自身缺陷修正（R.2 允许）**：TD-005 行 3 断言原写 `*" ... exit=7 "` 缺尾部 `*`，而行 3 在 `exit=7` 之后还有 `cmd=` 内容，按行尾匹配恒假；已补 `*`。属评估集编译期笔误，不改变判定语义（行尾 cmd 另有一条独立断言覆盖）。
- **上浮**：①为**卡片约束与 AC 的互斥**（评审独立指出同一冲突，判 AC 已满足、不构成重修），交人裁定后续卡文本口径（备选：R3 补一句「尾斜杠 prefix 按目录前缀命中」/ AC-1 ⑤ 改口径 / 维持现状）。本卡后续若复用该前缀语义，须以此口径为准。
- **裁定落地（人已拍板）**：维持现状并补卡文本——卡 §2 R3 追加「以 `/` 结尾的 `prefix` 视为目录前缀，起首即命中」，protocol §0.3 前缀条目同步同句；AC-1..AC-7 判定不变（补充后重跑评估集与客观验证，仍 GREEN）。

<!-- 之后每轮复制一个 Round 块追加，Round 号 = loop-state 轮次计数，两处必须一致 -->