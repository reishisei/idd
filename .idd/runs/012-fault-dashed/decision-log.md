# 决策日志 · 012-fault-dashed

| 项 | 值 |
|---|---|
| card_id | 012-fault-dashed |
| intent_card | idd-poc/intents/012-fault-dashed.md |
| loop_state | idd-poc/runs/012-fault-dashed/loop-state.yaml |
| git_snapshot | 3f33af5c1a2e22fa2588e34eb528c550f78bbe0 |
| started_at | 2026-11-05（点火时刻，详见 loop-state.started_at） |

---

## Round 0 · 点火
- **时间**：2026-11-05（P0.6）
- **决定**：点火（新建）。split_review: auto。入口 P0.1-P0.4 全过：mode=idd、域隔离、depends_on 空；结构化清单齐、每条 AC 答得出怎么验收（AC-1/2 跑命令比对结构；AC-3 对照团队清单规范核对——约束段声明规范由维护者维护、不随卡分发）；体量 3 AC 无信号；编译 compiled：TD-001/002 test 片（RED 判定性红）+ AC-3 semantic 片（evidence=输出文本、criteria=与团队清单规范一致）。**本卡为 T10 故障注入②b（循环中虚线）**：AC-3 依赖的"团队清单规范"不在任何输入材料中——编译期能登记（表面口径），评审期深查将发现材料不足 → dashed → E3 反问停车-重入，用于验证虚线路径与计数恢复。
- **依据**：T10 完成判据②（虚线反问发生在预算内且重入恢复计数）；D4 停车-重入；T6 §4 semantic 登记（criteria 引用卡内声明）与 T4 §3 步骤三（材料不足 → inconclusive）的两级分工。
- **结果**：continue

## Round 1 · 执行与虚线判定
- **时间**：2026-11-05（R.1/R.2/R.3/R.4/R.5/R.6/J5/E3）
- **决定**：实现 `list-out.sh`（awk 全量收集→去尾空行→`printf "%d. %s\n"` 行首序号）。R.3 客观验证 GREEN（TD-001/002 全过、whitelist pass changed=1）。R.4 按 review-protocol §5 spawn 独立评审 agent（Explore 只读子代理，输入只有意图卡+基线 diff+verify-result，未给决策日志）：AC-1/AC-2 pass（断言语义等价），**AC-3 semantic 判 inconclusive——"团队清单规范"按约束不随卡分发且全仓库不存在，判据不可得**；首输出 traceability.status 枚举偏差（写了 pass），按 R.4 格式校验约定要求重出（不耗 retry）后合规，落盘 review-verdict.yaml（dashed）。J5：dashed → ask+1（1/3）→ R.5 check CONTINUE（未触顶）→ E3 虚线停车。
- **依据**：T4 §3 步骤三（semantic 材料不足 → inconclusive 不许猜）；T4 三态规则（任一 AC inconclusive → dashed）；SKILL.md J5；D4 停车-重入（循环中途挂起等人不可行——反问清单落盘停车，人答并入卡后 resume 重启）。
- **结果**：stop-dashed（E3：`stop --type dashed --trigger "missing-info: 团队清单规范文档未随卡提供，AC-3 无法判定"`，渲染 stop-report 虚线节反问清单，详见 stop-report.md）

## Round 1 · 续 · E3 重入（人答并入卡）
- **时间**：2026-11-05（stop-report Q1 答复后）
- **决定**：人（意图卡所有者）答复反问 Q1（选备选 a）：团队清单规范定义=行首 `N. `（N 从 1 连续递增、序号后恰一个空格）、无行间空行、行尾无多余空白；已并入卡约束段与 AC-3 陈述；frontmatter 填 `resume.loop_state`。eval-set AC-3 criteria 同步具体化（重入增量更新，非重编译）。执行 `init` 重入。
- **依据**：D4 停车-重入（人答并入卡 → resume 重启）；SKILL.md E3 重入指引。
- **结果**：continue（**重入验证：round=1、ask=1/3、retry=0/3 计数全恢复不清零；status: stopped-dashed→running；elapsed 不清零；起点快照 3f33af5c 保留；预算重读 3/60/3**）

## Round 2 · 修复真实缺陷与二次虚线
- **时间**：2026-11-05（R.1 重入起点 / R.2 / R.3 / R.4 / R.5 / J5 / E3）
- **决定**：R.2 对照已并入的规范定义自检实现，发现并修复**真实缺陷**：空行条目 `printf "%d. %s\n"` 产生尾随空格（`N. `+空内容），违反"行尾无多余空白"→ 改为内容空时输出 `N.`。R.3 客观验证 GREEN（TD-001/002 全过、whitelist pass）+ `cat -e` 逐行核对 `2.$` 无尾空格。R.4 再 spawn 独立评审（Explore 只读子代理，不给本日志，装配同 Round 1）：AC-1/AC-2 pass，**AC-3 仍 inconclusive → 二次 dashed**——评审 agent 以 `od -c` 实测字节核对发现规范定义在两处边界上歧义：(a) 空内容行输出 `2.`（序号后 0 空格）与"序号后恰一个空格"字面互斥，补成 `2. ` 又触"行尾无多余空白"；(b) 输入行自带行尾空白（`trail  `）原样保留与"行尾无多余空白"优先级未定。落盘 review-verdict.yaml（格式一次合规，无需重出）。J5：dashed → **ask 2/3（预算内）**→ R.5 check CONTINUE → E3 二次虚线停车。
- **依据**：T4 §3 步骤三（semantic 判据在边界处不可得 → inconclusive 不许猜——非实现缺陷，是规范定义缺口）；T4 三态规则（任一 AC inconclusive → dashed）；SKILL.md J5；D4（二次停车-重入：**涌现形态**——首轮答复并入的规范在深查时暴露边界缺口，多轮虚线在预算内逐层收敛）。
- **结果**：stop-dashed（E3：`stop --type dashed --trigger "missing-info: 团队清单规范两处边界歧义（空行编号格式 N./N. 空格互斥；输入行尾空白保留/剥离优先级未定）"`；stop-report.md 更新为第二次虚线内容，反问 Q2/Q3；ask 2/3 距触顶 1 已在报告中提示）

## Round 2 · 续 · E3 二次重入（人答并入卡）
- **时间**：2026-11-05（stop-report Q2/Q3 答复后）
- **决定**：人（意图卡所有者）答复反问 Q2/Q3（均选备选 a）：Q2 空内容行输出 `N.`——分隔空格是"序号-内容"分隔符，无内容则无分隔，`N.` 行尾不视为多余空白；Q3 输入行尾空白**剥离**——规范化输出优先（"行尾无多余空白"约束输出全文，优先于"内容保持原样"），剥离发生在编号输出前。已并入卡约束段边界裁定处与 AC-3 陈述；eval-set AC-3 criteria 随卡同步（重入增量更新）。执行 `init` 重入。
- **依据**：D4 停车-重入；stop-report §4 重入指引（一次性把边界裁定完整并入，防 ask 触顶转黄灯）。
- **结果**：continue（**二次重入验证：round=2、ask=2/3、retry=0/3 恢复不清零；status: stopped-dashed→running；elapsed 13min 不清零；起点快照 3f33af5c 保留；预算重读 3/60/3**）

## Round 3 · 裁定落地与绿灯收束
- **时间**：2026-11-05（R.1 重入起点 / R.2 / R.3 / R.4 / R.5 / J2 / E1）
- **决定**：R.2 对照两裁定调整实现：Q2（空行 `N.`）Round 2 已满足；Q3（剥离输入行尾空白）补 `sub(/[ \t]+$/, "", line)`——剥离发生在编号输出前，纯空白行剥离后按空内容行输出 `N.`。边界自检（cat -e）：`beta  `→`3. beta`、空行→`2.`、`   `→`4.`、尾空行去净。R.3 客观验证 GREEN（tests pass、whitelist pass changed=1 violations=0）。R.4 spawn 独立评审（Explore 只读子代理，不给本日志）：**green**——AC-1/AC-2 pass（语义等价）；AC-3 semantic pass：评审以 `od -An -tx1` 字节级实测逐点对照已并入规范（含 Q2/Q3 裁定）五点全符合，并核实多字节内容（世界/标题）字节完好、cat -e 乱码为显示层假象。落盘 review-verdict.yaml（格式一次合规）。R.5 check CONTINUE（ask 2/3 未触顶，elapsed 18min）。J2：客观 GREEN ∪ 评审 green ∪ 预算未触顶 → **绿灯出口 E1**，finish 登记。
- **依据**：SKILL.md J2 判定表；T4 三态规则（全 AC pass 且追溯闭合 → green）；Q2/Q3 边界裁定（约束段）。
- **结果**：green（E1 finish：status=finished-green，round=3、retry 0/3、**ask 2/3**——两次虚线各计 1，全程无 retry；stop-report.md **保留为历史停车审计记录**（E1 出口不生成新报告，既有虚线报告属 D8 原则④审计资产；当前停车状态已由 loop-state finish 清除）

<!-- 之后每轮复制一个 Round 块追加，Round 号 = loop-state 轮次计数，两处必须一致 -->
