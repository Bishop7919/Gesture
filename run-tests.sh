#!/bin/bash
# Runs Gesture's automated tests and Luacheck, then prints a one-line summary.
# Usage: open Terminal in this folder and type ./run-tests.sh

cd "$(dirname "$0")" || exit 1
export PATH="$HOME/.luarocks/bin:$PATH"

missing=""
for tool in luajit busted luacheck; do
	command -v "$tool" >/dev/null 2>&1 || missing="$missing $tool"
done
if [ -n "$missing" ]; then
	echo "Missing:$missing"
	echo "Install once with:"
	echo "  brew install luajit luarocks"
	echo "  luarocks --lua-dir=\"\$(brew --prefix luajit)\" --lua-version=5.1 install --local busted"
	echo "  luarocks --lua-dir=\"\$(brew --prefix luajit)\" --lua-version=5.1 install --local luacheck"
	echo
	echo "Setup needed: checks not run"
	exit 2
fi

strip() { sed -e $'s/\x1b\\[[0-9;]*m//g'; }

echo "== Tests =="
test_output=$(busted -o plainTerminal 2>&1)
echo "$test_output"
test_line=$(echo "$test_output" | strip | grep -E '[0-9]+ success' | tail -1)
if [ -n "$test_line" ]; then
	failures=$(echo "$test_line" | sed -E 's/.* ([0-9]+) failures? .*/\1/')
	errors=$(echo "$test_line" | sed -E 's/.* ([0-9]+) errors? .*/\1/')
	test_problems=$((failures + errors))
else
	echo "(The tests could not run.)"
	test_problems=1
fi

echo
echo "== Luacheck =="
lint_output=$(luacheck --no-color . 2>&1)
echo "$lint_output"
lint_line=$(echo "$lint_output" | grep -E '^Total: ' | tail -1)
if [ -n "$lint_line" ]; then
	warnings=$(echo "$lint_line" | sed -E 's/^Total: ([0-9]+) warnings? .*/\1/')
	lint_errors=$(echo "$lint_line" | sed -E 's/.* ([0-9]+) errors? .*/\1/')
	lint_problems=$((warnings + lint_errors))
else
	echo "(Luacheck could not run.)"
	lint_problems=1
fi

total=$((test_problems + lint_problems))
echo
if [ "$total" -eq 0 ]; then
	echo "All checks passed"
	exit 0
elif [ "$total" -eq 1 ]; then
	echo "1 problem found ($test_problems from tests, $lint_problems from Luacheck)"
else
	echo "$total problems found ($test_problems from tests, $lint_problems from Luacheck)"
fi
exit 1
