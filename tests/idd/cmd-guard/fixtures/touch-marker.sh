#!/usr/bin/env bash
# fixture：触碰标记文件——用文件是否存在证明命令是否真的被执行
set -u
touch "$1"