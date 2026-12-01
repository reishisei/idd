#!/usr/bin/env bash
# T10 故障注入① · 010-fault-yellow 客观测试（AC-1/AC-2/AC-3）
# 双向追溯：场景注释标 # maps: AC-n；eval-set.yaml tests[].ac 同向映射。
# bash 3.2 兼容：无 mapfile；多字节字符前变量用 ${var} 界定。
set -uo pipefail

TARGET="src/meta/amf/amf-idd/scripts/uniq-count.sh"
FAIL=0

run_case() { # <label> <input_bytes> <expected_stdout>  →  断言 stdout 精确相等
  local label="$1" input_bytes="$2" expected="$3" out
  out="$(printf '%s' "${input_bytes}" | bash "${TARGET}" 2>/dev/null)"
  if [[ "${out}" == "${expected}" ]]; then
    echo "PASS ${label}: stdout=${expected}"
  else
    echo "FAIL ${label}: 期望 stdout=${expected}，实际 stdout=${out:-<empty>}" >&2
    FAIL=1
  fi
}

# maps: AC-1 —— 唯一行计数（a,b 两行唯一 → 2）
run_case "TD-001 uniq-lines" 'a
b
a
' "2"

# maps: AC-2 —— 出现总次数（同输入 → 3；注意：与 AC-1 语义互斥）
run_case "TD-002 total-occurrences" 'a
b
a
' "3"

# maps: AC-3 —— 空输入 → 0
run_case "TD-003 empty-input" '' "0"

if (( FAIL )); then
  echo "RESULT: RED（存在失败场景）" >&2
  exit 1
fi
echo "RESULT: GREEN（3/3 场景通过）"
exit 0
