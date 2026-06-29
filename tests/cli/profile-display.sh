#!/bin/sh
set -u

repo_dir=$(
	CDPATH=
	cd -- "$(dirname -- "$0")/../.." && pwd
)

tmpdir=$(mktemp -d "${TMPDIR:-/tmp}/git-ident-profile-display-test.XXXXXX")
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

run_git_ident() {
	config_home=$1
	shift

	PATH=$repo_dir/bin:$PATH XDG_CONFIG_HOME=$config_home git ident "$@" >"$last_out" 2>"$last_err"
}

run_git_ident_with_path() {
	config_home=$1
	path_prefix=$2
	shift 2

	PATH=$path_prefix:$repo_dir/bin:$PATH XDG_CONFIG_HOME=$config_home git ident "$@" >"$last_out" 2>"$last_err"
}

make_config() {
	case_dir=$1

	must mkdir -p "$case_dir/config/git-ident/profiles"
}

make_repo() {
	repo_path=$1

	must mkdir -p "$repo_path"
	must git -C "$repo_path" init -q
}

make_signing_key() {
	key_path=$1

	must mkdir -p "$(dirname -- "$key_path")"
	must ssh-keygen -q -t ed25519 -N '' -C test@example.com -f "$key_path"
}

signing_fingerprint() {
	public_key_path=$1

	ssh-keygen -l -E sha256 -f "$public_key_path" | awk '{print $2}'
}

make_fake_ssh_add() {
	fake_bin=$1
	public_key_path=$2

	must mkdir -p "$fake_bin"
	cat >"$fake_bin/ssh-add" <<EOF || exit 1
#!/bin/sh
if [ "\${1:-}" = -L ]; then
	cat "$public_key_path"
	exit 0
fi
exit 1
EOF
	must chmod +x "$fake_bin/ssh-add"
}

fingerprint_one='SHA256:1111111111111111111111111111111111111111111'

write_profile() {
	config_home=$1
	profile=$2
	name=$3
	email=$4
	signing_key=$5
	auth_user=$6

	cat >"$config_home/git-ident/profiles/$profile.json" <<EOF || exit 1
{"name":"$name","email":"$email","signingKey":"$signing_key","auth":{"provider":"gh","host":"github.com","user":"$auth_user"}}
EOF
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

assert_output_equals_file() {
	name=$1
	expected_path=$2
	actual_path=$3

	if cmp -s "$expected_path" "$actual_path"; then
		report_pass "$name"
	else
		report_fail "$name"
	fi
}

assert_output_empty() {
	name=$1
	path=$2

	if [ ! -s "$path" ]; then
		report_pass "$name"
	else
		report_fail "$name (expected empty output)"
	fi
}

test_list_and_show_profiles() {
	case_dir=$tmpdir/list-show
	make_config "$case_dir"
	key=$fingerprint_one
	write_profile "$case_dir/config" bob 'Bob Lee' 'bob@example.com' "$key" bob
	write_profile "$case_dir/config" alice 'Alice Kim' 'alice@example.com' "$key" alice

	run_git_ident "$case_dir/config" list
	status=$?
	printf '%s\n%s\n' alice bob >"$case_dir/expected-list.txt"

	assert_status 'list exits 0' 0 "$status"
	assert_output_equals_file 'list sorts profile names' "$case_dir/expected-list.txt" "$last_out"

	run_git_ident "$case_dir/config" ls
	status=$?

	assert_status 'ls exits 0' 0 "$status"
	assert_output_equals_file 'ls aliases list' "$case_dir/expected-list.txt" "$last_out"

	run_git_ident "$case_dir/config" show alice
	status=$?
	cat >"$case_dir/expected-show.txt" <<EOF || exit 1
profile: alice
name: Alice Kim
email: alice@example.com
signingKey: $key
authProvider: gh
authHost: github.com
authUser: alice
EOF

	assert_status 'show exits 0' 0 "$status"
	assert_output_equals_file 'show text fields' "$case_dir/expected-show.txt" "$last_out"

	run_git_ident "$case_dir/config" show --json alice
	status=$?
	printf '%s\n' "{\"profile\":\"alice\",\"name\":\"Alice Kim\",\"email\":\"alice@example.com\",\"signingKey\":\"$key\",\"auth\":{\"provider\":\"gh\",\"host\":\"github.com\",\"user\":\"alice\"}}" >"$case_dir/expected-show-json.txt"

	assert_status 'show json exits 0' 0 "$status"
	assert_output_equals_file 'show json fields' "$case_dir/expected-show-json.txt" "$last_out"
}

test_show_errors() {
	case_dir=$tmpdir/show-errors
	make_config "$case_dir"

	run_git_ident "$case_dir/config" show missing
	status=$?

	assert_status 'show missing exits 1' 1 "$status"
	assert_output_contains 'show missing error' 'error: profile does not exist: missing'

	run_git_ident "$case_dir/config" show --bad alice
	status=$?

	assert_status 'show unknown option exits 1' 1 "$status"
	assert_output_contains 'show unknown option error' 'error: unknown option: --bad'
	assert_output_contains 'show unknown option usage' 'usage: git ident show [--json] <profile>'
}

test_current_and_status() {
	case_dir=$tmpdir/current-status
	make_config "$case_dir"
	fake_bin=$case_dir/fake-bin
	key_path=$case_dir/signing/id_ed25519
	make_signing_key "$key_path"
	make_fake_ssh_add "$fake_bin" "$key_path.pub"
	key=$(signing_fingerprint "$key_path.pub")
	repo_path=$case_dir/repo
	make_repo "$repo_path"
	write_profile "$case_dir/config" alice 'Alice Kim' 'alice@example.com' "$key" alice
	git -C "$repo_path" config --local remote.origin.url 'git@github.com:example/repo.git'
	git -C "$repo_path" config --local --add remote.origin.pushurl 'git@github.com:example/repo-push.git'

	(
		CDPATH=
		cd -- "$repo_path" || exit
		run_git_ident "$case_dir/config" current
	)
	status=$?

	assert_status 'current unset exits 0' 0 "$status"
	assert_output_empty 'current unset prints nothing' "$last_out"

	(
		CDPATH=
		cd -- "$repo_path" || exit
		run_git_ident "$case_dir/config" status
	)
	status=$?

	assert_status 'status unset exits 0' 0 "$status"
	assert_output_contains 'status unset repository' "repository: $repo_path"
	assert_output_contains 'status unset profile' 'profile: none'

	(
		CDPATH=
		cd -- "$repo_path" || exit
		run_git_ident_with_path "$case_dir/config" "$fake_bin" use alice
	)
	status=$?

	assert_status 'use for status exits 0' 0 "$status"

	(
		CDPATH=
		cd -- "$repo_path" || exit
		run_git_ident "$case_dir/config" current
	)
	status=$?

	assert_status 'current exits 0' 0 "$status"
	printf '%s\n' alice >"$case_dir/expected-current.txt"
	assert_output_equals_file 'current prints profile' "$case_dir/expected-current.txt" "$last_out"

	(
		CDPATH=
		cd -- "$repo_path" || exit
		run_git_ident "$case_dir/config" status
	)
	status=$?
	cat >"$case_dir/expected-status.txt" <<EOF || exit 1
repository: $repo_path
remoteUrl: git@github.com:example/repo.git
remotePushUrl: git@github.com:example/repo-push.git
profile: alice
name: Alice Kim
email: alice@example.com
signingKey: $key
authProvider: gh
authHost: github.com
authUser: alice
EOF

	assert_status 'status exits 0' 0 "$status"
	assert_output_equals_file 'status text fields' "$case_dir/expected-status.txt" "$last_out"

	(
		CDPATH=
		cd -- "$repo_path" || exit
		run_git_ident "$case_dir/config" status --json
	)
	status=$?
	printf '%s\n' "{\"repository\":\"$repo_path\",\"remote\":{\"url\":\"git@github.com:example/repo.git\",\"pushUrls\":[\"git@github.com:example/repo-push.git\"]},\"profile\":\"alice\",\"name\":\"Alice Kim\",\"email\":\"alice@example.com\",\"signingKey\":\"$key\",\"auth\":{\"provider\":\"gh\",\"host\":\"github.com\",\"user\":\"alice\"}}" >"$case_dir/expected-status-json.txt"

	assert_status 'status json exits 0' 0 "$status"
	assert_output_equals_file 'status json fields' "$case_dir/expected-status-json.txt" "$last_out"
}

test_status_errors() {
	case_dir=$tmpdir/status-errors
	make_config "$case_dir"
	repo_path=$case_dir/repo
	make_repo "$repo_path"

	(
		CDPATH=
		cd -- "$repo_path" || exit
		run_git_ident "$case_dir/config" status --bad
	)
	status=$?

	assert_status 'status unknown option exits 1' 1 "$status"
	assert_output_contains 'status unknown option error' 'error: unknown option: --bad'
	assert_output_contains 'status unknown option usage' 'usage: git ident status [--json]'
}

test_list_and_show_profiles
test_show_errors
test_current_and_status
test_status_errors

printf 'summary: %s passed, %s failed\n' "$pass_count" "$fail_count"

[ "$fail_count" -eq 0 ]
