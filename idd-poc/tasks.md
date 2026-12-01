# IDD PoC · Task 清单

> 输入：[decisions.md](../idd-vision/decisions.md)（D0–D9）· 分支：poc-workflow
> 形态：**不做后台守护进程**——编排器 = SKILL.md 循环协议（agent 会话按协议跑）+ 脚本硬组件（状态/判定/验证全部落盘、机器执行），延续 amf-* Skill 模式，这也是宿主环境下唯一可行形态

---

## 阶段一 · 组件预制

### T1 · 意图卡模板 [x]
- **做什么**：`idd-poc/templates/intent.md` 骨架——`mode` / `split_review` / `resume` 字段 + 目标 / 约束 / 验收标准三段 + 预算参数段（retry / time / ask 上限，默认 3 / 60min / 3）+ 写路径白名单 + 验收测试命令
- **依赖**：无
- **完成判据**：字段完整覆盖 D2 / D6 / D7 / D8 要求；附一份填写示例；约束段含"验收标准每条须答得出怎么验收"的自检提示
- **完成说明**（2026-11-05）：已落地 `templates/intent.md`。结构 = YAML frontmatter（机器可读，供 T3/T5 解析）+ 三段正文（人写人读）。frontmatter 含 mode / card_id / split_review / depends_on / resume / budget（3·60min·3 可覆盖）/ write_whitelist / test_commands；约束段内嵌 D3 自检提示与 D8 凭据/上浮约束；验收标准表预置"验收方式"列供 T6 评估集编译回填（test: TD-00x / semantic），并附 >7 条拆卡体量提示。附完整填写示例（001-card-lint）与停车-重入 resume 示例。

### T2 · 停车报告 + 决策日志模板 [x]
- **做什么**：`idd-poc/templates/stop-report.md`（黄灯：卡在哪 / 试了什么 / 差什么 / 快照引用 / 下一步建议）+ `idd-poc/templates/decision-log.md`（每轮：做了什么决定 / 依据 / 结果，D8 审计要求）
- **依赖**：无
- **完成判据**：字段可直接被 T5 脚本与 T7 协议引用
- **完成说明**（2026-11-05）：已落地两模板。stop-report 用 `stop_type: yellow|dashed` 一模板覆盖两种停车出口（D1 黄灯+虚线，实现选择而非决策变更）；frontmatter（rounds_used / budget_snapshot / trigger / git_snapshot / loop_state）与 T5 状态字段对齐可脚本写入；黄灯正文四段（卡在哪/试了什么/差什么/下一步建议 A-D 选项，选择权在人）；虚线正文含反问清单表（问题/阻塞 AC/为何人答）+ 重入指引。decision-log 为 append-only，Round 块固定四行（时间/决定/依据/结果枚举 continue|retry(n)|ask(n)|stop-*|green），Round 号与 loop-state 轮次强一致；示例含"决定不动什么"记录示范（D8 原则②）。

### T3 · 客观验证器适配层 [x]
- **做什么**：`idd-poc/verifier/verify-objective.sh`——输入意图卡 + loop-state；动作：① diff 白名单检查（越界即红灯）② 执行意图卡声明的验收测试命令 ③ 汇总输出机器可读结果（yaml）+ 人可读摘要
- **依赖**：T1（白名单格式）
- **完成判据**：对仓库任一现有 tests/meta 场景真实调用成功；白名单越界用例返回红灯且指明越界文件
- **完成说明**（2026-11-05）：已落地 `verifier/verify-objective.sh`（bash 3.2 兼容，零外部依赖）。三动作齐备：①白名单检查（变更集 = git diff 基线 ∪ untracked，目录尾斜杠/glob/精确三语义匹配，基线优先级 --baseline > loop-state.git_snapshot > HEAD，验证器自身输出目录物理排除不算 agent 越界）②逐条执行 test_commands 记录 exit code 与耗时 ③verify-result.yaml（card_id/verdict/whitelist_check.violations/tests[].exit_code）+ stdout 摘要；exit 0=GREEN / 1=RED 一票否决 / 2=输入错误。判据实测：tests/meta/amf/amf-speckit-sandbox/test-stm-runner-path.sh 真实调用 GREEN exit 0；越界用例（白名单仅 src/）RED exit 1 且 violations 逐行列出 17 个越界文件；loop-state 基线读取分支冒烟通过。

### T4 · 评审 agent 协议 [x]
- **做什么**：`idd-poc/reviewer/review-protocol.md`（spawn 独立评审 agent 的 prompt 模板）——输入：意图卡 + diff + 客观验证结果；任务：追溯闭合检查 + 双向核对（"测试通过 = 标准达成吗"）+ 逐条语义判定；输出协议：三态结论 + 逐条判定表 + "差什么"反馈
- **依赖**：T1（验收标准段格式）
- **完成判据**：用 Agent 工具 + 该协议对一段真实 diff 试跑，输出符合协议格式
- **完成说明**（2026-11-05）：已落地 `reviewer/review-protocol.md`。含五部分：①独立性边界（评审不见执行 agent 决策日志防说服/防同源漂移，只读、只判达成不评质量，材料不足即 inconclusive）②输入装配表（T7 职责）③三步任务（追溯闭合→双向核对语义等价→逐条判定）④输出协议（单 yaml 块：review_verdict 三态 green|yellow|dashed + traceability + per_ac{ac,method,verdict,basis,gap} + retryable + feedback；yellow 细分可修重试/不可收敛止损，dashed 转虚线反问，T7 消费约定成表）⑤spawn prompt 模板 + 输出示例。判据实测：用 Agent 工具（Explore 只读子代理）对真实 diff（T3 新增 verify-objective.sh + 两份真实 verify-result.yaml）试跑，输出严格符合协议格式（四条 AC 全列、basis 引用验证条目与代码行号、三态判定正确）。

### T5 · loop-state 状态机 [x]
- **做什么**：`idd-poc/orchestrator/loop-state.sh`——状态文件（轮次 / retry / ask 计数 / 起始时间戳 / 当前阶段 / git 快照引用）读写 + 预算检查（任一超限→输出停车指令）+ git 快照创建 / 回退 + 重入恢复（读取 `resume` 字段续跑）
- **依赖**：T1（预算字段）
- **完成判据**：模拟计数超限正确触发停车指令；快照可创建可回退；重入能恢复计数而非清零
- **完成说明**（2026-11-05）：已落地 `orchestrator/loop-state.sh`（bash 3.2 兼容）。八子命令：init（新建/重入分流）/advance/retry/ask/check/stop/finish/rollback/show。状态文件打平为顶层标量（与 T3 解析约定统一，供 T7 引用）；快照双轨——git_snapshot=起点 HEAD sha（供 T3 diff 基线）+ snapshot_dir=文件级备份（供 rollback，不产生 git 对象污染）；预算重入语义=计数恢复、预算按当前意图卡重读（支撑 D4 停车-重入）；check 任一超限输出 STOP-INSTRUCTION + exit 3；rollback 只动 manifest∪当前变更集∩白名单，白名单外 untracked 不碰（安全兜底），审计簿记目录保留（D8 原则④）。判据实测（/tmp/idd-t5 沙盒）：①advance/retry/ask 写入后 show 读回 round-trip 一致；②retry 3/3 触顶输出 STOP-INSTRUCTION（stop_type: yellow, trigger 明确）exit 3；③快照回退——tracked 修改恢复起点内容、白名单内新建（含嵌套目录）删除、白名单外文件不碰、残留仅白名单外文件；④虚线停车（ask=2/retry=1/round=1）→ resume 重入后计数全恢复不清零、status 解除 running、起点保留，再 ask 1 次即 3/3 触顶（预算重读生效）。修复：block_scalar awk `print`→`print line`（与 T3 同型 bug）。

### T6 · 评估集编译协议 [x]
- **做什么**：`idd-poc/orchestrator/eval-compile.md`——验收标准逐条分类 → 能转测试的转测试（标注对应标准编号，形如 TD-00x ↔ 条目映射）→ RED 验证（实现前先跑红）→ 转不了的标"语义判定"→ 两片都装不上 → 退回重写
- **依赖**：T1
- **完成判据**：协议可操作（agent 按步骤能把一组验收标准编译成带追溯标注的测试）
- **完成说明**（2026-11-05）：已落地 `orchestrator/eval-compile.md`。编译七步（分类三分 test/semantic/装不上 → 写测试含双向追溯标注与孤儿测试禁令 → RED 验证含判定性红/测试健康自检/回归豁免 → 语义片登记 evidence+criteria → 映射闭合含 AC>7 体量信号上报 → 回填意图卡验收方式列 → 出口 compiled/returned）+ eval-set.yaml schema（tests/semantic/traceability，added_in_round 支持循环中追加补测）+ 退回重写（入口退回不点火不耗预算，区别于循环中虚线）+ 消费约定表（T3/T4/T5/T7）+ 001-card-lint 全流程走查示例。D3 三无人审机制全部落位：RED 验证=步骤3、追溯闭合=步骤5、双向核对=T4 消费约定。衔接核对：eval-set.yaml 落 `idd-poc/runs/<card_id>/` 与 T3 OUT_DIR 默认排除集重合（簿记产物不算 agent 越界），无白名单冲突。真实首次编译留 T8 实证。

### T7 · goal 编排器总协议（核心件）[x]
- **做什么**：`idd-poc/orchestrator/SKILL.md`——完整循环协议：入口（结构化检查清单 + 体量检测 + split_review 分流 + 评估集编译）→ 循环（拆解 → 执行 → T3 客观验证 → T4 评审 → T5 预算 → 三态判定）→ 出口（绿灯交付包 / 黄灯停车报告 / 虚线反问停车-重入）
- **依赖**：T1–T6 全部
- **完成判据**：协议步骤完备覆盖 D1–D9 每条决策；每步有明确的推进判定条件；防越权三件套（物理确认位 / 信息上浮 / 凭据隔离）在协议中有对应步骤
- **完成说明**（2026-11-05）：已落地 `orchestrator/SKILL.md`。结构：§0 全局铁律六条（mode 只认卡/白名单/命令/凭据/停车不重启/每轮决策日志）→ §1 入口 P0.1-P0.6（分流+防串道检查、结构化清单、体量检测四信号+split_review 分流、委托 T6 编译、ask 模式人按点火键、T5 init 新建/重入）→ §2 循环 R.1-R.6（拆解/执行/客观验证/独立评审/预算检查/三态判定）→ §3 出口 E1/E2/E3（绿灯交付包六件、黄灯保留现场不自动回退、虚线反问停车-重入）→ §4 循环内动态重规划 → §5 防越权三件套锚点表 → §6 产物布局 → §7 D1–D9 覆盖对照表（九决策逐一落点）→ §8 PoC 已知局限（命令白名单为协议层约束无平台拦截、挂起等人走停车-重入、并行未开放）。核心判定表 J1-J7：客观 RED→retry 循环、双绿→绿灯、yellow+retryable 分可收敛重试/不可收敛止损、dashed→ask 计数（触顶转黄灯）、STOP-INSTRUCTION→黄灯、白名单外发现→虚线上浮。判据自检：D0-D9 全覆盖（§7 表）；P0 各步退回/挂起/继续条件明确、J 表为唯一推进决策点；三件套锚点表（物理确认位=P0.3/P0.5，信息上浮=§0.2/J7/§4/E2，凭据隔离=§0.4/E1 不自动 commit/push）。首次实证留 T8-T10。

## 阶段二 · 首次点火

### T8 · 写第一张意图卡 [x]
- **做什么**：选一个真实小需求（目标明确、验收可判、白名单收敛），按 T1 模板填写，走完入口检查与评估集编译
- **依赖**：T7
- **完成判据**：评估集编译产出带 RED 验证的测试 + 追溯标注
- **完成说明**（2026-11-05）：需求选定 card-lint 真实化（用户拍板）。已走完 T7 入口协议 P0.1-P0.4：P0.1 分流/防串道/无前置通过；P0.2 结构化清单通过；P0.3 体量检测无信号（6 AC ≤ 7、单域）；P0.4 按 T6 七步编译——意图卡 `idd-poc/intents/001-card-lint.md`（6 AC：5 test + 1 semantic，write_whitelist 收敛 idd-poc/bin/ + tests/idd/，split_review: ask 首次点火人按点火键）；测试 `tests/idd/card-lint/run.sh` 12 场景 + 唯一物理 fixture（坏卡运行时派生，BSD sed 范围块语法不兼容改 awk 派生）；RED 验证实测：被测物缺失 12 场景纯判定性红（exit 127，无测试自身错误，bash -n 自检过）；eval-set.yaml 落 runs/001-card-lint/（traceability 闭合：5 covered + 1 semantic + 0 uncovered + 0 orphan）；意图卡验收方式列已回填 TD-001~005。T6 协议首次真实走通。P0.5 等人点火（T9）。

### T9 · 跑通绿灯 [x]
- **做什么**：完整循环跑到绿灯，产出交付包（变更 + 测试结果 + 验证记录 + 决策日志）
- **依赖**：T8
- **完成判据**：全程无人工介入（人只在点火前和交付后出现）；决策日志可还原每轮
- **完成说明**（2026-11-05）：001-card-lint 首次点火即绿灯。全程：P0.6 init（起点 HEAD=3f33af5c，快照 26 文件）→ R.1 拆解 → R.2 实现 card-lint.sh（~190 行，五步校验序）→ R.3 客观验证 RED（11/12，L1 合法卡挂）→ J1 retry(1) 自修（`print; exit`→`print line`，T5 block_scalar 同型 bug 第三次出现：awk 无参 print 打 $0 而非 line 副本，sub 全部失效）→ R.3 重跑 GREEN（12/12 + 白名单 pass）→ R.4 独立评审 green（六 AC 全 pass、追溯闭合、semantic 实测复核）→ R.5 CONTINUE → J2 双绿 → E1 finish（finished-green，retry 1/3 · ask 0/3 · 8min/60min）。**点火前置修复（循环外组件级）**：T3 verify-objective.sh 增加快照 manifest 交叉豁免——原实现把点火前已存在的 untracked 组件判为 agent 越界（27 violations 死锁，循环内不可自修），修复后豁免起点状态（violations=0），属 D6 语义精确化不改决策；audit 记录于决策日志 Round 0。完成判据达成：人只出现于点火键（P0.5）与本交付；决策日志 3 块可还原全程（含 retry 根因与"不就地消化"记录：评审发现的 needle 弱断言上浮为 T11 候选改进）。

### T10 · 验证黄灯与虚线 [x]
- **做什么**：人为注入两类故障各一次——① 让验证不可通过（触发重试→黄灯停车报告）② 意图卡留一条装不上的标准（触发入口退回 / 循环中虚线反问）
- **依赖**：T9
- **完成判据**：黄灯出报告且快照可回退；虚线反问发生在预算内且重入恢复计数
- **完成说明**（2026-11-05）：两故障三路径全部实测闭环。**故障①（010-fault-yellow，黄灯）**：AC-1/AC-2 注入互斥期望（2 vs 3）——循环 3 轮真实跑满（R.1 按 sort -u 实现、R.2 换 awk 变体 + 排查证明两场景输入同构、R.3 评估改测试路径并**拒绝**：改测试=改评估集=改验收契约=人的权，D8 原则②不就地消化）→ retry 3/3 触顶 → J6 → E2 黄灯停车：stop-report 四段齐（卡在哪/试了什么/差什么=缺 AC-2 口径裁定/建议 A 补信息）+ **rollback 实测**（removed=1 uniq-count.sh 删除、restored=59、001 现场不受影响、runs/ 簿记六件保留）。**故障②a（011-fault-return，入口退回）**：AC-3"性能表现良好无明显卡顿"无 exit 阈值无判定口径两片装不上 → 编译步骤 1 分类即退回：eval-set.yaml status=returned（return_reason 含改写建议，tests 不落盘）→ 验证不点火（无 loop-state/无快照/零预算）——入口退回 vs 循环虚线两级分工实测；顺带修复 T5 真 bug（loop-state.sh line 64 `$STATE（` 多字节全角括号被 bash 3.2 并入变量名 → unbound variable，修为 `${STATE}（`，同型第 4 次）。**故障②b（012-fault-dashed，循环虚线）**：AC-3 引外置团队清单规范 → Round 1 评审判 inconclusive→dashed（规范全仓库不存在）→ E3 反问停车（ask 1/3 预算内）→ 人答 Q1 并入卡 → init 重入（**round=1/ask=1/elapsed 不清零、起点快照保留**）→ Round 2 修复真实缺陷（空行 `N. `尾随空格违反"行尾无多余空白"→改输出 `N.`）后评审**二次 dashed**（涌现：od -c 实测发现规范两处边界歧义——空行编号格式互斥、输入行尾空白优先级未定）→ ask 2/3 仍预算内 → E3 二次停车反问 Q2/Q3 → 人答并入 → 二次重入（**ask=2 恢复**）→ Round 3 按裁定调整实现（`sub(/[ \t]+$/,"",line)` 剥离输入行尾空白）→ 客观 GREEN + 评审 **green**（od 字节级逐点对照五条规范全符合、多字节完好）→ J2 → E1 finished-green（round=3 · retry 0/3 · ask 2/3）。判据逐条达成：黄灯出报告✓快照可回退✓；虚线反问两次均在预算内✓两次重入均恢复计数✓。额外收获：多轮虚线逐层收敛形态（基础定义→边界裁定）与"评审发现规范缺口→反问清单逐层补全"的涌现路径为 D4 设计提供了实证。

## 阶段三 · 自举

### T11 · IDD 承接自己的第二个需求 [x]
- **做什么**：给编排器加一个小特性（如决策日志格式增强），该需求本身按 IDD 走——IDD 成为自身第一个日常用户
- **依赖**：T9（绿灯路径已验证）
- **完成判据**：你只写意图卡 + 审交付，中途零介入；体验记录下来供流程调优
- **完成说明**（2026-11-05）：**013-log-check**（决策日志 Round 锚校验器）全程按 IDD 走完：人两端参与=定需求方向（三候选中拍板"决策日志格式增强"）+ 拍板卡（"开始"），**中途零介入**；编译 4 AC 全 test（五场景 fixture 运行时派生）→ RED（4×127+模板缺锚）→ auto 点火 → Round 1 单轮闭环（awk 状态机校验器 + 模板锚约定落定）→ 客观 GREEN + 独立评审 green（评审自主复测：第二组合规 fixture、四字段对称性、多错误收集、bash 3.2.57 兼容）→ J2 → E1（round=1 · retry 0/3 · ask 0/3 · elapsed 6min）。**自证**：013 决策日志即按新锚格式书写，log-check.sh 校验自身日志 exit 0——新约定在产生它的同一张卡内生效。**体验记录（供流程调优）**：①单轮绿灯卡全程 6min，预算 3/60/3 对小卡充裕，日常小需求成本可接受；②"人只拍板卡"的参与形态轻（一句话确认），意图卡质量决定后续零介入成败——起草者须把边界裁定前置写入卡（对照 012 两轮虚线教训：入口把可判定的口径写全，循环内就不停车）；③评审 agent 自主复测行为（构造第二组 fixture、对称性测试）超出协议最低要求且有效——评审协议可把"自主补测"写为鼓励项；④上浮一项：t2b fixture 注释与实际构造序列不符（sed 全局替换副作用，断言仍同向）——测试注释修正候选；⑤上浮一项：历史 run 日志（001/010/011/012）未补锚，是否迁移待决策（若迁移，012 同号续块形态 0,1,1,2,2,3 合规可过校验器，但 001 的 Round 1 拆块与执行块同号续写形态需核对）。

---

## 依赖图

```
T1 ──┬──> T3 ──┐
     ├──> T4 ──┤
     ├──> T5 ──┼──> T7 ──> T8 ──> T9 ──> T10
     └──> T6 ──┘              └──────> T11
T2 ──────────────（被 T5/T7 引用，无前置依赖）
```

执行顺序：T1 → T2 →（T3 / T4 / T5 / T6 可并行或依次）→ T7 → T8 → T9 → T10 → T11

每完成一项勾选并在本文件记录一行"完成说明"。

---

# 第二轮 · 标准层与形态收口

> 触发：复盘确认「验证可信度」是**能力缺口**而非流程缺陷——T1–T7 六项能力都隐含假设"标准已经存在且正确"。
> 铁律：**每个新能力必须有真实消费者，造完立刻被下一张卡使用**；无消费者的能力不造。
> 分支约定：`poc-workflow` 全部产物**不提交**（不 commit / 不 push / 不开 MR）。

## 阶段四 · 契约层（先于一切）

### T12 · D10 提案（宪法条款）[x]
- **做什么**：向 `idd-vision/decisions.md` 追加 D10：①标准层变更只经 SAR 唯一入口；②修订必须有卡片证据（漏判/错杀/空转三类）；③提议者 ≠ 批准者（人批准）；④环内不生效，下一张卡起生效
- **依赖**：无（需人拍板；`decisions.md` 为不可变 SSOT，agent 不自行落笔）
- **完成判据**：人明确批准并落笔；四条与 D1–D9 无冲突（重点核对 D3 验证责任、D8 原则②不就地消化）
- **完成说明**（2026-11-06）：全文先展示后落笔（未提前动 SSOT），人回"批准"后追加。落笔内容：D10 正文（问题陈述 + 标准层四项范围界定 + 非标准层排除项 + 四条款）落 `## D9` 与 `## D5` 之间；《待决议题》表加第 5 行；顺带把"四个前置议题全部关闭"改为"前置议题全部关闭"（表已五行，去掉数量词避免自相矛盾，未改其他字）。条款对原任务描述的两处精确化：②细化为三类证据的**构成要件**（漏判=卡号+轮次+判绿产物+未达成表现；错杀=+最小反证；空转=条款号+核查清单+非卡少说明）并补三条不受理红线；④把"下一张卡起生效"改锚到**评估集编译时点**（比"下一张卡"更可判，且给停车后重编本卡留唯一显式例外），另补"不追溯"（已绿卡不回收）。冲突核对结论：与 D2/D3/D4/D6/D7/D8/D9 一致（D8② 被操作化为"环内只上浮、上浮后走 SAR"）；与 D1 非冲突但需显式认可——人的触点由"意图端+审阅端"扩展为**+低频标准修订端**，人已在批准时认可。未进入 T13。

### T13 · 意图卡标准 v0.1（intent-contract.md）[x]
- **做什么**：`idd-poc/standards/intent-contract.md`——约 10 条 SC 条款，覆盖目标 / 约束 / 验收三维度；每条带编号（SC-01…）、`[机检]` 或 `[人检]` 标记、检查方法、反例或漏洞自述；文件头 `contract_version` + 内嵌版本表（不单开 CHANGELOG）；末章内嵌 T14 更新机制
- **依赖**：T12
- **完成判据**：用 001/012/013 三张卡逐条复核——至少复现 2 个真实问题（needle 弱断言、012 边界定义缺失）；无"写了但没有任何卡会触发"的空条款；编号连续、标记固定，可被脚本解析
- **完成说明**（2026-11-06）：产出 `idd-poc/standards/intent-contract.md`，SC-01…SC-10（机检 5：SC-01/04/05/06/07；人检 5：SC-02/03/08/09/10），每条固定四行（条款/检查方法/反例/漏洞自述）+ 三卡复核行；文件头 `contract_version: 0.1.0`，§5 内嵌 SAR 更新机制（唯一入口 + 三条受理红线 + 双轨批准 + 生效时点 + `--std` 留痕），§6 内嵌版本表，未单开 CHANGELOG。结构校验：`^### SC-\d\d · … [机检]/[人检]$` 命中 10 行、编号 01–10 连续、四行字段 10×4=40 行齐（可脚本解析）。**复核复现真实问题 5 个（超出要求 2 个）**：①**新发现错杀**——现 `card-lint.sh` 用 `^# 目标` 写死 H1，对 012/013 的 `## 1 · 目标（Goal）` 误报"缺正文段"（实跑 rc=1，三卡中两卡被杀，属 D10 的错杀类证据，修在 T15）；②012 缺错误输出契约（无退出码/stdout-stderr 契约）；③与⑤同源：012 AC-3"团队清单规范"点火时未定义且未登记无法验收清单，正是其 E3 虚线停车根因（SC-06 判据来源缺失 + SC-09 缺段）；④012 semantic 占比 1/3=33% > 30%（与它实际停车一致）；⑤001 AC-3/AC-5 的 TD needle 弱于标准陈述（needle 仅 `IDD`、仅字段名未含值，001 review-verdict 已自述），SC-08 命中 2 处。三卡均缺 SC-06 三件与 SC-09 段，属标准前产物，按 D10 ④ **不追溯**。无空条款：10 条在 001/012/013 上均有明确判定结果（含 3 条 0 误报项，逐条注明扫描面）。SC-05 盲区（"规范化"未收录）已登记为词表缺口，留待 SAR 增补，未私改条款。

### T14 · 标准更新机制（SAR）[x]
- **做什么**：`idd-poc/standards/amendments/SAR-template.md` 五段模板（依据证据 / 涉及条款 / 修订内容 / 影响分析 / **漏洞自述**）+ 受理规则（无证据不受理、无漏洞自述不受理、说不清翻转影响视为未完成）+ 双轨批准（判定口径=MAJOR 逐条批；新增检查项=MINOR 批量批；脚本 bug=PATCH 立即）
- **依赖**：T13
- **完成判据**：用复盘 4 项上浮各起草 1 份 SAR——至少 2 份判"证据充分可受理"、至少 1 份判"证据不足驳回"（验证机制具备拒绝能力）；不实际应用条款
- **完成说明**（2026-11-06）：产出 `standards/amendments/SAR-template.md`（§0 yaml 头含 sar_id/type/status/affect_clauses/contract_version_at_filing/evidence_class；§1 四类证据的必填构成；§2 涉及条款；§3 改前→改后；§4 翻转清单+不追溯+生效点；§5 漏洞自述强制绕过/误伤/退化三类，写"无明显漏洞"即未完成；§6 受理预判=agent、批准=人禁止代签，三条红线与双轨批准；§7 留痕表）+ 4 份 SAR 实例。**判定结果：可受理 3 份（SAR-0001 段标题口径错杀 / SAR-0002 AC 三件与无法验收联动 / SAR-0003 断言覆盖列），驳回 1 份（SAR-0004 semantic 阈值 30%→10%）**，满足"≥2 受理 + ≥1 驳回"。驳回样本真实可用：触"无最小反证"+"漏洞自述写无明显漏洞"+"翻转清单漏 001（1/6=17% 改后也会超限）"三条，并给出补正后可重审的三项条件——机制确实具备拒绝能力，不是摆设。全部 4 份均**未实际应用条款**（intent-contract.md 未改一字），SAR-0001/0002/0003 状态停在 `triaged` 等人工批准。SAR-0001 的类型判定留给人：条款本身已写对而实现未对齐，倾向 PATCH（立即修在 T15）。

### T15 · card-lint 增补机检条款 [x]
- **做什么**：扩现有 `idd-poc/bin/card-lint.sh`（**不新建工具**）实现 SC 中的 `[机检]` 条款：无阈值形容词、约束五类必填、AC 必备三件（验收方式 / 判据来源 / 反例）、semantic 占比 ≤30%；新增 `--std <version>` 记录判定所用标准版本
- **依赖**：T13
- **完成判据**：001/012/013 回归逐条解释（0 误报，或明确报告"当时本应报出"）；构造坏卡逐条命中；输出的判定记录含 std_version
- **完成说明**（2026-11-06）：扩 `idd-poc/bin/card-lint.sh`（未新建工具），落地 5 条 `[机检]`——⑤SC-01 段标题（H1–H3 + 可选 `N · ` 前缀 + 可选全角括注）且段体非空、⑥SC-04 约束五类（运行环境/依赖边界/读写边界/错误输出契约/凭据与越界）、⑦SC-06 AC 三件（5 列表承载：验收方式/判据来源/反例）、⑧SC-07 semantic ≤30%、⑨SC-05 无阈值形容词（同句须有数字/退出码/计量词）；`--std <ver>` 输出 `card-lint record: std=… card=… result=pass|fail errors=n clauses=SC-xx,…`（pass 为 clauses=none）。实现期修掉两处结构性缺陷：`weak_scan` 定义晚于调用（会 command not found 污染 stderr）、多行扫描用 `| while` 丢 ERRS 计数（改 here-doc）；另修弱化词可判成分误命中（「行」在「运行」里命中，收窄为无歧义计量词）。夹具 `fixtures/valid.md` 升级为 5 列 AC + 约束五类（保留 sed/awk 依赖行），001 原 12 场景 L1–L5 全绿未受影响；`run.sh` 新增 S1–S10 十场景逐条命中（空段体 / H2+N·+括注合法 / 缺错误输出契约 / 弱化词 / 缺判据来源 / 缺反例 / 无 AC 表行 / semantic 2/4 / `--std` pass / `--std` fail），**22/22 通过**。**回归（`--std 0.1.0`）：三卡 rc=1，逐条核对后无一条误报**；SAR-0001 的错杀（012/013 被报「缺正文段」）已消失，SC-01 三卡 0 命中。逐卡：**001** 12 条全 SC-06（缺判据来源/反例）——三件要求为 v0.1 新增，001 是 v0.1 前产物，按 D10④ 不追溯，属「当时本应报出」；**012** SC-04④ 缺错误输出契约 + SC-07 1/3=33% + SC-06×6——前两条与 T13 ②④ 记录一致（其 E3 虚线停车的标准层根因）；**013** SC-04③ 缺读写边界（校验器未声明只读，真缺口）+ SC-06×8；SC-05 三卡 0 命中。SAR-0001 的「实现对齐已声明条款」在此完成，但 SAR 状态仍为 `triaged`——类型判定与批准留人，agent 未代签。

### T16 · 起草 agent 协议（头脑风暴入口 P0.0）[x]
- **做什么**：新增起草角色协议——独立上下文（≠ 执行 agent）、只读仓库；产出三件套：AC 候选 / 每条判据来源 / 每条反例；必须显式产出「**无法验收清单**」（不许静默丢弃），作为转人工或转 SDD 的判据
- **依赖**：T13
- **完成判据**：用一张真实新需求跑一次起草，产出卡能一次通过 T15 的机检（或仅差需人确认项）；无法验收清单非空或明确声明为空
- **完成说明**（2026-11-06）：新增 `idd-poc/drafter/draft-protocol.md`（与 reviewer 协议同构五段：§1 独立性边界 · §2 输入装配 · §3 S1–S7 起草任务 · §4 防作弊七红线 · §5 输出协议（卡全文 + 起草说明 yaml，含 `judgement_sources` 三件分级 / `unverifiable` / `pending_decisions` / `standard_gaps` / `lint`）· §6 spawn prompt 模板 · §7 与其他协议接口）；§0 记明"为什么起草必须独立"——起草者兼执行者会让 SC-09 清单天然为空、判据来源退化为"见实现"、反例退化为"没通过就算反例"。`orchestrator/SKILL.md` §1 顶部新增 **P0.0**（四行，纯增量，未动 P0.1–P0.6）：自然语言需求先 spawn 独立起草 agent，`draft_status: blocked` 不点火、卡落盘后才进 P0.1。**真实起草实跑（T18 volume-check，未实现代码）**：spawn 独立起草子 agent（只读，卡落 `/tmp` 自检），产出 `idd-poc/intents/015-volume-check.md` —— 4 信号机的完整契约（含域定义、`# declared_minutes` 声明落点、四种 stdout 字面行、7 AC 全 test）；编排器实测 `card-lint.sh --std 0.1.0` **一次通过**（`result=pass errors=0`，semantic 0/7=0%），既有 22/22 回归全绿。无法验收清单**明确声明为空**并附理由（7 条均可用一条命令 + exit code + stdout 字面行实跑）。交付另带 8 条 `pending_decisions`（split_review=ask、默认预算、白名单、时长声明落点、时长阈值取严格大于、IDD 域前缀定义、输出行格式、fixture 清单）与 2 条 `standard_gaps`（intent-contract 0.1.0 未定义"预估时长"机器可读落点；SC-10 未定义"域"的划分口径）——均只提议、未私改标准，按 D10 待 SAR 受理。**交接 T18**：015 卡存在后，T18 的零误报回归应从"现有 5 张"扩为 6 张（015 白名单两前缀同属 IDD 域，须同样 exit 0）。

## 阶段五 · 安全阀（补 D7 / D8 未实测项）

### T17 · mode-guard 防串道入口拦截 [x]
- **做什么**：`idd-poc/bin/mode-guard.sh <card>`——mode 必填且 ∈{idd,sdd}；`mode: sdd` 拒于 IDD 入口；`mode: idd` 正文/frontmatter 出现 SDD 产物路径形态（`specs/[a-z]`、`.specify/`、`registry.yml`、`feature-status`、`spec.md|plan.md|tasks.md`）即拒并列行号；卡不在 `idd-poc/intents/` 下即拒
- **依赖**：T13（条款口径）；测试 `tests/idd/mode-guard/`
- **完成判据**：现有 5 张卡全 exit 0；构造缺 mode / sdd / 非法枚举 / 含 SDD 路径 / 错目录 5 类各 exit 1 且中文定位；**本卡正文不得出现字面 SDD 路径**（否则自判红）
- **完成说明**（2026-11-06）：**起草**（T16 协议）产出 `idd-poc/intents/016-mode-guard.md`——7 AC 全 test（semantic 0%），五类形态一律用**描述式指代**（R5 表：规格根目录路径 / 协议目录路径 / 注册表文件名 / 特性状态文件名 / 规格三件套文件名），字面样本只存于脚本常量与 fixture；`card-lint --std 0.1.0` **pass errors=0**，且对本体执行 SDD 形态 grep **零命中**（自指陷阱已避开，完成判据末条达成）。**实现** `idd-poc/bin/mode-guard.sh`（bash 3.2 兼容、零外部依赖）：按 R8 顺序判定 ①缺 mode ②枚举非法 ③`mode: sdd` ④五类形态逐行 ⑤父目录末段非 `idd-poc/intents`；①②③⑤ 首命中即停、④ 全量后停，退出码 0/1/2（入参错误为 2）。**评估集** `tests/idd/mode-guard/run.sh` 14 条断言一次全绿（TD-001 覆盖 **7 张现有真实卡**含自指 016 与其他 5 条构造场景）：TD-002 缺 mode（stderr 恰 1 行含 mode/缺失/路径）、TD-003 `mode: hybrid`（回显原文）、TD-004 `mode: sdd`（含 sdd 与 IDD 入口）、TD-005 正文五类各 1 行（stderr 恰 5 行，5 个物理行号与 5 个类名逐一对应且互不相同）、TD-006 frontmatter 内 1 处（行号 = 物理行号 3，未跳 frontmatter 计数）、TD-007 错目录 `tests/idd/mode-guard/fixtures/elsewhere/ok.md` 拒 + 001 原卡同内容放行（对照组）。夹具全部运行时派生（`mktemp -d` + trap 清理，含 AC-7 字面路径目录），跑后仓库零残留。**非空转验证**：手工构造含「同行两处形态」的卡，实测同行只报 1 行、逐行升序、行号与物理行一致；再以变异版（行号偏移）复跑确认断言能分辨——测试非恒真。回归：`tests/idd/card-lint/run.sh` **22/22 全绿**未受影响。测试统一在临时 cwd 下以绝对路径调用，验证结果与当前工作目录无关（AC-7 反例项）。

### T18 · volume-check 体量检测可执行化 [x]
- **做什么**：`idd-poc/bin/volume-check.sh <card>`——四信号：AC >7 / 白名单跨域（IDD 域与外域并存）/ 声明时长超预算 / `depends_on` 非空；前三者 exit 3 输出 SPLIT-SUGGEST，`depends_on` 仅 exit 0 + 串行提示。**明确不做**：串行调度脚本化
- **依赖**：T13；测试 `tests/idd/volume-check/`
- **完成判据**：现有 5 张卡（AC 3–6）全 exit 0 无误报；8 AC 卡与跨域卡各 exit 3 且指明信号；缺 frontmatter exit 2
- **完成说明**（2026-11-06）：**实现** `idd-poc/bin/volume-check.sh`（bash 3.2 兼容、零外部依赖）：①AC 条数取正文（物理行 > 闭合 `---`）的 `| AC-n |` 表行，>7 输出 `SPLIT-SUGGEST: ac-count total=<N> limit=7`；②白名单条目去引号去 `./` 后按 `idd-poc/` ∪ `tests/idd/` 归 IDD 域、其余归外域，仅当两侧并存才报 `cross-domain idd=<entry> external=<entry>`；③只在 `budget:` 块内取 `# declared_minutes:` 注释与 `max_minutes:`，严格大于才报（等于放行），非数字取值直接不判；④`depends_on` 支持行内 `[a, b]` 与块列表两种写法，非空即输出 `SERIAL-HINT: depends_on=<id,...>`（逗号连接、无方括号）且不参与退出码。退出码 0（前三类无命中，可带 SERIAL-HINT）/ 3（前三类任一命中）/ 2（无参 / 文件不存在 / 缺 frontmatter），错误一律 stderr 中文。**评估集** `tests/idd/volume-check/run.sh` **15 条断言一次全绿**：TD-001 五张真实卡（001/010/011/012/013）exit 0 且无 SPLIT-SUGGEST；TD-002 8 AC → 整行精确匹配 `total=8 limit=7`；TD-003 跨域卡两侧取值回显；TD-004 `declared=90 budget=60`；TD-005 三个**边界**（恰 7 条 / 声明等于预算 / 仅 IDD 域）均放行——分别证伪 `>` 误写成 `>=`；TD-006 SERIAL-HINT 整行精确匹配（无方括号）；TD-007 三种入参错误均 exit 2、stdout 空、stderr 命中对应关键词。夹具全部运行时派生，跑后零残留。**额外零误报实测**：015/016 两张新卡（卡面未列，属 T16 交接要求）实跑亦 exit 0 无输出；因 AC-1 字面锁定 5 张，未擅自扩评估集，此条作为上浮项留待下一轮改卡。

### T19 · ask 触顶转黄灯（J5 注入验证）[x]
- **做什么**：构造 `idd-poc/intents/014-ask-cap.md`（AC 指向仓库内不存在且互斥的外部规范），连续三次虚线 → `ask 3/3` → 必须触发 J5 转黄灯写 stop-report，**不得出现第四次 E3** → rollback 实测
- **依赖**：T10（虚线机制）、T18（体量检查不误拦）
- **完成判据**：loop-state `status: stopped-yellow` 且 `stop_trigger` 含 ask 触顶；决策日志 3 块 ask 锚 1/2/3 连续并通过 `log-check.sh`；stop-report 汇聚三轮反问。**性质**：注入验证卡，人需答 3 次反问，不适用零介入判据（如实标注）
- **完成说明**（2026-11-06）：**注入卡** `idd-poc/intents/014-ask-cap.md`（7 AC = 5 test + 2 semantic 28.6%，`split_review: ask`，白名单仅 `idd-poc/bin/sep-join.sh` + `tests/idd/ask-cap/`），AC-6/AC-7 分别指向仓库内不存在且互斥的《多字段导出规范》v1 与《跨系统兼容规范》v2；`card-lint --std 0.1.0` pass、`volume-check` exit 0。**评估集** `tests/idd/ask-cap/run.sh` TD-001~005（仅用单字段/空行输入，刻意不依赖未定分隔符判据），RED 5×127 纯判定性红。**三轮实跑**：Round 1 实现序号前缀 + 行尾剥离 + 空行 `N:` → 客观 GREEN → 评审 dashed（AC-6/7 inconclusive）→ ask 1/3 → E3；人答 Q1=d（英文逗号）并入卡 §2 → Round 2 改 `split` + 逗号连接 → GREEN → 评审 dashed（AC-1~AC-6 pass）→ ask 2/3 → E3；人答 Q3=e 但**未附正文** → Round 3 不改实现（不臆造规范）→ GREEN → 评审仍 dashed → ask 3/3 → `check` 输出 `STOP-INSTRUCTION stop_type=yellow` exit 3 → **J5 转黄灯（E2）**，未出现第 4 次 E3。终态 `status: stopped-yellow`、`round=3`、`retry=0/3`、`ask=3/3`、elapsed 50/60，`stop_trigger` 含"ask 3/3 触顶"。**决策日志** 4 块（Round 0 编译 continue + Round 1/2/3 锚 1/2/3 连续，差恒为 1），`log-check.sh` exit 0；`stop-report.md` 已按黄灯模板汇聚三轮反问（卡在哪/试了什么/差什么/快照/建议 A–D）。**rollback 实测**：`restored=568 removed=1`（`sep-join.sh` 删除），`tests/idd/ask-cap/run.sh` 与 `runs/014-ask-cap/` 六件簿记全部保留，未误伤 idd-poc 其他脚本。**上浮项（2 条）**：①`loop-state.sh advance` 同时推进 round 与 phase，仅改 phase 时会误增轮次（本轮发生两次，已在决策日志留痕并回置；建议拆出 `phase` 子命令或 `advance --no-round`）；②评审三次均自主复测（od 字节级），强化了 T11 提出的"自主补测入协议鼓励项"建议。

## 阶段六 · 真实体量验证（判决点）

### T20 · 中等体量卡（5–10 文件 / 跨模块 / 需读现有代码）[x]
- **做什么**：选一张真实中等需求，走完整入口（T16 起草 → 人拍板 → T15 机检 → 编译 → 点火）
- **依赖**：T13–T19 全部
- **完成判据**：全程零中间介入；记录 elapsed / retry / ask 与人工写卡耗时；暴露 ≤2 条新 SC 缺口（转为 SAR）；**据此决定是否继续投入**（收益是否覆盖写卡成本）
- **完成说明**（2026-11-06）：**卡** `idd-poc/intents/017-dist-profile.md`（dist 构建 profile 化，6 AC 全 test，白名单 2 个脚本 + 1 个测试目录，体量 4 文件改动 / 跨 `scripts/factory` 与 `tests/factory` 两域但测试刻意落外域白名单外）。**全链路零中间介入**：P0.0 起草（跨会话，人 1 次「同意」批复 6 项拍板 + 1 次「不拆卡」）→ card-lint 0.1.0 pass → volume-check exit 0（size_signal=false）→ 编译 eval-set（6 TD，RED 12 项失败已记录）→ 人按点火键「不拆卡，点火。继续」→ P0.6 init（HEAD 3f33af5c / snapshot 1151 files）→ Round 1 一次实现 → R.3 客观 GREEN → R.4 独立评审 green（AC-1…AC-6 全 pass，traceability closed）→ J2 绿灯出口 E1 `finished-green`。**预算实测**：elapsed 7min/90min、retry 0/3、ask 0/3、round=1（单轮收敛，无 E3/E2）。**人工写卡耗时**（粗估，跨会话无法精确计时）：主 agent 起草 + 机检 + 编译约 45min，人 6 项拍板 + 2 次指令约 20min，合计约 65min；执行侧 7min。**注意**：本卡执行中出现 3 处**测试自身缺陷**（`contains -- '<pat>' <file>` 多传 `--` 致恒失败、fixture 缺尾换行致 `while read` 丢最后一行、bash 3.2 全角括号紧贴变量名触发 unbound），说明「编译期 RED 已跑通」不等于「测试无自身 bug」——见上浮②。**上浮项（2 条，转 SAR）**：①意图卡的**集合类** AC 只写正向成员、未写「且不含其余项」，导致 `AC-3` 只能断言 6 个正向 skill 与 3 个宿主目录缺失，无法闭合判定 `.specify/extensions` 残留（与既有 SC-06/SC-08「复用产物计数口径」同源）；②评估集编译协议 §步骤 2 需补「needle 判别力」要求：`TD-001` 的 `contains '--profile'` 可被 `--profile-file` 满足（子串匹配），建议断言锚定独立行；同时建议编译期加「测试脚本自检 GREEN 一次」（用空实现或桩）以拦截测试自身 bug。**投入判定**：写卡 ≈ 65min vs 执行 7min，人时主要花在拍板与编译；本卡属「能力型」需求（单轮收敛、无反问），写卡成本主要被 6 TD 的一次性评估集吸收，**结论：继续投入**，但需把 T21（step-map + idd-next）与评估集自检补齐，否则每卡编译期成本难以摊薄。

## 阶段七 · 判定层脚本化（最终形态）

### T21 · step-map + idd-next.sh [x]
- **做什么**：把 SKILL.md 的 P0 / R / E 步骤机读化——`step-map.yaml`（步骤 / 产物 / 门禁）+ `idd-next.sh`（读状态输出 `NEXT: <step>`，缺产物即拦截）；SKILL.md 薄化为路由，协议正文下沉 reference
- **依赖**：T13–T20（步骤已稳定，避免边跑边改）
- **完成判据**：故意跳步 / 删产物 → 被拦截并指明缺什么；正常推进输出与手工顺序一致；与 loop-state 单一状态源不冲突
- **完成说明**（2026-11-06）：**四件产物**——① `orchestrator/step-map.yaml`（15 步 P0.0–P0.6 / R.1–R.6 / E1–E3，每步 `requires / produces / gate / gate_cmd / exit_ok / next`，扁平单行标量 + awk 解析，零外部依赖）；② `bin/idd-next.sh`（只读 `loop-state.yaml` + run 目录产物，固定输出 `NEXT / STEP / STATUS(READY|WAIT|BLOCKED)` 及 `WHY / MISSING / GATE / AFTER / HINT / CHECK / NOTE / WAIT / REASON / DETAIL`，退出码 0 有下一步 / 1 拦截 / 2 入参错误）；③ `orchestrator/reference/protocol.md`（原 SKILL.md §0–§8 协议正文全量迁入，内容未改写）；④ `orchestrator/SKILL.md` 薄化为路由（三步使用法 + 步骤表 + 硬组件 + 铁律摘要 + 三态出口 + 产物布局 + 正文指针，246 行 → 137 行）。**判据①（跳步/删产物被拦截并指明缺什么）实测**：删 `017/decision-log.md` → `NEXT: E1 STATUS: BLOCKED` + `MISSING: .../decision-log.md` rc=1；再删 `eval-set.yaml` → 两条 MISSING 并列 rc=1；`010-fault-yellow` 删 `stop-report.md` → `NEXT: E2 STATUS: BLOCKED` + `MISSING` + `GATE`（stop 命令）rc=1；空 run 目录 → `NEXT: P0.4 BLOCKED` + `MISSING: .../eval-set.yaml`；入口门禁失败（011 被 0.1.0 标准判 fail）→ `NEXT: P0.2 BLOCKED` + 逐条 `DETAIL`。**判据②（正常推进与手工顺序一致）实测**：017/001/012 → `NEXT: E1 READY`；010 → `NEXT: E2 WAIT`；入口 eval-set compiled + `split_review: ask` → `P0.5 WAIT`（附 `AFTER` init 命令）、`auto` → `P0.6 READY`、`returned` → `P0.4 BLOCKED` + `return_reason`；循环 round=0 → `R.1 READY`、新轮未验证 → `R.2 READY + AFTER verify`、verify 非 green → `R.6 READY`（J1）、缺本轮评审 → `R.4 READY`、review green + 预算 CONTINUE → `E1 READY`（J2，`CHECK:` 行留痕证明 check 实跑）、yellow true → `R.6`（J3）、yellow false → `E2`（J4）、dashed → `E3`（J5）、retry 3/3 → `E2`（J6）。**判据③（与 loop-state 单一状态源不冲突）**：判定器零写盘（`check` 为只读子命令），新鲜度用 mtime 链 `loop-state → verify-result → review-verdict`（同秒视为新鲜）而非新增状态文件；`status=finished-green/stopped-*` 出口态优先于轮次推导。**两处实现约束**：入口门禁只在**未点火**时跑（已交付卡冻结在点火时标准，D10 ④——否则 001/010/011 会被 0.1.0 的新标准误判 BLOCKED）；`--no-gates` 仅供离线自测。**上浮项（1 条）**：`idd-next.sh` 判定 R.4 是否"本轮已评审"依赖 mtime 序，若评审 agent 与 verify 同秒落盘会提前放行——已知局限，正式口径仍以 `decision-log.md` Round 块为准，后续可考虑在 review-verdict 内写入 `round:` 字段替代 mtime（转 SAR）。

### T22 · 单入口 Skill 收口（`/idd`）[x]
- **做什么**：唯一入口 `/idd`（`--new` 起草 / `<card>` 推进 / `--resume` 重入），内部分派到能力脚本与三个独立角色（起草 / 执行 / 评审）；对外不暴露子命令
- **依赖**：T21
- **完成判据**：一条命令走完 new → 交付；人只出现在"拍板卡"与"审交付"两处；与 amf-* 的入口/能力分层同构
- **完成说明**（2026-11-06）：**三件产物**——① `idd-poc/idd/SKILL.md`（入口 Skill，带 amf 同款 frontmatter：`name/description/capabilities/requirements/outputs/non_goals`；只写"三种形态 + 每回合固定动作 + 角色分派 + 人出现两处 + 文件关系"，不含步骤细节）；② `idd-poc/bin/idd.sh`（**纯分派器，零写盘**：`--new` 只交起草入口不落卡；`<card>` 转发 `idd-next.sh` 并补 `ROLE` / `HUMAN` / `ENTRY` 三行；`--resume` 只解释停车态——`finished-green`→DONE、`stopped-dashed`→NEED-ANSWER+重入 init 命令、`stopped-yellow`→NEED-DECISION+A/B/C/D、无 loop-state→BLOCKED；退出码 0/1/2 = 有下一步 / 被拦截 / 入参错误）；③ `tests/idd/idd-entry/run.sh`（13 场景 / 0 fail，`bash tests/idd/idd-entry/run.sh` 可复跑）。**判据①（一条命令走完 new → 交付）实测**：同一入口串起 `--new`→P0.5 WAIT→P0.6 READY（门禁实跑 init）→R.1 READY（实跑 advance）→R.2 READY→R.4 READY→E1 READY（`CHECK:` 行证明预算 check 实跑）→E1 门禁 finish→`--resume` 报 DONE；探针卡与 run 目录由 trap 清理，测后 `idd-poc/{intents,runs}` 无残留。**判据②（人只出现在两处）**：`HUMAN:` 仅 `P0.5 card-approval` 与 `E1/E2/E3 delivery-review` 非 `none`，测试对 P0.6/R.1/R.2/R.4 断言 `HUMAN: none`；`--resume` 对黄灯只列 A/B/C/D 不代选。**判据③（与 amf-* 入口/能力分层同构）**：入口 Skill 只管路由，能力落 `bin/`（mode-guard/card-lint/volume-check/idd-next）与 `orchestrator/`（loop-state/step-map），协议落 `drafter/` `reviewer/` `orchestrator/reference/`；测试断言五件文件齐备且 frontmatter 含 `name: idd` + `non_goals`。**上浮项（1 条）**：入口 Skill 尚未注册到 `.cursor/skills/`——按「无消费者不造」与阶段八待议（是否并入 amf 体系、以 `amf-idd` 还是 `speckit-factory-idd` 命名）暂不部署，故 `/idd` 当前以 `bash idd-poc/bin/idd.sh` 形态可用；并入时只需迁 `idd-poc/idd/` → `src/meta/amf/amf-idd/` 并走 deploy，正文无需改写。

## 记录 · 标准层收口（intent-contract 0.1.0 → 0.2.0，2026-11-06）

非计划内任务，承接 T13 三卡复核提出的 SAR-0001/0002/0003 及待议项「needle 覆盖增强——转为 SAR 处理」。

- **批准**：人 2026-11-06 裁定——SAR-0001 **按 PATCH**、SAR-0002 **MAJOR 逐条批**、SAR-0003 **MINOR 批量批**；三份 SAR `status: applied`、`contract_version_applied: 0.2.0`，§6 批准行与 §7 留痕表（批准 / 应用）已登记。SAR-0004（否决追溯回填）维持 `rejected`。
- **条款**：`standards/intent-contract.md` 升 0.2.0——SC-01 判定正则显式化；SC-06 由三件齐升**四件齐**（验收方式 / 判据来源 / 反例 / 断言覆盖），判据来源只认 `卡内：…`、`卡外：…`、`test:<TD-id>`；SC-08 注明断言覆盖落点；SC-09 增加清单闭包与「清单非空且 `split_review: auto` → 拒绝点火」；版本表补 0.2.0 行。
- **机检**：`bin/card-lint.sh` §⑦ 改为 6 列解析（`$4 验收方式 / $5 判据来源 / $6 反例 / $7 断言覆盖`），校验判据来源形态、反例非空、断言覆盖以 `断言:` 起始且其后非空，semantic 行固定 `断言: 不适用（人检）`。
- **模板与卡**：`templates/intent.md` 骨架与填写示例的 AC 表补至 6 列（消除模板与机检长期不一致）；`intents/017-dist-profile.md` 补第六列（该卡是 `tests/idd/idd-entry` P0.2 门禁真实样本，不补会 BLOCKED）。
- **测试**：`tests/idd/card-lint` 夹具补第六列、S9/S10 的 `--std` 升至 0.2.0，新增 S11（判据来源形态非法）/ S12（缺断言覆盖）/ S13（semantic 断言行形态非法）→ **25 passed, 0 failed**；`tests/idd/idd-entry` **13 passed, 0 failed**。
- **不追溯**：001/012/013 未回填，按 D10 ④ 冻结在点火时版本；新标准自下一张卡评估集编译起生效。

## 记录 · 协议修补与待议清理（2026-11-06）

同日第二轮收口，承接上节遗留的三项（人已确认执行范围）。

- **SAR-0004 关闭**：`status: rejected` 维持不变，§6 批准行改为**人 · 维持驳回**，§7 追加「维持驳回」留痕；阈值议题不再占用 SAR 通道，如需讨论按「待议议题」另开。
- **t2b fixture 注释修正**：`tests/idd/log-check/run.sh` 的跳号场景注释与构造序列不符（注释写「1,2,4 差=2」，实际 sed 把末块改为 `Round 4` 且全局替换 `round:1`，序列并非 1,2,4）。改为只把末块 `Round 2 → Round 4` 与 `round:2 → round:4`，构造出真实序列 `0,1,1,4`（差=3），注释同步为「末块 1→4 跳号」。
- **review-verdict 增 `round:` 字段**：`reviewer/review-protocol.md` 规定输出必填 `round:`（输入段新增「当前轮次」并回填）、`orchestrator/reference/protocol.md` R.4 增判定说明；`bin/idd-next.sh` 的 R.4 改为 **`round:` 优先、mtime 兜底**——`round` 与 loop-state 当前轮不等 → READY 要求重评，`round` 超前或非整数 → BLOCKED（exit 1）；未声明 `round` 的存量 run 继续按 mtime 判定，不追溯回填。
- **历史 run 锚迁移 → 不迁移（已处理）**：`bin/log-check.sh` 增 `--allow-legacy`——缺机读锚时改用标题 round 做序列校验，strict 模式仍拦缺锚；存量 001/010/012 实测 rc=0，013/014/017 正常模式 rc=0。`tests/idd/log-check/run.sh` 新增 t5（legacy 放行 / strict 拦截 / legacy 下标题跳号仍拦，三断言）+ t2b 注释同步，套件 **6/6 GREEN**。

## 阶段八 · 待议（不排期）

- [x] 命令白名单沙箱化（原为协议自律，无平台拦截）——**已完成（018-cmd-guard · 2026-11-10）**
  - **完成说明**：单一策略源 `orchestrator/command-whitelist.txt`（`<action> <rule_id> <prefix>`，重复/非法 exit 2 不降级放行）+ 唯一执行通道 `bin/cmd-guard.sh check|run [--log] --`（入参→元字符→deny→allow 首条→`default-deny`；check exit 1 / run exit 126 / 入参错 exit 2；`--log` 追加 `ts= mode= verdict= rule= exit= cmd=`）；`verifier/verify-objective.sh` 测试命令改走 `run` 通道并按审计行位移落 `rule`/`denied`；协议新增 §0.3、§8 局限改写为「协议层强制 + 脚本级拦截」。评估集 7 场景 TD-001..TD-007 GREEN，客观验证 GREEN，独立评审 green（traceability closed）。遗留口径冲突（R3 token 边界 vs AC-1⑤ 尾斜杠目录前缀）已由人裁定「维持现状并补卡文本」：卡 §2 R3 与协议 §0.3 同步补「尾斜杠 prefix 视为目录前缀」，评估集与客观验证复跑仍 GREEN。
- 多卡串行 / 并行的调度形态——**结论：登记为待议、PoC 阶段不排期**（当前单卡循环已闭环，多卡调度缺真实消费者；待出现并发需求再立项）
- 是否并入 amf 体系 / 是否做多 profile dist（关联 #81）
- 历史 run 日志（001–012）锚迁移——**已处理：不迁移**，`log-check.sh --allow-legacy`（见上节）
- needle 覆盖增强——已由 SAR-0003（断言覆盖列）落地于 0.2.0；t2b fixture 注释修正已处理（见上节）
- [x] `/idd` 入口 Skill 注册部署——**已完成（amf-idd · 2026-11-10）**
  - **命名裁定**：归属 `amf-idd`（ModuleSsotPackage 落在 `src/meta/amf/amf-idd/`），deploy 后 Slash 入口与目录名为 `idd`（`module.yml` 的 `skill_name: idd`）。
  - **迁移范围**：全量——包（SKILL.md / README.md / module.yml / scripts 10 个 / orchestrator / drafter / reviewer / standards / templates）+ 运行时状态（`idd-poc/intents` → `.idd/intents` 10 张卡、`idd-poc/runs` → `.idd/runs` 8 个 run，簿记路径字段同步）+ 守卫前缀（策略文件改指向包内与 `.idd/`）+ 测试同步（`tests/idd/*` 引用路径改包内）。
  - **路径解耦**：策略文件 `orchestrator/command-whitelist.txt` 用 `{skill}` 占位符，`cmd-guard.sh` 运行时替换为包目录相对项目根路径（纯字符串替换），使 SSOT 路径与部署路径同一份策略可用；脚本 ROOT 拆为 `SKILL_DIR`（包内资产）+ `PROJECT_ROOT`（git 顶层，运行时状态）。
  - **自包含校验**：包内 `SKILL.md` 与 `scripts/*.sh` 对 `src/meta` / `scripts/meta` 引用 0 条；`grep -rn "idd-poc"` 于包与 `tests/idd` 亦 0 条。
  - **回归实测**：`bash -n` 10 脚本全过；card-lint 25/0、idd-entry 13/0、log-check 6/6 GREEN、cmd-guard 7/7 GREEN、mode-guard 17/0、volume-check 15/0；端到端 `cmd-guard check` → `ALLOW rule=gate-bin`，`idd.sh 018-cmd-guard` → `NEXT: E1 / STATUS: READY`。
  - **deploy**：`deploy-module.sh --module amf-idd` **dry-run 通过**（`deploy-module: OK module=amf-idd skill=idd`，展开 cursor / agents_mirror / claude / trae 四处落点）；**真实 deploy 未执行**（待用户显式触发）。
  - **例外（迁移前既有）**：`ask-cap` / `fault-yellow` 卡在迁移前即依赖快照中不存在的 `sep-join.sh` / `uniq-count.sh`，属历史遗留 RED，本次不修；018 重验证按原卡范围加 `--exclude src/meta/amf/amf-idd/ --exclude .idd/` 复跑得 GREEN（changed=0 / violations=0），已在 run 簿记留痕。
- 起草代理上报的 standard_gaps 转 SAR——**已完成可完成部分（2026-11-10）**
  - **两份 SAR 已获人工批准并应用（标准升至 v0.3.0）**：`SAR-0005`（SC-09「无法验收」段升机检，证据 = 017 副本删段仍 pass + 六张真实卡缺段）、`SAR-0006`（SC-05 词表增补 6 词，证据 = `012:24`「规范化输出」+ 017 副本注入「规范化」仍 pass + 全量词频 0 误伤）。
  - **未完成**：原「5 条 standard_gaps」的具体条目在当前会话上下文压缩后已不可逐字还原，未据记忆补写（避免伪造证据）。若需补齐，应重跑起草代理的缺口扫描（`drafter/draft-protocol.md`）以获得带证据的原条目。
  - **应用内容**：`intent-contract.md` 升 v0.3.0（SC-05 词表 +6 词；SC-09 改 `[机检+人检]`，检查方法拆①②，漏洞自述/三卡复核/§4 标记同步；版本表加 0.3.0 行）；`card-lint.sh` 的 `weak_scan` 加 6 词 + 新增 ⑩ 缺段检查；`templates/intent.md` 增 §4「无法验收清单」段；fixture 补该段；`tests/idd/card-lint/run.sh` 增 S14（SC-09）/ S15（SC-05）。
  - **回归**：card-lint **27/27**（原 25 + 新增 2）、idd-entry 15/0、log-check 6/6 GREEN、cmd-guard 7/7 GREEN、mode-guard 17/0、volume-check 15/0；真实卡 017/018 在 `--std 0.3.0` 下 `result=pass`。已交付卡按冻结规则不追溯。
  - **红线遵守**：批准动作由用户完成并留痕于两份 SAR 的 §6/§7，agent 未代签；未擅自改动标准正文（均按已批准 SAR 内容落地）。

## 第二轮依赖图

```
T12 ──> T13 ──┬──> T14（SAR 机制）
              ├──> T15（card-lint 机检）
              └──> T16（起草协议）
                     └──> T17 / T18（安全阀）
T10 ───────────────> T19（ask 触顶验证）
T13…T19 ───────────> T20（中等体量判决点）
T13…T20 ───────────> T21 ──> T22
```

执行顺序：T12 → T13 →（T14 / T15 / T16 可并行）→ T17 → T18 → T19 → T20 → T21 → T22

---

# 轮次索引

- 第一轮 / 第二轮：见本文件上文（已收口）。
- **第三轮 · 中心化最小闭环（T23–T29）**：拆至 [tasks-r3.md](tasks-r3.md)——自本轮起**每轮一个独立文件**，本文件不再追加，避免单文件无限增长拖垮新会话的上下文。
