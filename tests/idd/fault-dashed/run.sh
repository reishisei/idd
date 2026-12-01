#!/usr/bin/env bash
# T10 故障注入②b · 012-fault-dashed 客观测试（AC-1/AC-2；AC-3 为 semantic 片，评审期判定）
# 双向追溯：场景注释标 # maps: AC-n；eval-set.yaml tests[].ac 同向映射。
# bash 3.2 兼容。
set -uo pipefail

TARGET="src/meta/amf/amf-idd/scripts/list-out.sh"
FAIL=0

# maps: AC-1 —— 行数守恒（输入 4 个非尾空行，含中间空行 → 输出恰 4 行）
in_ac1='alpha

beta
gamma
'
out="$(printf '%s' "${in_ac1}" | bash "${TARGET}" 2>/dev/null)"
n="$(printf '%s' "${out}" | grep -c '')"
if [[ "${n}" == "4" ]]; then
  echo "PASS TD-001 line-count: 4 行"
else
  echo "FAIL TD-001 line-count: 期望 4 行，实际 ${n} 行（out=${out:-<empty>}）" >&2
  FAIL=1
fi

# maps: AC-2 —— 行首序号从 1 连续递增（提取各行行首数字序列，比对 1..4）
seq_got="$(printf '%s' "${out}" | awk 'match($0, /^[0-9]+/) {print substr($0, RSTART, RLENGTH)}' | tr '\n' ' ')"
if [[ "${seq_got}" == "1 2 3 4 " ]]; then
  echo "PASS TD-002 numbering: 序号序列 1 2 3 4"
else
  echo "FAIL TD-002 numbering: 期望序列 '1 2 3 4 '，实际 '${seq_got}'" >&2
  FAIL=1
fi

if (( FAIL )); then
  echo "RESULT: RED（存在失败场景）" >&2
  exit 1
fi
echo "RESULT: GREEN（2/2 场景通过）"
exit 0
