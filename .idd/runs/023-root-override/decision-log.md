# 决策日志 · 023-root-override

| 项 | 值 |
|---|---|
| card_id | 023-root-override |
| intent_card | .idd/intents/023-root-override.md |
| loop_state | .idd/runs/023-root-override/loop-state.yaml |
| git_snapshot | 472a51c4b1ea0c47e119597952b335e069b8c5bf |
| started_at | 2026-11-13（详见 loop-state.started_at） |

---

## Round 0 · 点火（评估集编译 + init）
<!-- round:0 outcome:continue -->
- **时间**：2026-11-13（P0.4–P0.6）
- **决定**：评估集编译 4 AC（AC-1 六套件回归豁免 TD-001..006；AC-2/AC-3/AC-4 各 1 条 test 断言 TD-007/008/009），落 `tests/idd/root-override/run.sh` 十场景 S1–S10（mktemp 夹具仓 R = git init + 1 commit + 夹具卡 + tests/probe.sh，对引擎仓只读）；RED 判定性红（16 断言起点红且无测试自身错误）；AC↔TD 一一对应。`split_review: ask` → 已向人展示卡 + eval-set 摘要 + 预算（3/90min/3），人回复「点火」后执行 P0.6 init（起点 HEAD=472a51c4，快照 13 文件）。
- **依据**：eval-compile.md 七步；意图卡 §2 R1–R5 与 AC-1..AC-4。
- **结果**：continue

## Round 1 · 执行·验证·评审
<!-- round:1 outcome:green -->
- **时间**：2026-11-13（R.1/R.2/R.3/R.4/R.5/J2/E1）
- **拆解（R.1）**：四脚本同型改造，各脚本内联同一段「执行根解析」（引擎无共享库文件，跨脚本抽公共源属卡外新文件，不走）：
  ① idd.sh / idd-next.sh：SKILL_DIR 定位后插入解析块——`IDD_PROJECT_ROOT`（剥首尾空白，空串=未提供）经 `cd <path> && pwd` 归一，失败 exit 2 且 stderr 含路径原文与「执行根」；未提供时沿用 `git -C SKILL_DIR toplevel || pwd` 原行（AC-1 零变化）；归一成功即得 PROJECT_ROOT，后续 `cd` 行为不变。
  ② loop-state.sh：解析块置于 fail_input 定义之后（报错走 fail_input 口径）；仅显式覆盖生效时 cd 执行根（起点快照 git rev-parse/diff/ls-files 与 rollback 随之锚定 R），未覆盖不 cd（维持「目标仓根调用」约定）；INTENTS/RUNS 从解析后 PROJECT_ROOT 派生。坏根校验先于命令分派（S8：不落「状态文件不存在」）。
  ③ verify-objective.sh：新增 `--root <path>` 命名参数（usage 同步登记，R4）；解析次序 `--root > IDD_PROJECT_ROOT > git 顶层 > pwd`（R1）；param 剥空白后非空即短路 env（坏 env 不校验，S5）；解析块置于入参循环后、意图卡存在性校验前（S9：坏根先于卡解析）；`cd "$ROOT"` 维持原位（意图卡校验后）。
  ④ idd.sh 对外不加 `--root`（R4）；cmd-guard.sh / volume-check.sh 同型根解析问题上浮不动（R5）。
- **执行（R.2）**：四脚本按拆解落位（idd.sh L21-32 / idd-next.sh L12-23 / loop-state.sh L47-61 / verify-objective.sh L28-33·37-44·58-69·71-86），错误消息统一「执行根不是有效目录: <路径原文>」（各脚本既有报错口径：idd 系 printf、loop-state/verify 走 fail_input）。
- **客观验证（R.3）**：GREEN——`tests/idd/root-override/run.sh` 22/22 断言全过（S1-S3→AC-2、S4-S5→AC-3、S6-S10→AC-4）；六既有套件全绿（card-lint 27 / idd-entry 15 / log-check 6 / cmd-guard 7 / mode-guard 18 / volume-check 15，AC-1）；白名单 pass（changed=4 violations=0 excluded=3 preexisting_exempt=11），7 条 test_commands 全 exit 0（rule=test-runner）。
- **语义评审（R.4）**：spawn 独立 Explore 评审（只读、不给本日志）→ **green**：4 条 AC 逐条 pass（断言与标准语义等价、反例路径被断言排除），traceability closed（AC-1←TD-001..006、AC-2←TD-007、AC-3←TD-008、AC-4←TD-009，无 uncovered/orphan），落 review-verdict.yaml。
- **预算（R.5）**：CONTINUE（round=1 retry=0/3 ask=0/3 elapsed=9min/90min）→ J2 双绿。
- **结果**：green（E1：交付包=四脚本改动+tests/idd/root-override/+意图卡+eval-set+verify-result+review-verdict+本日志；不自动 commit/push）

<!-- 之后每轮复制一个 Round 块追加，Round 号 = loop-state 轮次计数，两处必须一致 -->
