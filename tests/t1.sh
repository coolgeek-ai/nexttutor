#!/usr/bin/env bash
# T1 核心零回归: 未启用任何扩展包时, 输出必须与 3.0 的黄金文件一致。
cd "$(dirname "$0")/.." || exit 2
H=$(mktemp -d); export HOME=$H NO_COLOR=1; fail=0
for f in list chapters lint; do
  bash nexttutor --"$f" > "$H/$f.txt" 2>&1
  if cmp -s "tests/golden/$f.txt" "$H/$f.txt"; then echo "✔ $f 与 3.0 一致"; else echo "✘ $f 有差异"; diff "tests/golden/$f.txt" "$H/$f.txt" | head; fail=1; fi
done
bash nexttutor --selftest > "$H/st.txt" 2>&1
if diff <(python3 tests/norm.py tests/golden/selftest.txt) <(python3 tests/norm.py "$H/st.txt") >/dev/null; then echo "✔ 离线 --selftest 与 3.0 一致"; else echo "✘ --selftest 有差异"; fail=1; fi
rm -rf "$H"; exit $fail
