# 决策日志 · 017-dist-profile

| 项 | 值 |
|---|---|
| card_id | 017-dist-profile |
| intent_card | idd-poc/intents/017-dist-profile.md |
| loop_state | idd-poc/runs/017-dist-profile/loop-state.yaml |
| git_snapshot | 3f33af5c1a2e22fa2588e34eb528c550f78ebbe0 |
| started_at | 2026-11-06T17:23:14+08:00（P0.6 点火） |

---

## Round 0 · 点火
<!-- round:0 outcome:continue -->
- **时间**：2026-11-06T17:23:14+08:00
- **决定**：人按点火键（P0.5 回复"不拆卡，点火。继续"）后 init 新建 run；本轮不做任何代码改动，仅登记评估集引用 `idd-poc/runs/017-dist-profile/eval-set.yaml`（6 条 TD ↔ AC-1…AC-6 全 `test` 覆盖，semantic 空）。**决定不动什么**：不拆卡（体量检查 size_signal=false，人明确"不拆卡"）；不改 `parse_yaml_list` 既有语义（只在其外层新增调用时机，不动解析逻辑）；不在本卡扩展 commit/push。
- **依据**：意图卡 `split_review: ask` + `write_whitelist` 三项 + `test_commands` 单条聚合（`bash tests/factory/build-dist-profile/run.sh`）；P0.6 协议（`SKILL.md`）；loop-state `round=0 retry=0/3 ask=0/3 max_minutes=90`。
- **结果**：continue

## Round 1 · 拆解与执行
<!-- round:1 outcome:continue -->
- **时间**：2026-11-06T17:24:00+08:00 — 17:30:00+08:00
- **决定**：内层拆解三片：①`build-dist.sh` 前置「参数解析 → profile 解析/校验 → 产物根推导 → dry-run 早退 → 写盘前一次性一致性校验」，②产物内 profile 固定落位 `config/factory-profile.default.yaml` 并删其余变体，③`generate-version-artifacts.py` 新增 `--profile-id` 写入 manifest。实现取舍：`--profile`/`--profile-file` 互斥、未知参数/缺值/文件缺失/`profile_id` 非法/`host_target` 非法一律 exit 2（用法错误）；bundle 与 skill 缺失一律 exit 1（构建前置条件不满足）；`DIST_ROOT` 显式设置优先于 profile 推导（与既有环境变量语义一致）。**决定不动什么**：不动 `_clean_meta`、`_copy_skill_amf`、四宿主部署逻辑与 `HOST_SKILLS_EXEMPT`；不在循环内跑默认构建写仓库 `dist/`（默认路径用沙盒 `DIST_ROOT` 实跑验证）；不 commit/push。
- **依据**：意图卡 §2 约束 C1–C7 与 §3 AC-1…AC-6；测试片 TD-001…TD-006 断言（`run.sh` 62 checks）；既有脚本行为（步骤 2/6/7/9 的拷贝口径）。
- **结果**：continue。执行中三处**自身缺陷**就地修复（均在白名单内）：①`run.sh` 静态门禁与 TD-002 三处 `contains -- '<pat>' <file>` 多传一个 `--`（函数签名已是 `grep -q -- "$1" "$2"`），导致 `$1` 成为 `--`、`$2` 当文件打开 → 恒失败（exit 2），改为去掉多余 `--`；②`fixtures/*.yaml` 三个文件末尾缺换行，`while read` 丢最后一行列表项 → `host_skills` 解析为空、`bridge_extension_bundles` 空导致错误信息不含缺失名，补齐结尾换行；③bash 3.2 多字节边界——`"$PROFILE（profile: …）"` 中 `$PROFILE` 紧贴全角括号被并入变量名，触发 `unbound variable`，改为 `${PROFILE}`。

## Round 1 · 验证与判定（收束）
<!-- round:1 outcome:green -->
- **时间**：2026-11-06T17:31:04+08:00
- **决定**：R.3 客观验证 GREEN（`tests: pass`、`whitelist: pass`，changed=2 violations=0）；R.4 按 `review-protocol.md` §5 spawn 独立评审（Explore 只读子代理，未给本日志与任何执行意图）；R.5 预算 `CONTINUE（round=1 retry=0/3 ask=0/3 elapsed=7min/90min）`；J2 命中 → 绿灯出口 E1，`finish` 登记 `finished-green`。评审备注的唯一可疑点（`--help` 用例中 `contains '--profile'` 子串匹配可被 `--profile-file` 满足）已由 `usage()` 实文核对为真，判 pass，不做就地消化，**上浮为评估集编译协议改进候选**（needle 宜锚定独立行）；另**上浮** 1 条本卡缺口：`AC-3` 未约束 `.specify/extensions` 里非 profile bundle 的残留判定（当前实现按 bundle 逐项拷贝，天然无残留，故不新增断言）。
- **依据**：`verify-result.yaml`（verdict GREEN，test exit 0）；`review-verdict.yaml`（`review_verdict: green`，AC-1…AC-6 全 pass、`traceability.status: closed`、`uncovered_acs`/`orphan_tests` 空）；`loop-state.sh check` exit 0。
- **结果**：green