#!/usr/bin/env bash
# IDD 评估集测试 · T22-idd-entry（单入口 /idd）
# 追溯标注：maps: AC-1（一条命令走完 new → 交付）/ AC-2（人只出现在拍板卡与审交付）/ AC-3（与 amf-* 入口/能力分层同构）
# 聚合判定：全绿 exit 0；任一场景失败 exit 1（客观层一票否决，D2）
# 被测物：src/meta/amf/amf-idd/scripts/idd.sh（纯分派器）+ 其分派目标 bin/idd-next.sh · orchestrator/loop-state.sh
set -uo pipefail

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$DIR/../../.." && pwd)"
IDD="$ROOT/src/meta/amf/amf-idd/scripts/idd.sh"
PROBE="t22probe"
CARD="$ROOT/.idd/intents/${PROBE}.md"
RUN="$ROOT/.idd/runs/${PROBE}"
TMP="$(mktemp -d)"

cleanup() {
  rm -f "$CARD"
  rm -rf "$RUN"
  rm -rf "$TMP"
}
trap cleanup EXIT

PASS=0
FAIL=0

ok() { echo "PASS: $1"; PASS=$((PASS + 1)); }
ng() {
  echo "FAIL: $1"
  shift
  [ "$#" -gt 0 ] && sed 's/^/    /' "$@"
  FAIL=$((FAIL + 1))
}

# run_idd <outfile> <idd 参数...> → 返回 idd.sh 退出码
run_idd() {
  local out="$1"
  shift
  ( cd "$ROOT" && bash "$IDD" "$@" ) >"$out" 2>&1
}

# check <id> <maps> <want_rc> <outfile> [整行 needle...]
check() {
  local id="$1" ac="$2" want="$3" out="$4"
  shift 4
  local rc=0 n
  # 调用方已用 $? 传入 via 第三个参数？改由调用侧比对，这里仅比对文件内容
  for n in "$@"; do
    grep -Fqx -- "$n" "$out" || { ng "$id (maps: $ac) 缺整行 [${n}]" "$out"; return 1; }
  done
  ok "$id (maps: $ac)"
  return 0
}

# gate_from <outfile>：取出 GATE 行并实跑（门禁必须实跑，不允许只读假设）
gate_from() {
  local out="$1" cmd
  cmd="$(awk '/^GATE: /{ sub(/^GATE: /, ""); print; exit }' "$out")"
  [ -n "$cmd" ] || return 2
  ( cd "$ROOT" && bash -c "$cmd" ) >/dev/null 2>&1
}

# ---------------- 场景 1：--new 交起草角色，入口不写卡 ----------------
run_idd "$TMP/s1.out" --new "$PROBE"
RC=$?
{ [ "$RC" -eq 0 ] && check s1-new AC-1 0 "$TMP/s1.out" \
    "MODE: new" "STATUS: DRAFT" "TARGET: .idd/intents/t22probe.md" \
    "HUMAN: card-approval（拍板卡：mode / split_review / 预算 / write_whitelist + 点火键）"; } \
  || ng "s1-new (maps: AC-1) exit=${RC}" "$TMP/s1.out"
[ -f "$CARD" ] && ng "s1-new (maps: AC-1) 入口自行写了卡（应只交起草角色）"

# ---------------- 场景 2：P0.5 等人拍板（入口门禁实跑通过） ----------------
# 用 017 的卡做结构样本（0.2.0 标准下可直接过 card-lint），仅改 card_id
sed 's/^card_id: .*/card_id: t22probe/' "$ROOT/.idd/intents/017-dist-profile.md" >"$CARD"
mkdir -p "$RUN"
printf 'card_id: "t22probe"\nstatus: compiled\n' >"$RUN/eval-set.yaml"

run_idd "$TMP/s2.out" "$PROBE"
RC=$?
{ [ "$RC" -eq 0 ] && check s2-ignite-gate AC-2 0 "$TMP/s2.out" \
    "NEXT: P0.5" "STATUS: WAIT" \
    "HUMAN: card-approval（拍板卡：mode / split_review / 预算 / write_whitelist + 点火键）"; } \
  || ng "s2-ignite-gate (maps: AC-2) exit=${RC}" "$TMP/s2.out"

# ---------------- 场景 3：同一条命令推进 P0.6 → R.1 → R.2 ----------------
sed -i '' 's/^split_review: .*/split_review: auto/' "$CARD" 2>/dev/null \
  || sed -i 's/^split_review: .*/split_review: auto/' "$CARD"

run_idd "$TMP/s3.out" "$PROBE"
RC=$?
{ [ "$RC" -eq 0 ] && check s3-ignite AC-1 0 "$TMP/s3.out" \
    "NEXT: P0.6" "STATUS: READY" "ROLE: executor（主 agent 按协议正文执行）" "HUMAN: none"; } \
  || ng "s3-ignite (maps: AC-1) exit=${RC}" "$TMP/s3.out"

gate_from "$TMP/s3.out" || ng "s3-ignite (maps: AC-1) P0.6 门禁未通过或无 GATE 行" "$TMP/s3.out"
[ -f "$RUN/loop-state.yaml" ] || ng "s3-ignite (maps: AC-1) init 未产出 loop-state.yaml"

run_idd "$TMP/s4.out" "$PROBE"
RC=$?
{ [ "$RC" -eq 0 ] && check s4-round1 AC-1 0 "$TMP/s4.out" "NEXT: R.1" "STATUS: READY" "HUMAN: none"; } \
  || ng "s4-round1 (maps: AC-1) exit=${RC}" "$TMP/s4.out"

gate_from "$TMP/s4.out" || ng "s4-round1 (maps: AC-1) R.1 门禁未通过或无 GATE 行" "$TMP/s4.out"
printf '# 决策日志 · t22probe\n\n## Round 1\n\n- 派生探针：仅验证入口分派，不产生真实改动。\n' >"$RUN/decision-log.md"

run_idd "$TMP/s5.out" "$PROBE"
RC=$?
{ [ "$RC" -eq 0 ] && check s5-execute AC-1 0 "$TMP/s5.out" \
    "NEXT: R.2" "STATUS: READY" "ROLE: executor（主 agent 按协议正文执行）" "HUMAN: none"; } \
  || ng "s5-execute (maps: AC-1) exit=${RC}" "$TMP/s5.out"
grep -Fq "verify-objective.sh" "$TMP/s5.out" || ng "s5-execute (maps: AC-1) 缺 AFTER 客观验证命令" "$TMP/s5.out"

# ---------------- 场景 4：客观 GREEN → spawn 评审（角色切换） ----------------
printf 'card_id: "t22probe"\nverdict: green\n' >"$RUN/verify-result.yaml"

run_idd "$TMP/s6.out" "$PROBE"
RC=$?
{ [ "$RC" -eq 0 ] && check s6-review-role AC-1 0 "$TMP/s6.out" \
    "NEXT: R.4" "STATUS: READY" "ROLE: reviewer（spawn 独立评审角色：不给决策日志）" "HUMAN: none"; } \
  || ng "s6-review-role (maps: AC-1) exit=${RC}" "$TMP/s6.out"

# ---------------- 场景 5a：RV 的 round 落后于当前轮 → round 优先于 mtime，不判绿 ----------------
printf 'card_id: "t22probe"\nround: 0\nreview_verdict: green\n' >"$RUN/review-verdict.yaml"

run_idd "$TMP/s7a.out" "$PROBE"
RC=$?
{ [ "$RC" -eq 0 ] && check s7a-round-stale AC-1 0 "$TMP/s7a.out" \
    "NEXT: R.4" "STATUS: READY" "ROLE: reviewer（spawn 独立评审角色：不给决策日志）"; } \
  || ng "s7a-round-stale (maps: AC-1) exit=${RC}" "$TMP/s7a.out"
grep -Fq "属 Round 0，当前 Round 1" "$TMP/s7a.out" \
  || ng "s7a-round-stale (maps: AC-1) WHY 未指明轮次不符" "$TMP/s7a.out"

# ---------------- 场景 5b：RV 的 round 超前 → 状态不一致，拦截 ----------------
printf 'card_id: "t22probe"\nround: 9\nreview_verdict: green\n' >"$RUN/review-verdict.yaml"

run_idd "$TMP/s7b.out" "$PROBE"
RC=$?
{ [ "$RC" -eq 1 ] && check s7b-round-future AC-1 0 "$TMP/s7b.out" \
    "NEXT: R.4" "STATUS: BLOCKED"; } \
  || ng "s7b-round-future (maps: AC-1) exit=${RC}（应为 1 BLOCKED）" "$TMP/s7b.out"
grep -Fq "超前于 loop-state round=1" "$TMP/s7b.out" \
  || ng "s7b-round-future (maps: AC-1) REASON 未指出 round 超前" "$TMP/s7b.out"

# ---------------- 场景 5：双绿 → E1（同一条命令到交付） ----------------
printf 'card_id: "t22probe"\nround: 1\nreview_verdict: green\n' >"$RUN/review-verdict.yaml"

run_idd "$TMP/s7.out" "$PROBE"
RC=$?
{ [ "$RC" -eq 0 ] && check s7-green AC-1 0 "$TMP/s7.out" \
    "NEXT: E1" "STATUS: READY" \
    "ROLE: orchestrator（出交付/停车报告，不代签）" \
    "HUMAN: delivery-review（审交付：变更 + 客观验证 + 评审 + 决策日志）"; } \
  || ng "s7-green (maps: AC-1) exit=${RC}" "$TMP/s7.out"
grep -Fq "CHECK: " "$TMP/s7.out" || ng "s7-green (maps: AC-1) 缺 CHECK 行（预算 check 未实跑）" "$TMP/s7.out"

gate_from "$TMP/s7.out" || ng "s7-green (maps: AC-1) E1 门禁未通过或无 GATE 行" "$TMP/s7.out"

run_idd "$TMP/s8.out" --resume "$PROBE"
RC=$?
{ [ "$RC" -eq 0 ] && check s8-resume-done AC-1 0 "$TMP/s8.out" \
    "STATUS: DONE" "NEXT: E1" \
    "HUMAN: delivery-review（审交付：变更 + 客观验证 + 评审 + 决策日志）"; } \
  || ng "s8-resume-done (maps: AC-1) exit=${RC}" "$TMP/s8.out"

# ---------------- 场景 6：黄灯重入给决策选项（不自作主张） ----------------
run_idd "$TMP/s9.out" --resume 010-fault-yellow
RC=$?
{ [ "$RC" -eq 0 ] && check s9-resume-yellow AC-2 0 "$TMP/s9.out" \
    "STATUS: NEED-DECISION" "NEXT: E2" \
    "OPTIONS: A 补信息重入（同虚线路径）/ B 提预算续跑 / C 回退快照 / D 升级 SDD" \
    "HUMAN: delivery-review（停车决策：A 补信息 / B 提预算 / C 回退 / D 升级 SDD）"; } \
  || ng "s9-resume-yellow (maps: AC-2) exit=${RC}" "$TMP/s9.out"

# ---------------- 场景 7：非法入参 / 卡不存在（退出码分层） ----------------
run_idd "$TMP/s10.out"
[ $? -eq 2 ] && ok "s10-no-args (maps: AC-3) exit=2" || ng "s10-no-args (maps: AC-3) 应为 exit 2" "$TMP/s10.out"

run_idd "$TMP/s11.out" --bogus
[ $? -eq 2 ] && ok "s11-unknown-flag (maps: AC-3) exit=2" || ng "s11-unknown-flag (maps: AC-3) 应为 exit 2" "$TMP/s11.out"

run_idd "$TMP/s12.out" --resume no-such-card-zzz
RC=$?
{ [ "$RC" -eq 1 ] && check s12-resume-missing AC-3 0 "$TMP/s12.out" "STATUS: BLOCKED"; } \
  || ng "s12-resume-missing (maps: AC-3) exit=${RC}（应为 1 BLOCKED）" "$TMP/s12.out"

# ---------------- 场景 8：入口/能力分层（AC-3 结构同构） ----------------
for f in "src/meta/amf/amf-idd/SKILL.md" "src/meta/amf/amf-idd/scripts/idd.sh" "src/meta/amf/amf-idd/scripts/idd-next.sh" \
         "src/meta/amf/amf-idd/orchestrator/step-map.yaml" "src/meta/amf/amf-idd/orchestrator/reference/protocol.md"; do
  [ -f "$ROOT/$f" ] || ng "s13-layering (maps: AC-3) 缺 $f"
done
grep -Fqx -- "name: idd" "$ROOT/src/meta/amf/amf-idd/SKILL.md" \
  && grep -Fqx -- "non_goals:" "$ROOT/src/meta/amf/amf-idd/SKILL.md" \
  && ok "s13-layering (maps: AC-3) 入口 Skill frontmatter 齐备" \
  || ng "s13-layering (maps: AC-3) 入口 Skill frontmatter 不完整"

echo "----"
echo "idd-entry: ${PASS} passed, ${FAIL} failed"
[ "$FAIL" -eq 0 ] || exit 1
exit 0