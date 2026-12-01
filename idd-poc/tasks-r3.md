# 第三轮 · 中心化最小闭环（T23–T29）

> **新会话使用说明**：agent 开场只读两份文件——**本文件** + `src/meta/amf/amf-idd/SKILL.md`（引擎路由）。
> 其余文档（协议正文 / README / decisions.md / 一二轮 tasks.md）**按需再读**，禁止开场全量读——上下文预算留给跑卡本身。
> 一/二轮已收口，归档于 [tasks.md](tasks.md)；自本轮起**每轮一个独立文件**，不再向 tasks.md 无限追加。

> 触发：D11 决议（工厂形态与中心化交付）+ backlog 七条 P0（BK-001 / 002 / 003 / 004 / 005 / 019 / 010）转卡执行。
> 目标：跑通「hub 管理面 + registry 挂代码仓」最小闭环，用真实双仓单 feature 优先验证中心模式存档指出的两个致命劣势——① AI 执行环境复杂化 ② 反馈回路断裂——据此判决是否继续投入。
> 执行形态：每张卡仍走 /idd 全流程（起草 → 拍板 → 机检 → 编译 → 点火 → 循环）；引擎从 T23 起逐步获得多仓能力，早卡在改造引擎、晚卡才能跨仓，**顺序不可乱**。
> 分支与对外约定：沿用当前工作分支；对外动作（issue 评论 / push / MR）一律先预览、人确认后执行。

## 阶段九 · 执行根与卡模型（引擎多仓化第一步）

### T23 · 执行根解耦（BK-001）[x]
- **做什么**：引擎四脚本（idd.sh / idd-next.sh / verify-objective.sh / loop-state.sh）的 PROJECT_ROOT 从「SKILL_DIR 反推 git 顶层」改为可显式覆盖——环境变量或参数优先、git 顶层兜底；默认行为与现状完全一致（单仓零变化）
- **依赖**：无（第三轮首卡）
- **完成判据**：六个测试套件全量回归 GREEN（card-lint 27 / idd-entry 15 / log-check 6 / cmd-guard 7 / mode-guard 18 / volume-check 15）；构造「显式指定他仓为执行根」场景实测生效；未指定时行为与改前一致
- **完成说明**（2026-11-13）：卡 023-root-override 绿灯交付。四脚本各内联「执行根解析」：`--root`（仅 verify-objective.sh 新增命名参数，usage 已登记）> `IDD_PROJECT_ROOT`（四脚本，剥首尾空白、空串=未提供）> `git -C SKILL_DIR toplevel` 兜底 > `pwd` 殿后；显式根经 `cd && pwd` 归一，非有效目录 exit 2 且 stderr 含路径原文与「执行根」，不回退 git 顶层。loop-state.sh 仅显式覆盖时 cd 执行根（快照/rollback 锚定）；未覆盖时四脚本行为与改前逐字节一致。新增 tests/idd/root-override/run.sh（mktemp 夹具仓只读引擎，10 场景 22 断言）；六套件回归全绿；verify-objective GREEN（白名单 4 改 0 越界）+ 独立评审 green。run 目录：.idd/runs/023-root-override/（四件套齐）。附带上浮：cmd-guard.sh 与 volume-check.sh 同型根解析问题留后续卡（BK-001 未列）。

### T24 · 卡模型多仓字段（BK-002）[ ]
- **做什么**：意图卡模板与机检增加 feature_id / repo / domain / contract_version 字段——单仓卡全部可省略（默认本仓），多仓卡必填且 repo 须能对上 registry 登记；字段口径属标准层，条款增补走 SAR（D10 唯一入口，环内不生效、不追溯）
- **依赖**：T23
- **完成判据**：模板 + 填写示例 + card-lint 同步升级后，存量 10 张卡回归 0 误报（缺字段=默认本仓，不报错）；构造多仓卡缺 repo / domain 被拦截并中文定位；SAR 起草后留 triaged 等人批准，agent 不代签

## 阶段十 · 验证与体量按仓

### T25 · 客观验证按仓（BK-003）[ ]
- **做什么**：verify-objective.sh 多仓解析——diff 基线、快照、白名单、测试 cwd 均按卡声明的 repo 逐仓处理；越界判定以各仓执行根为锚
- **依赖**：T23、T24
- **完成判据**：单仓卡验证结果与改前一致（现有 run 回归）；双仓夹具卡（一仓有改动、一仓零改动）逐仓判定正确，越界指明所属仓

### T26 · volume-check 同仓按域（BK-004）[ ]
- **做什么**：体量检测域判定从「IDD 域 vs 外域」改为「同仓内按域」——白名单先按仓分组，仓内跨域才报 SPLIT-SUGGEST；跨仓本身不再构成体量信号（中心化后跨仓是常态）
- **依赖**：T23、T24
- **完成判据**：存量 10 卡回归 0 误报；构造「跨仓但各仓单域」卡 exit 0；「同仓跨域」卡 exit 3 且指明仓与域

## 阶段十一 · Kit 与 registry（工厂交付形态）

### T27 · Kit 打包与安装（BK-005）[ ]
- **做什么**：build 把引擎产物打成 Project Kit（版本号 + manifest + 产物清单）；install 装进干净仓生成 hub 骨架（kit.lock 锁版本、registry.yml 骨架、.idd/ 目录骨架）；upgrade 显式升版；首版 profile=center
- **依赖**：T23–T26（引擎多仓就绪后的形态才有打包意义）
- **完成判据**：干净目录 install 成功产出完整 hub 骨架；hub 内引擎可跑（探针卡走通入口门禁）；kit.lock 版本与 manifest 一致；重装 / 升级幂等

### T28 · registry 登记与 workspace clone（BK-019）[ ]
- **做什么**：registry.yml 读写与校验（仓别名 / url / 默认分支）；按登记 clone 代码仓到 workspace/（gitignored）；仓状态检查（当前分支 / 工作区干净度），异常上浮不静默
- **依赖**：T27（registry 骨架由 install 产出）
- **完成判据**：登记两个仓（本地 file:// 夹具或真实仓）clone 成功且重复执行幂等；把某仓工作区改脏后状态检查报异常；卡引用未登记仓被入口拦截

## 阶段十二 · 双仓试点（判决点）

### T29 · 双仓 MVP 试点（BK-010）[ ]
- **做什么**：真实双仓单 feature 走完整 /idd 流程——hub 装机、registry 挂两仓、一张跨仓卡点火 → 执行 → 按仓客观验证 → 独立评审 → 绿灯交付；全程记录 elapsed / retry / ask 与人介入点，**优先暴露两个致命劣势**：① AI 执行环境复杂化（跨仓上下文 / 路径 / 切换成本）② 反馈回路断裂（跨仓验证与评审延迟）
- **依赖**：T23–T28 全部
- **完成判据**：双仓单 feature 走到绿灯或如实停车（停车也是有效结论）；两劣势各给出实测证据与量化对照（对照第二轮单仓同体量卡的 elapsed / retry / ask）；产出「继续投入 / 调整形态 / 止损」三选一建议——**判决权在人**，结论升格为议题进 decisions.md
- **性质**：判决点卡，承接 D11 试点判据；结论不预设

## 依赖图

```
T23 ──> T24 ──┬──> T25
              └──> T26
T23…T26 ──────> T27 ──> T28 ──> T29（判决点）
```

执行顺序：T23 → T24 →（T25 / T26 可并行或依次）→ T27 → T28 → T29

> 卡完成时同步三处：本文件勾选 + 完成说明；backlog.md 对应 BK 行改状态（处理中 / 已完成）+《处理记录》登记一行（去向=开卡）；涉及 issue 的由 idd-backlog 流程预览确认后同步。
