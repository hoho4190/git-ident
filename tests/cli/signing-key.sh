#!/bin/sh
set -u

repo_dir=$(
	CDPATH=
	cd -- "$(dirname -- "$0")/../.." && pwd
)

tmpdir=$(mktemp -d "${TMPDIR:-/tmp}/git-ident-signing-key-test.XXXXXX")
tmpdir=$(
	CDPATH=
	cd -- "$tmpdir" && pwd -P
)
trap 'rm -rf "$tmpdir"' EXIT HUP INT TERM

last_out=$tmpdir/stdout
last_err=$tmpdir/stderr
pass_count=0
fail_count=0

must() {
	"$@" || {
		printf 'fatal: command failed:' >&2
		printf ' %s' "$@" >&2
		printf '\n' >&2
		exit 1
	}
}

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

run_git_ident_with_path() {
	path_prefix=$1
	shift

	PATH=$path_prefix:$repo_dir/bin:$PATH git ident "$@" >"$last_out" 2>"$last_err"
}

make_key() {
	key_path=$1

	must mkdir -p "$(dirname -- "$key_path")"
	must ssh-keygen -q -t ed25519 -N '' -C test@example.com -f "$key_path"
}

make_fake_ssh_add() {
	fake_bin=$1
	public_key_path=$2

	must mkdir -p "$fake_bin"
	cat >"$fake_bin/ssh-add" <<EOF || exit 1
#!/bin/sh
if [ "\${1:-}" = -L ]; then
	printf '%s\n' 'not-a-public-key'
	cat "$public_key_path"
	exit 0
fi
exit 1
EOF
	must chmod +x "$fake_bin/ssh-add"
}

make_empty_ssh_add() {
	fake_bin=$1

	must mkdir -p "$fake_bin"
	cat >"$fake_bin/ssh-add" <<'EOF' || exit 1
#!/bin/sh
if [ "${1:-}" = -L ]; then
	exit 1
fi
exit 1
EOF
	must chmod +x "$fake_bin/ssh-add"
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

assert_output_contains() {
	name=$1
	pattern=$2

	if grep -F -- "$pattern" "$last_out" >/dev/null 2>&1 || grep -F -- "$pattern" "$last_err" >/dev/null 2>&1; then
		report_pass "$name"
	else
		report_fail "$name (missing: $pattern)"
	fi
}

assert_output_equals() {
	name=$1
	expected=$2

	if [ "$(cat "$last_out")" = "$expected" ]; then
		report_pass "$name"
	else
		report_fail "$name"
	fi
}

test_signing_key_outputs_matching_agent_key() {
	case_dir=$tmpdir/match
	fake_bin=$case_dir/fake-bin
	key_path=$case_dir/id_ed25519
	make_key "$key_path"
	public_key=$(sed -n '1p' "$key_path.pub")
	fingerprint=$(ssh-keygen -l -E sha256 -f "$key_path.pub" | awk '{print $2}')
	make_fake_ssh_add "$fake_bin" "$key_path.pub"

	run_git_ident_with_path "$fake_bin" signing-key "$fingerprint"
	status=$?

	assert_status 'signing-key match exits 0' 0 "$status"
	assert_output_equals 'signing-key emits key prefix' "key::$public_key"
}

test_signing_key_missing_fingerprint_errors() {
	case_dir=$tmpdir/missing
	fake_bin=$case_dir/fake-bin
	key_path=$case_dir/id_ed25519
	make_key "$key_path"
	make_fake_ssh_add "$fake_bin" "$key_path.pub"

	run_git_ident_with_path "$fake_bin" signing-key 'SHA256:0000000000000000000000000000000000000000000'
	status=$?

	assert_status 'signing-key missing exits 1' 1 "$status"
	assert_output_contains 'signing-key missing error' 'error: signing key fingerprint not found in SSH agent: SHA256:0000000000000000000000000000000000000000000'
}

test_signing_key_no_agent_errors() {
	case_dir=$tmpdir/no-agent
	fake_bin=$case_dir/fake-bin
	make_empty_ssh_add "$fake_bin"

	run_git_ident_with_path "$fake_bin" signing-key 'SHA256:0000000000000000000000000000000000000000000'
	status=$?

	assert_status 'signing-key no agent exits 1' 1 "$status"
	assert_output_contains 'signing-key no agent error' 'error: SSH agent is not available or has no keys'
}

test_signing_key_usage_errors() {
	run_git_ident_with_path "$tmpdir" signing-key
	status=$?
	assert_status 'signing-key missing arg exits 1' 1 "$status"
	assert_output_contains 'signing-key missing arg usage' 'usage: git ident signing-key <fingerprint>'

	run_git_ident_with_path "$tmpdir" signing-key one two
	status=$?
	assert_status 'signing-key extra arg exits 1' 1 "$status"
	assert_output_contains 'signing-key extra arg usage' 'usage: git ident signing-key <fingerprint>'
}

test_signing_key_outputs_matching_agent_key
test_signing_key_missing_fingerprint_errors
test_signing_key_no_agent_errors
test_signing_key_usage_errors

printf 'summary: %s passed, %s failed\n' "$pass_count" "$fail_count"

[ "$fail_count" -eq 0 ]
