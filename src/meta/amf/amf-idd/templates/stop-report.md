# IDD 停车报告模板（stop-report.md）

> 用途：循环停车出口的落盘产物。**两种停车共用本模板，`stop_type` 区分**（D1 三态出口中的两个非绿灯态）：
> - `yellow` —— 黄灯：预算触顶（retry / time / ask 任一超限，D2）
> - `dashed` —— 虚线：缺关键信息，反问用户后停车-重入（D1 / D4 平台限制变通）
>
> 结构：frontmatter（机器可读，**T5 状态机停车时写入**，字段与 loop-state 对齐）+ 正文（人读，供 D1 审阅端决策）。
> 落位约定：`.idd/runs/<card_id>/stop-report.md`（与 loop-state 同目录）。
> 停车后**选择权在人**：续跑 / 改卡重入 / 回退快照，agent 不得自行重启循环。

---

## 模板骨架

```markdown
---
# ===== T5 状态机停车时写入（机器可读）=====
card_id: 001-<slug>            # 意图卡标识
stop_type: yellow              # yellow=预算触顶 | dashed=虚线反问
stop_time: "2026-11-05T18:00:00+08:00"
loop_state: ".idd/runs/<card_id>/loop-state.yaml"   # 状态文件（重入时 T5 据此恢复计数）
rounds_used: 3                 # 已消耗循环轮次
budget_snapshot:               # 触顶时刻各预算项计数（已用/上限）
  retry: 3/3
  minutes: 47/60
  ask: 1/3
trigger: "retry 触顶"          # yellow=触顶的预算项 | dashed="missing-info: <一句话缺什么>"
git_snapshot: "idd-snap/<card_id>/start"   # 意图卡起点快照引用（回退锚点，D6 硬边界③）
---

# 停车报告 · <card_id>

## 黄灯 · 预算触顶（stop_type: yellow 时填写本节，虚线停车删除本节）

### 1 · 卡在哪
<当前失败点：客观验证哪条命令红 / 评审哪条 AC 未过 / 编译哪步失败；附最后一轮的验证输出摘要。>

### 2 · 试了什么
<按轮次列重试历史：Round n — 改了什么（文件 + 一句话意图）→ 验证结果（过/红）→ 为何无效。引用决策日志轮次号，不重复展开。>

### 3 · 差什么
<离绿灯还缺什么：缺信息（人补）？缺能力（白名单外命令/依赖）？缺权限（凭据类，D8 原则③）？缺正确路径（前 N 轮方向性错误）？>

### 4 · 下一步建议（供人选择，agent 只建议不拍板）
- [ ] A · 补信息：把"差什么"的答案并入意图卡三段，填 `resume` 重入（计数恢复不清零）
- [ ] B · 提预算：意图卡上调对应 `budget` 项，填 `resume` 续跑（仅适合"差临门一脚"场景）
- [ ] C · 放弃：`git reset` 回退至 `git_snapshot` 起点，意图卡退回需求端重写
- [ ] D · 升级 SDD：本需求判定为过程控制型（D9 分流维度反转），转 SDD 流程重开

## 虚线 · 反问（stop_type: dashed 时填写本节，黄灯停车删除本节）

### 1 · 反问清单（≤ 剩余 ask 预算条数；每条必须答得出"不答为什么跑不下去"）
| # | 问题 | 阻塞哪条 AC | 为什么必须由人答 | 备选项（如有） |
|---|---|---|---|---|
| Q1 | <具体、可直接回答的问题> | AC-2 | <缺此信息验证器无法判定 / 执行路径分叉> | a / b / c |

### 2 · 已确认信息（人无需重复提供）
<列出本轮已从意图卡/上下文确认的关键事实，避免反问已答内容浪费 ask 预算。>

### 3 · 重入指引
答案并入意图卡对应三段（目标/约束/验收标准），并在 frontmatter 填 `resume.loop_state` 指向本报告同目录 loop-state → 重启循环。T5 恢复计数（不清零、不重置快照锚点）。
```

---

## 填写示例（黄灯 · 虚构）

```markdown
---
card_id: 001-card-lint
stop_type: yellow
stop_time: "2026-11-05T18:42:11+08:00"
loop_state: ".idd/runs/001-card-lint/loop-state.yaml"
rounds_used: 3
budget_snapshot:
  retry: 3/3
  minutes: 38/60
  ask: 1/3
trigger: "retry 触顶"
git_snapshot: "idd-snap/001-card-lint/start"
---

# 停车报告 · 001-card-lint

## 黄灯 · 预算触顶

### 1 · 卡在哪
客观验证 TD-003（mode 取值校验）连续 3 轮红：`mode=IDd`（大小写）被判非法，但意图卡示例中 mode 说明写的是 `idd | sdd`，无法确定校验器是否应做大小写归一。

### 2 · 试了什么
- Round 1 — 改用 `tr '[:upper:]' '[:lower:]'` 归一 → TD-003 过但 TD-001 意外红（合法卡输出变为非空）→ 无效
- Round 2 — 归一仅限 mode 字段 → TD-003 红（未覆盖 yaml 注释内残留）→ 无效
- Round 3 — 改逐行 sed 提取 → TD-003 红（frontmatter 多行值场景漏匹配）→ 无效

### 3 · 差什么
缺**需求侧决策**："mode=IDd" 到底算合法（归一）还是非法（严格）？这是意图卡验收标准未覆盖的语义边界（AC-3 只写了"非 idd/sdd 时报错"），属意图端信息，循环内不可自行裁定（D8 原则②：信息只上浮）。

### 4 · 下一步建议
- [x] A · 补信息：建议在 AC-3 补充"mode 校验大小写敏感"或"归一后校验"，任一口径明确后即可判定
- [ ] B · 提预算：不建议——当前不是差时间，是差语义边界
- [ ] C · 放弃：快照可回退，但 3 轮成果仅差一条口径，性价比低
- [ ] D · 升级 SDD：不需要
```
