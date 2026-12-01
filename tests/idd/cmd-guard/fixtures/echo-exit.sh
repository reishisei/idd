#!/usr/bin/env bash
# fixture：输出固定行并以 7 退出——验证 run 放行时子进程退出码与 stdout 原样透传
set -u
echo "HELLO-OK"
exit 7