# IDD · 问题与优化登记簿（Backlog）

> 用途：开发中遇到的问题、想优化的方向、新想法——先记在这里，之后一条一条处理。
>
> **填写约定**：
> - **类型**：`bug`（行为不对 / 判定口径缺陷）或 `feature`（缺能力 / 想增强）。
> - **状态**：`待处理` → `处理中` → `已完成`；`暂缓` = 依赖未就绪或裁定延后；`挂起` = 裁定不修。
> - **提出人**：谁发现的（用户 / agent 上浮，可注明卡片号）。
> - **接管人**：谁负责处理，未分配留空。
> - **标签**：Issue 归组与优先级，逗号分隔——`中心化` = D11 路线；`P0` 最小闭环必需 / `P1` 闭环增强 / `P2` 设计评估与远期。push 时随条目带到 GitLab。
> - **去向**（处理时三选一）：升格议题（`idd-vision/decisions.md` 待决议题）→ 标准变更（SAR，`src/meta/amf/amf-idd/standards/amendments/`）→ 开卡（`idd-poc/tasks.md` 对应轮次）。
> - 只追加新条目，不改写历史；处理完改状态，并在文末《处理记录》登记一行。

## 一 · 中心化与工厂化（2026-11-12 · D11 方向讨论）

| 编号 | 类型 | 内容 | 状态 | 提出人 | 接管人 | 标签 |
|---|---|---|---|---|---|---|
| BK-001 | feature | 引擎单仓假设：脚本以 SKILL_DIR 反推 git 顶层为 PROJECT_ROOT，多仓执行需可覆盖的执行根（涉及 idd.sh / idd-next.sh / verify-objective.sh / loop-state.sh） | 已完成 | 用户 | | 中心化,P0 |
| BK-002 | feature | 卡模型无 feature_id / repo / domain / contract_version 字段；中心化按"仓 × 域"拆卡需要 | 待处理 | 用户 | | 中心化,P0 |
| BK-003 | feature | 客观验证按单仓取 diff 基线与测试 cwd；多仓需按仓解析（基线 / 快照 / 白名单均按仓） | 待处理 | 用户 | | 中心化,P0 |
| BK-004 | feature | volume-check 域判定现为"IDD 域 vs 外域"；中心化后跨仓是常态，应改"同仓内按域" | 待处理 | 用户 | | 中心化,P0 |
| BK-005 | feature | Kit 打包 / 安装机制不存在：build 产物、manifest、kit.lock、install / upgrade、hub 骨架 scaffold | 待处理 | 用户 | | 中心化,P0 |
| BK-006 | feature | dist hub profile 依赖 amf #81 多 profile 机制先行 | 暂缓 | 用户 | | 中心化 |
| BK-007 | feature | 交付链自动化（push / 建 MR）、并行调度、看板、hotfix / fast-path——中心化最小闭环跑通后再议 | 暂缓 | 用户 | | 中心化 |
| BK-008 | feature | 双层验收：域内 AC 在代码仓跑（现有能力），跨端 AC 在 hub 跑（新能力：contract-check / feature-accept 门） | 待处理 | 用户 | | 中心化,P1 |
| BK-009 | feature | 交付登记：`feature_{id}_{domain}` 分支 + commit sha + MR 链接落 hub；feature 完成门要求全仓 merged（delivery-check） | 待处理 | 用户 | | 中心化,P1 |
| BK-010 | feature | MVP 试点必须优先验证两个致命劣势（中心模式存档结论）：AI 执行环境复杂化、反馈回路断裂——真实双仓单 feature | 待处理 | 用户 | | 中心化,P0 |
| BK-011 | feature | 飞书《中心模式存档》B1–B10 盲区清单，center profile 设计时逐条过（标⭐：B1 跨端联调与 mock 契约、B2 DB 迁移与契约兼容、B4 fast-path） | 待处理 | 用户 | | 中心化,P2 |
| BK-019 | feature | registry 登记与 workspace clone：registry.yml 读写与校验、按登记 clone 代码仓到 workspace/（gitignored）、仓状态检查（分支 / 干净度） | 待处理 | 用户 | | 中心化,P0 |
| BK-020 | feature | 契约层版本化与 CR：design-contract.md 唯一跨端共享层、contract_version bump、版本号 + gate 机械拦截（存档切片 002；D10 卡冻结契约的另一端） | 待处理 | 用户 | | 中心化,P1 |

## 二 · 流程与工具（历史未闭合上浮项迁移）

| 编号 | 类型 | 内容 | 状态 | 提出人 | 接管人 | 标签 |
|---|---|---|---|---|---|---|
| BK-012 | bug | loop-state.sh `advance` 同时推进 round 与 phase，仅改 phase 会误增轮次——拆 `phase` 子命令或 `advance --no-round` | 待处理 | agent（T19 上浮①） | | |
| BK-013 | feature | 评审 agent"自主补测"行为有效且超出协议最低要求——写入 review-protocol 鼓励项 | 待处理 | agent（T11/T19 上浮） | | |
| BK-014 | bug | 集合类 AC 只写正向成员、未写"且不含其余项"，判定无法闭合——转 SAR（与 SC-06/SC-08 复用产物计数口径同源） | 待处理 | agent（T20 上浮①） | | |
| BK-015 | bug | 评估集编译 needle 判别力（子串匹配可被更长选项满足，应锚定独立行）+ 编译期"测试脚本自检 GREEN 一次"拦截测试自身 bug——转 SAR | 待处理 | agent（T20 上浮②） | | |
| BK-016 | bug | ask-cap / fault-yellow 两卡依赖快照中不存在的 sep-join.sh / uniq-count.sh，历史遗留 RED（迁移前既有） | 挂起（不修） | agent（迁移记录） | | |
| BK-017 | feature | amf-idd 真实 deploy 未执行（dry-run 已过），待用户显式触发 | 待处理 | 用户 | | |
| BK-018 | feature | 起草代理曾上报 5 条 standard_gaps，原条目在上下文压缩后不可逐字还原；若需补齐应重跑缺口扫描再转 SAR | 挂起 | agent（阶段八上浮） | | |

## issue 索引（backlog ↔ GitLab 映射，工具维护）

| 编号 | issue | 最近同步评论 |
|---|---|---|
| BK-020 | #20 | 0 |
| BK-019 | #19 | 0 |
| BK-018 | #18 | 0 |
| BK-017 | #17 | 0 |
| BK-016 | #16 | 0 |
| BK-015 | #15 | 0 |
| BK-014 | #14 | 0 |
| BK-013 | #13 | 0 |
| BK-012 | #12 | 0 |
| BK-011 | #11 | 0 |
| BK-010 | #10 | 0 |
| BK-009 | #9 | 0 |
| BK-008 | #8 | 0 |
| BK-007 | #7 | 0 |
| BK-006 | #6 | 0 |
| BK-005 | #5 | 0 |
| BK-004 | #4 | 0 |
| BK-003 | #3 | 0 |
| BK-002 | #2 | 0 |
| BK-001 | #1 | 0 |


## 处理记录

（处理完的条目在此登记一行：日期 / 编号 / 去向 / 结果）

| 日期 | 编号 | 去向 | 结果 |
|---|---|---|---|
| 2026-11-13 | BK-001 | 开卡 023-root-override | 已完成（绿灯交付：四脚本执行根可显式覆盖，六套件回归 0 变化，附带上浮 cmd-guard/volume-check 同型根解析问题留后续卡） |
