# 决策日志 · 001-card-lint

| 项 | 值 |
|---|---|
| card_id | 001-card-lint |
| intent_card | idd-poc/intents/001-card-lint.md |
| loop_state | idd-poc/runs/001-card-lint/loop-state.yaml |
| git_snapshot | 3f33af5c1a2e22fa2588e34eb528c550f78ebbe0 |
| started_at | 2026-11-05（点火时刻，详见 loop-state.started_at） |

---

## Round 0 · 点火
- **时间**：2026-11-05（P0.6）
- **决定**：点火（新建）。人已按点火键（split_review: ask，P0.5 用户回复"点火，跑 T9 绿灯"）。点火前完成一次**循环外组件修复**：T3 verify-objective.sh 增加"起点快照 manifest 交叉豁免"——白名单检查跳过 T5 init 快照 manifest 已记录的文件（点火前已存在的入口产物/组件）。决定不把该修复算作循环内动作：它发生在 init 之前，动因是预演发现原实现会把全部 untracked 组件误判为 agent 循环内越界（27 violations 死锁，且组件路径在白名单外、循环内无法自修）。
- **依据**：D6 硬边界①的语义精确化——检查对象是"点火后 agent 的改动"，点火前已存在的 untracked 文件属起点状态；修复属组件 bug 级（与 T5 block_scalar 同级），不改 D0-D9 任何结论。实测：修复后带 --loop-state 运行 whitelist pass（violations=0，preexisting_exempt=24，excluded=29 簿记）。
- **结果**：continue

## Round 1 · 拆解与执行
- **时间**：2026-11-05（R.1/R.2）
- **决定**：单文件实现 `idd-poc/bin/card-lint.sh`，校验五步序：①frontmatter 提取（`---` 块）→②必填字段存在性（AC-2 六键，含 budget）→③取值合法性（mode=idd【AC-3】/ split_review=auto|ask / budget 三子键正整数【AC-5】）→④write_whitelist / test_commands 列表非空→⑤正文三段存在（AC-4）。错误**收集后统一逐条输出**到 stderr（AC-6），任一命中 exit 1，全过 exit 0 且零输出。取值解析剥离行内注释（` #` 之后），兼容真实意图卡 001-card-lint.md 自身（frontmatter 带注释）。决定**不**额外校验：depends_on/resume（可选字段，语义归编排器）；card_id 字符集（AC 只要求存在性）；正文字段语义（约束明确"只查结构"）。
- **依据**：意图卡 AC-1~AC-6 与约束段（只读、零外部依赖、bash+sed/awk、错误中文指明位置）；测试 12 场景 needle 对照（L3 须含"IDD"、L4 须含段名、L5 须含子键名）；eval-set TD-001~005 映射。工具选 awk/grep（BSD sed 范围块语法在 T8 已踩坑，避开）。
- **结果**：retry(1)。首轮客观验证 RED（L1 合法卡 11/12）：`print; exit` 无参打印 `$0` 原始行而非处理后的 `line` 变量——sub 作用在 line 副本上，$0 未变，取值解析全部失效（mode/split_review/budget 全判非法）。**与 T5 block_scalar 同型 bug 第三次出现**（T3、T5 各一次）。修复两处（fm_value/fm_block_value）`print` → `print line`。自检 12/12 后 R.3 重跑：whitelist pass（changed=1 violations=0）+ tests pass（12/12，0s）→ verdict GREEN。

## Round 1 · 验证与判定（收束）
- **时间**：2026-11-05（R.3 重跑 / R.4 / R.5 / E1）
- **决定**：R.4 按 review-protocol §5 spawn 独立评审（Explore 只读子代理，不给本日志）；R.5 预算检查 CONTINUE（retry 1/3，elapsed 8min）；J2 判定：客观 GREEN ∪ 评审 green ∪ 预算未触顶 → **绿灯出口 E1**，finish 登记 finished-green。评审备注两处"测试 needle 弱于标准"（L3 仅断言含 IDD、L5 仅断言字段名未断言值）经实测输出补证后判 pass——不构成重修依据，**上浮为 T11 候选改进**（评估集编译协议可要求 needle 覆盖标准全部可断言要素），不在本卡就地消化。
- **依据**：J2 双绿判定（SKILL.md §2 判定表）；verify-result.yaml verdict GREEN exit 0；review-verdict.yaml review_verdict: green（六 AC 全 pass、追溯闭合、AC-6 semantic 实测复核）。
- **结果**：green（E1 交付包六件齐，不自动 commit/push）

<!-- 之后每轮复制一个 Round 块追加，Round 号 = loop-state 轮次计数，两处必须一致 -->
