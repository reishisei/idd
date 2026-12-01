#!/usr/bin/env bash
# IDD 评估集测试 · 001-card-lint（TD-001~005）
# 追溯标注（T6）：每场景注释 maps: AC-n；孤儿场景禁止
# 聚合判定：全绿 exit 0；任一场景失败 exit 1（客观层一票否决，D2）
# RED 约定：实现前被测物缺失 → 全场景红（判定性红，T6 步骤 3）
#
# T15 增补块（S1–S10）：追溯到 intent-contract.md v0.1.0 的 [机检] 条款（SC-01/04/05/06/07），
# 不属 001 卡的评估集 traceability（001 的 eval-set.yaml 未变更），是 T15 任务项的验收兜底。
set -uo pipefail

DIR="$(cd "$(dirname "$BASH_SOURCE[0]")" && pwd)"
LINT="$DIR/../../../src/meta/amf/amf-idd/scripts/card-lint.sh"   # 被测物
FIX="$DIR/fixtures/valid.md"                    # 合法卡（唯一物理夹具，坏卡运行时派生）
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

PASS=0
FAIL=0

check() { # id ac want_exit needle card   （needle 为空 = 期望 stderr 无错误输出）
  local id="$1" ac="$2" want="$3" needle="$4" card="$5" rc ef
  ef="$TMP/${id}.err"
  bash "$LINT" "$card" 2>"$ef"
  rc=$?
  if [ "$rc" -ne "$want" ]; then
    echo "FAIL: $id (maps: $ac) exit=$rc want=$want"; sed 's/^/    /' "$ef"; FAIL=$((FAIL+1)); return
  fi
  if [ -z "$needle" ]; then
    if [ -s "$ef" ]; then
      echo "FAIL: $id (maps: $ac) 期望 stderr 为空，实际："; sed 's/^/    /' "$ef"; FAIL=$((FAIL+1)); return
    fi
  else
    if ! grep -q -- "$needle" "$ef"; then
      echo "FAIL: $id (maps: $ac) stderr 缺 [$needle]，实际："; sed 's/^/    /' "$ef"; FAIL=$((FAIL+1)); return
    fi
  fi
  echo "PASS: $id (maps: $ac)"
  PASS=$((PASS+1))
}

check_std() { # id ac std want_exit want_line card   （want_line 在 stdout 中做字面匹配）
  local id="$1" ac="$2" std="$3" want="$4" wantline="$5" card="$6" rc out ef
  out="$TMP/${id}.out"; ef="$TMP/${id}.err"
  bash "$LINT" --std "$std" "$card" >"$out" 2>"$ef"
  rc=$?
  if [ "$rc" -ne "$want" ]; then
    echo "FAIL: $id (maps: $ac) exit=$rc want=$want"; sed 's/^/    /' "$ef"; FAIL=$((FAIL+1)); return
  fi
  if ! grep -Fq -- "$wantline" "$out"; then
    echo "FAIL: $id (maps: $ac) stdout 缺 [$wantline]，实际："; sed 's/^/    /' "$out"; FAIL=$((FAIL+1)); return
  fi
  echo "PASS: $id (maps: $ac)"
  PASS=$((PASS+1))
}

# --- TD-001 · maps: AC-1（合法卡 exit 0 且无错误输出）---
check L1 AC-1 0 "" "$FIX"

# --- TD-002 · maps: AC-2（缺必填字段各一 → exit 1 且含字段名）---
sed '/^card_id:/d'      "$FIX" > "$TMP/n1.md"; check L2a AC-2 1 "card_id"      "$TMP/n1.md"
sed '/^mode:/d'         "$FIX" > "$TMP/n2.md"; check L2b AC-2 1 "mode"         "$TMP/n2.md"
sed '/^split_review:/d' "$FIX" > "$TMP/n3.md"; check L2c AC-2 1 "split_review" "$TMP/n3.md"
sed '/^write_whitelist:/d' "$FIX" > "$TMP/n4.md"; check L2d AC-2 1 "write_whitelist" "$TMP/n4.md"
sed '/^test_commands:/d' "$FIX" > "$TMP/n5.md"; check L2e AC-2 1 "test_commands" "$TMP/n5.md"

# --- TD-003 · maps: AC-3（mode 非 idd → exit 1 且提示非 IDD）---
sed 's/^mode: idd$/mode: sdd/' "$FIX" > "$TMP/m1.md"; check L3 AC-3 1 "IDD" "$TMP/m1.md"

# --- TD-004 · maps: AC-4（三段缺失各一 → exit 1 且指明段名）---
# BSD sed 不支持范围块排除语法，段删除用 awk 派生（skip 区间：起段含，终段不含）
awk '/^# 目标/{skip=1} /^# 约束/{skip=0} !skip' "$FIX" > "$TMP/s1.md"; check L4a AC-4 1 "目标" "$TMP/s1.md"
awk '/^# 约束/{skip=1} /^# 验收标准/{skip=0} !skip' "$FIX" > "$TMP/s2.md"; check L4b AC-4 1 "约束" "$TMP/s2.md"
sed '/^# 验收标准/,$d' "$FIX" > "$TMP/s3.md"; check L4c AC-4 1 "验收标准" "$TMP/s3.md"

# --- TD-005 · maps: AC-5（budget 值非法 → exit 1 且指明字段与值）---
sed 's/^  max_retry: 3$/  max_retry: 0/' "$FIX" > "$TMP/b1.md"; check L5a AC-5 1 "max_retry" "$TMP/b1.md"
sed 's/^  max_minutes: 60$/  max_minutes: abc/' "$FIX" > "$TMP/b2.md"; check L5b AC-5 1 "max_minutes" "$TMP/b2.md"

# ==========================================================================
# T15 增补 · 标准层机检（SC-01/04/05/06/07）
# ==========================================================================

# --- S1 · maps: SC-01（段标题在但段体为空 → exit 1）---
awk '/^# 目标/{print; skip=1; next} /^# 约束/{skip=0} !skip' "$FIX" > "$TMP/c1.md"
check S1 SC-01 1 "正文段为空: 目标" "$TMP/c1.md"

# --- S2 · maps: SC-01（H2 + `N · ` 前缀 + 全角括注亦合法 → exit 0 且无输出）---
sed -e 's/^# 目标$/# 目标（Goal）/' \
    -e 's/^# 约束$/## 2 · 约束（Constraints）/' \
    -e 's/^# 验收标准$/### 3 · 验收标准（Acceptance Criteria）/' \
    "$FIX" > "$TMP/c2.md"
check S2 SC-01 0 "" "$TMP/c2.md"

# --- S3 · maps: SC-04（约束缺「错误输出契约」一类 → exit 1）---
sed '/错误输出契约/d' "$FIX" > "$TMP/c3.md"
check S3 SC-04 1 "约束缺一类: ④错误输出契约" "$TMP/c3.md"

# --- S4 · maps: SC-05（弱化词「快速」且同句无可判成分 → exit 1）---
awk '{print} /^fixture 合法卡/{print "运行应当快速完成"}' "$FIX" > "$TMP/c4.md"
check S4 SC-05 1 "无阈值形容词" "$TMP/c4.md"

# --- S5 · maps: SC-06（AC-2 缺判据来源 → exit 1 且指明 AC 号）---
awk -F'|' 'BEGIN{OFS="|"} /^[[:space:]]*\|[[:space:]]*AC-2[[:space:]]*\|/ {$5=" "} {print}' "$FIX" > "$TMP/c5.md"
check S5 SC-06 1 "AC-2 缺判据来源" "$TMP/c5.md"

# --- S6 · maps: SC-06（AC-3 缺反例 → exit 1 且指明 AC 号）---
awk -F'|' 'BEGIN{OFS="|"} /^[[:space:]]*\|[[:space:]]*AC-3[[:space:]]*\|/ {$6=" "} {print}' "$FIX" > "$TMP/c6.md"
check S6 SC-06 1 "AC-3 缺反例" "$TMP/c6.md"

# --- S7 · maps: SC-06（验收标准段在但无 AC 表行 → exit 1）---
awk '!/^[[:space:]]*\|[[:space:]]*AC-[0-9]+[[:space:]]*\|/' "$FIX" > "$TMP/c7.md"
check S7 SC-06 1 "未找到 AC 表行" "$TMP/c7.md"

# --- S8 · maps: SC-07（semantic 2/4 = 50% 超限 → exit 1）---
sed 's/| test: TD-002 |/| semantic |/' "$FIX" > "$TMP/c8.md"
check S8 SC-07 1 "semantic 占比超限: 2/4" "$TMP/c8.md"

# --- S9 · maps: SC-07（--std 判定记录含 std_version，合法卡 result=pass）---
check_std S9 SC-07 0.2.0 0 "std=0.2.0 card=fixture-valid result=pass errors=0 clauses=none" "$FIX"

# --- S10 · maps: SC-07（--std 判定记录在非法卡上 result=fail 且带 clauses）---
check_std S10 SC-07 0.2.0 1 "std=0.2.0 card=fixture-valid result=fail" "$TMP/c3.md"

# --- S11 · maps: SC-06（判据来源形态非法 → exit 1 · SAR-0002）---
awk -F'|' 'BEGIN{OFS="|"} /^[[:space:]]*\|[[:space:]]*AC-2[[:space:]]*\|/ {$5=" 遵循团队规范 "} {print}' "$FIX" > "$TMP/c9.md"
check S11 SC-06 1 "AC-2 判据来源形态非法" "$TMP/c9.md"

# --- S12 · maps: SC-06（AC-3 缺断言覆盖 → exit 1 · SAR-0003）---
awk -F'|' 'BEGIN{OFS="|"} /^[[:space:]]*\|[[:space:]]*AC-3[[:space:]]*\|/ {$7=" "} {print}' "$FIX" > "$TMP/c10.md"
check S12 SC-06 1 "AC-3 缺断言覆盖" "$TMP/c10.md"

# --- S13 · maps: SC-06（semantic 行断言覆盖须为「断言: 不适用（人检）」→ exit 1 · SAR-0003）---
awk -F'|' 'BEGIN{OFS="|"} /^[[:space:]]*\|[[:space:]]*AC-4[[:space:]]*\|/ {$7=" 断言: 人工看 "} {print}' "$FIX" > "$TMP/c11.md"
check S13 SC-06 1 "AC-4 semantic 行的断言覆盖须为" "$TMP/c11.md"

# --- S14 · maps: SC-09（删掉「无法验收清单」段 → exit 1 · SAR-0005）---
awk '/^# 无法验收清单/{skip=1; next} /^# /{skip=0} !skip' "$FIX" > "$TMP/c12.md"
check S14 SC-09 1 "缺正文段: 无法验收清单" "$TMP/c12.md"

# --- S15 · maps: SC-05（新收录弱化词「规范化」且同句无可判成分 → exit 1 · SAR-0006）---
awk '{print} /^fixture 合法卡/{print "输出规范化编号清单"}' "$FIX" > "$TMP/c13.md"
check S15 SC-05 1 "无阈值形容词" "$TMP/c13.md"

echo ""
echo "=========================================="
echo "STM RESULT: $PASS passed, $FAIL failed (001-card-lint + T15 std checks)"
echo "=========================================="
[ "$FAIL" -eq 0 ] || exit 1