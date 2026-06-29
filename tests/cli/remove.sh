#!/bin/sh
set -u

repo_dir=$(
	CDPATH=
	cd -- "$(dirname -- "$0")/../.." && pwd
)

tmpdir=$(mktemp -d "${TMPDIR:-/tmp}/git-ident-remove-test.XXXXXX")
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

make_config() {
	case_dir=$1

	must mkdir -p "$case_dir/config/git-ident/profiles"
}

make_key() {
	:
}

fingerprint_one='SHA256:1111111111111111111111111111111111111111111'

make_repo() {
	repo_path=$1

	must mkdir -p "$repo_path"
	must git -C "$repo_path" init -q
}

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

write_project() {
	config_home=$1
	project_root=$2
	profile=$3

	cat >"$config_home/git-ident/projects.json" <<EOF || exit 1
{"version":1,"projects":{"$project_root":{"profile":"$profile","gitConfigBackup":{"commitMetadata":{"user.name":{"present":false},"user.email":{"present":false},"user.useConfigOnly":{"present":false}},"signing":{"gpg.format":{"present":false},"user.signingKey":{"present":false},"commit.gpgSign":{"present":false},"tag.gpgSign":{"present":false}}}}}}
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

assert_file_exists() {
	name=$1
	path=$2

	if [ -e "$path" ]; then
		report_pass "$name"
	else
		report_fail "$name (missing: $path)"
	fi
}

assert_file_not_exists() {
	name=$1
	path=$2

	if [ -e "$path" ]; then
		report_fail "$name (unexpected file: $path)"
	else
		report_pass "$name"
	fi
}

assert_file_contains() {
	name=$1
	path=$2
	pattern=$3

	if grep -F -- "$pattern" "$path" >/dev/null 2>&1; then
		report_pass "$name"
	else
		report_fail "$name (missing from $path: $pattern)"
	fi
}

test_remove_unused_profile() {
	case_dir=$tmpdir/unused
	make_config "$case_dir"
	key=$fingerprint_one
	write_profile "$case_dir/config" alice 'Alice Kim' 'alice@example.com' "$key" alice

	run_git_ident "$case_dir/config" remove alice
	status=$?

	assert_status 'unused profile remove exits 0' 0 "$status"
	assert_output_contains 'unused profile remove output' 'removed profile: alice'
	assert_file_not_exists 'unused profile file removed' "$case_dir/config/git-ident/profiles/alice.json"
}

test_remove_tracked_profile_requires_force() {
	case_dir=$tmpdir/tracked
	make_config "$case_dir"
	key=$fingerprint_one
	repo_path=$case_dir/repo
	make_key "$key"
	make_repo "$repo_path"
	write_profile "$case_dir/config" alice 'Alice Kim' 'alice@example.com' "$key" alice
	write_project "$case_dir/config" "$repo_path" alice

	run_git_ident "$case_dir/config" remove alice
	status=$?

	assert_status 'tracked profile remove exits 1' 1 "$status"
	assert_output_contains 'tracked profile remove error' 'profile is used by tracked repositories: alice'
	assert_output_contains 'tracked profile lists repository' "$repo_path"
	assert_output_contains 'tracked profile remove force hint' 'hint: use --force to remove the profile file anyway'
	assert_file_exists 'tracked profile file kept' "$case_dir/config/git-ident/profiles/alice.json"
	assert_file_contains 'tracked project entry kept after failed remove' "$case_dir/config/git-ident/projects.json" "$repo_path"
}

test_remove_tracked_profile_with_force() {
	case_dir=$tmpdir/tracked-force
	make_config "$case_dir"
	key=$fingerprint_one
	repo_path=$case_dir/repo
	make_key "$key"
	make_repo "$repo_path"
	write_profile "$case_dir/config" alice 'Alice Kim' 'alice@example.com' "$key" alice
	write_project "$case_dir/config" "$repo_path" alice

	run_git_ident "$case_dir/config" remove --force alice
	status=$?

	assert_status 'tracked profile force remove exits 0' 0 "$status"
	assert_output_contains 'tracked profile force remove output' 'removed profile: alice'
	assert_file_not_exists 'tracked profile force file removed' "$case_dir/config/git-ident/profiles/alice.json"
	assert_file_contains 'tracked project entry kept after force remove' "$case_dir/config/git-ident/projects.json" "$repo_path"
}

test_rm_alias_with_force() {
	case_dir=$tmpdir/rm-force
	make_config "$case_dir"
	key=$fingerprint_one
	repo_path=$case_dir/repo
	make_key "$key"
	make_repo "$repo_path"
	write_profile "$case_dir/config" alice 'Alice Kim' 'alice@example.com' "$key" alice
	write_project "$case_dir/config" "$repo_path" alice

	run_git_ident "$case_dir/config" rm --force alice
	status=$?

	assert_status 'rm force exits 0' 0 "$status"
	assert_file_not_exists 'rm force file removed' "$case_dir/config/git-ident/profiles/alice.json"
	assert_file_contains 'rm force keeps project entry' "$case_dir/config/git-ident/projects.json" "$repo_path"
}

test_remove_options() {
	case_dir=$tmpdir/options
	make_config "$case_dir"

	run_git_ident "$case_dir/config" remove --help
	status=$?
	assert_status 'remove help exits 0' 0 "$status"
	assert_output_contains 'remove help usage' 'usage: git ident remove [--force] <profile>'
	assert_output_contains 'remove help force option' '--force'

	run_git_ident "$case_dir/config" remove --wat alice
	status=$?
	assert_status 'remove unknown option exits 1' 1 "$status"
	assert_output_contains 'remove unknown option error' 'unknown option: --wat'

	run_git_ident "$case_dir/config" remove --force
	status=$?
	assert_status 'remove force missing profile exits 1' 1 "$status"
	assert_output_contains 'remove force missing profile usage' 'usage: git ident remove [--force] <profile>'
}

test_profile_dot_names_rejected() {
	case_dir=$tmpdir/dot-names
	make_config "$case_dir"

	run_git_ident "$case_dir/config" remove .
	status=$?
	assert_status 'remove dot profile exits 1' 1 "$status"
	assert_output_contains 'remove dot profile error' 'profile name must not be . or ..'

	run_git_ident "$case_dir/config" remove ..
	status=$?
	assert_status 'remove dotdot profile exits 1' 1 "$status"
	assert_output_contains 'remove dotdot profile error' 'profile name must not be . or ..'
}

test_remove_unused_profile
test_remove_tracked_profile_requires_force
test_remove_tracked_profile_with_force
test_rm_alias_with_force
test_remove_options
test_profile_dot_names_rejected

printf 'summary: %s passed, %s failed\n' "$pass_count" "$fail_count"

[ "$fail_count" -eq 0 ]
