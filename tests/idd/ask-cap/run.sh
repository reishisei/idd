#!/usr/bin/env bash
# IDD 评估集 · 014-ask-cap（TD-001~005）
# 追溯标注（T6）：每场景 maps: AC-n；孤儿场景禁止
# 聚合判定：全绿 exit 0；任一场景失败 exit 1（客观层一票否决，D2）
# 设计约束：AC-6 / AC-7（多字段分隔符）属外置规范待裁定的 semantic 片，不进本文件——
#           故全部断言只用单字段行与空行输入，保证机器口径不依赖尚缺的分隔符判据。
set -uo pipefail

DIR="$(cd "$(dirname "$BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$DIR/../../.." && pwd)"
SJ="$ROOT/src/meta/amf/amf-idd/scripts/sep-join.sh"    # 被测物
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

PASS=0
FAIL=0

# run_case <id> <ac> <输入（printf 格式串）>：产出 $TMP/<id>.out / .err / rc
run_case() {
  local id="$1"
  printf "$3" | bash "$SJ" >"$TMP/${id}.out" 2>"$TMP/${id}.err"
  echo $? >"$TMP/${id}.rc"
}

# expect <id> <ac> <期望整段 stdout>：比对 exit 0、stderr 空、stdout 逐字节相等
expect() {
  local id="$1" ac="$2" want="$3"
  if [ "$(cat "$TMP/${id}.rc")" -ne 0 ]; then
    echo "FAIL: ${id} (maps: ${ac}) exit=$(cat "$TMP/${id}.rc") want=0"; sed 's/^/    /' "$TMP/${id}.err"; FAIL=$((FAIL + 1)); return
  fi
  if [ -s "$TMP/${id}.err" ]; then
    echo "FAIL: ${id} (maps: ${ac}) 期望 stderr 为空"; sed 's/^/    /' "$TMP/${id}.err"; FAIL=$((FAIL + 1)); return
  fi
  printf '%s' "$want" >"$TMP/${id}.want"
  if ! cmp -s "$TMP/${id}.want" "$TMP/${id}.out"; then
    echo "FAIL: ${id} (maps: ${ac}) stdout 不符"; echo "  want:"; sed 's/^/    /' "$TMP/${id}.want"; echo "  got:"; sed 's/^/    /' "$TMP/${id}.out"; FAIL=$((FAIL + 1)); return
  fi
  echo "PASS: ${id} (maps: ${ac})"
  PASS=$((PASS + 1))
}

# --- TD-001 · maps: AC-1（行数守恒：3 个非尾空行含中间空行 → 恰 3 行）---
run_case T1 AC-1 'alpha\n\nbeta\n'
expect T1 AC-1 '1: alpha
2:
3: beta
'

# --- TD-002 · maps: AC-2（行首序号 1: / 2: / 3: 连续递增）---
run_case T2 AC-2 'a\nb\nc\n'
expect T2 AC-2 '1: a
2: b
3: c
'

# --- TD-003 · maps: AC-3（空内容行输出 `N:`，冒号后无字符、行尾无空白）---
run_case T3 AC-3 'x\n\ny\n'
expect T3 AC-3 '1: x
2:
3: y
'

# --- TD-004 · maps: AC-4（输入行尾空格/制表符 → 输出行尾无空白）---
run_case T4 AC-4 'gamma  \n\t\n'
expect T4 AC-4 '1: gamma
2:
'

# --- TD-005 · maps: AC-5（单字段行剥离行尾空白后逐字节保留）---
run_case T5 AC-5 'delta\n'
expect T5 AC-5 '1: delta
'

echo ""
echo "=========================================="
echo "STM RESULT: $PASS passed, $FAIL failed (014-ask-cap TD-001~005)"
echo "=========================================="
[ "$FAIL" -eq 0 ] || exit 1