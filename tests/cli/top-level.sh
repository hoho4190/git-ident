#!/bin/sh
set -u

repo_dir=$(
	CDPATH=
	cd -- "$(dirname -- "$0")/../.." && pwd
)

tmpdir=$(mktemp -d "${TMPDIR:-/tmp}/git-ident-top-level-test.XXXXXX")
tmpdir=$(
	CDPATH=
	cd -- "$tmpdir" && pwd -P
)
trap 'rm -rf "$tmpdir"' EXIT HUP INT TERM

last_out=$tmpdir/stdout
last_err=$tmpdir/stderr
pass_count=0
fail_count=0

report_pass() {
	pass_count=$((pass_count + 1))
	printf 'ok: %s\n' "$1"
}

report_fail() {
	fail_count=$((fail_count + 1))
	printf 'not ok: %s\n' "$1"

	if [ -s "$last_out" ]; then
		printf '%s\n' 'stdout:'
		sed -n '1,80p' "$last_out"
	fi
	if [ -s "$last_err" ]; then
		printf '%s\n' 'stderr:'
		sed -n '1,80p' "$last_err"
	fi
}

run_git_ident() {
	PATH=$repo_dir/bin:$PATH XDG_CONFIG_HOME=$tmpdir/config git ident >"$last_out" 2>"$last_err"
}

assert_status() {
	name=$1
	expected=$2
	actual=$3

	if [ "$actual" -eq "$expected" ]; then
		report_pass "$name"
	else
		report_fail "$name (expected exit $expected, got $actual)"
	fi
}

assert_stdout_empty() {
	name=$1

	if [ ! -s "$last_out" ]; then
		report_pass "$name"
	else
		report_fail "$name (unexpected stdout)"
	fi
}

assert_stderr_contains() {
	name=$1
	pattern=$2

	if grep -F -- "$pattern" "$last_err" >/dev/null 2>&1; then
		report_pass "$name"
	else
		report_fail "$name (missing stderr: $pattern)"
	fi
}

test_no_command_prints_usage_and_help_hint() {
	run_git_ident
	status=$?

	assert_status 'no command exits 1' 1 "$status"
	assert_stdout_empty 'no command prints no stdout'
	assert_stderr_contains 'no command usage' 'usage: git ident <command> [profile]'
	assert_stderr_contains 'no command help hint' 'hint: run git ident --help'
}

test_no_command_prints_usage_and_help_hint

printf 'summary: %s passed, %s failed\n' "$pass_count" "$fail_count"

[ "$fail_count" -eq 0 ]
