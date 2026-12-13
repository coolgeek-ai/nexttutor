#!/usr/bin/env bash
# T2 扩展离线: 核心 + AI 扩展包, 每课先反向检查再用参考解验证。
cd "$(dirname "$0")/.." || exit 2
H=$(mktemp -d); export HOME=$H NO_COLOR=1
NT_PACKS=ai bash nexttutor --lint || exit 1
bash nexttutor --selftest --pack ai > "$H/st.txt" 2>&1; rc=$?
grep -E '✘|通过 [0-9]+ 项' "$H/st.txt"; rm -rf "$H"; exit $rc
