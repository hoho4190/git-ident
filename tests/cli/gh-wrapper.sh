#!/bin/sh
set -u

repo_dir=$(
	CDPATH=
	cd -- "$(dirname -- "$0")/../.." && pwd
)

tmpdir=$(mktemp -d "${TMPDIR:-/tmp}/git-ident-gh-wrapper-test.XXXXXX")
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

	PATH=$fake_agent_bin:$repo_dir/bin:$PATH XDG_CONFIG_HOME=$config_home git ident "$@" >"$last_out" 2>"$last_err"
}

run_git_ident_with_fake_gh() {
	config_home=$1
	fake_bin=$2
	log_path=$3
	shift 3

	PATH=$fake_bin:$fake_agent_bin:$repo_dir/bin:$PATH \
		XDG_CONFIG_HOME=$config_home \
		GIT_IDENT_FAKE_GH_LOG=$log_path \
		git ident "$@" >"$last_out" 2>"$last_err"
}

run_git_ident_with_fake_gh_and_ambient_tokens() {
	config_home=$1
	fake_bin=$2
	log_path=$3
	shift 3

	PATH=$fake_bin:$fake_agent_bin:$repo_dir/bin:$PATH \
		XDG_CONFIG_HOME=$config_home \
		GIT_IDENT_FAKE_GH_LOG=$log_path \
		GH_TOKEN=ambient-gh-token \
		GITHUB_TOKEN=ambient-github-token \
		GH_ENTERPRISE_TOKEN=ambient-gh-enterprise-token \
		GITHUB_ENTERPRISE_TOKEN=ambient-github-enterprise-token \
		git ident "$@" >"$last_out" 2>"$last_err"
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

make_key() {
	:
}

fake_agent_bin=$tmpdir/fake-agent-bin
signing_key_path=$tmpdir/signing/id_ed25519
make_signing_key "$signing_key_path"
make_fake_ssh_add "$fake_agent_bin" "$signing_key_path.pub"
fingerprint_one=$(signing_fingerprint "$signing_key_path.pub")

write_profile() {
	config_home=$1
	profile=$2
	name=$3
	email=$4
	signing_key=$5
	auth_provider=$6
	auth_host=$7
	auth_user=$8

	cat >"$config_home/git-ident/profiles/$profile.json" <<EOF || exit 1
{"name":"$name","email":"$email","signingKey":"$signing_key","auth":{"provider":"$auth_provider","host":"$auth_host","user":"$auth_user"}}
EOF
}

make_fake_gh() {
	fake_bin=$1

	must mkdir -p "$fake_bin"
	cat >"$fake_bin/gh" <<'EOF' || exit 1
#!/bin/sh

env_value() {
	eval "value=\${$1-__unset__}"
	printf '%s' "$value"
}

append_env() {
	printf ' GH_TOKEN=%s' "$(env_value GH_TOKEN)"
	printf ' GITHUB_TOKEN=%s' "$(env_value GITHUB_TOKEN)"
	printf ' GH_ENTERPRISE_TOKEN=%s' "$(env_value GH_ENTERPRISE_TOKEN)"
	printf ' GITHUB_ENTERPRISE_TOKEN=%s' "$(env_value GITHUB_ENTERPRISE_TOKEN)"
}

if [ "$1" = auth ] && [ "$2" = token ]; then
	shift 2
	host=
	user=
	while [ "$#" -gt 0 ]; do
		case "$1" in
		--hostname)
			host=$2
			shift 2
			;;
		--user)
			user=$2
			shift 2
			;;
		*)
			shift
			;;
		esac
	done

	{
		printf 'auth host=%s user=%s' "$host" "$user"
		append_env
		printf '\n'
	} >>"$GIT_IDENT_FAKE_GH_LOG"

	case "$host/$user" in
	github.com/bob)
		printf '%s\n' 'token-bob'
		exit 0
		;;
	github.com/kevin)
		printf '%s\n' 'token-kevin'
		exit 0
		;;
	esac

	exit 1
fi

{
	printf 'run args='
	for argument; do
		printf '<%s>' "$argument"
	done
	append_env
	printf '\n'
} >>"$GIT_IDENT_FAKE_GH_LOG"

if [ "$1" = --help ]; then
	printf '%s\n' 'fake gh help'
	exit 0
fi

printf '%s\n' 'fake gh command'
EOF
	must chmod +x "$fake_bin/gh"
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

assert_log_contains() {
	name=$1
	log_path=$2
	pattern=$3

	if grep -F -- "$pattern" "$log_path" >/dev/null 2>&1; then
		report_pass "$name"
	else
		report_fail "$name (missing from log: $pattern)"
	fi
}

assert_log_not_contains() {
	name=$1
	log_path=$2
	pattern=$3

	if [ -e "$log_path" ] && grep -F -- "$pattern" "$log_path" >/dev/null 2>&1; then
		report_fail "$name (unexpected in log: $pattern)"
	else
		report_pass "$name"
	fi
}

assert_log_empty() {
	name=$1
	log_path=$2

	if [ ! -s "$log_path" ]; then
		report_pass "$name"
	else
		report_fail "$name (expected empty log)"
	fi
}

configure_repo_profile() {
	config_home=$1
	repo_path=$2
	profile=$3

	(
		CDPATH=
		cd -- "$repo_path" || exit
		run_git_ident "$config_home" use "$profile"
	)
}

test_gh_wrapper_uses_repository_profile_token() {
	case_dir=$tmpdir/profile-token
	make_config "$case_dir"
	fake_bin=$case_dir/fake-bin
	log_path=$case_dir/gh.log
	key=$fingerprint_one
	repo_a=$case_dir/repo-a
	repo_b=$case_dir/repo-b
	make_fake_gh "$fake_bin"
	make_key "$key"
	make_repo "$repo_a"
	make_repo "$repo_b"
	write_profile "$case_dir/config" bob 'Bob Kim' 'bob@example.com' "$key" gh github.com bob
	write_profile "$case_dir/config" kevin 'Kevin Kim' 'kevin@example.com' "$key" gh github.com kevin
	configure_repo_profile "$case_dir/config" "$repo_a" bob
	configure_repo_profile "$case_dir/config" "$repo_b" kevin

	(
		CDPATH=
		cd -- "$repo_a" || exit
		run_git_ident_with_fake_gh "$case_dir/config" "$fake_bin" "$log_path" gh pr list
	)
	status=$?

	assert_status 'repo A gh exits 0' 0 "$status"
	assert_log_contains 'repo A token lookup uses bob' "$log_path" 'auth host=github.com user=bob'
	assert_log_contains 'repo A command gets bob token' "$log_path" 'run args=<pr><list> GH_TOKEN=token-bob'

	: >"$log_path"

	(
		CDPATH=
		cd -- "$repo_b" || exit
		run_git_ident_with_fake_gh "$case_dir/config" "$fake_bin" "$log_path" gh issue list
	)
	status=$?

	assert_status 'repo B gh exits 0' 0 "$status"
	assert_log_contains 'repo B token lookup uses kevin' "$log_path" 'auth host=github.com user=kevin'
	assert_log_contains 'repo B command gets kevin token' "$log_path" 'run args=<issue><list> GH_TOKEN=token-kevin'
}

test_gh_wrapper_unsets_ambient_tokens() {
	case_dir=$tmpdir/ambient-token
	make_config "$case_dir"
	fake_bin=$case_dir/fake-bin
	log_path=$case_dir/gh.log
	key=$fingerprint_one
	repo_path=$case_dir/repo
	make_fake_gh "$fake_bin"
	make_key "$key"
	make_repo "$repo_path"
	write_profile "$case_dir/config" bob 'Bob Kim' 'bob@example.com' "$key" gh github.com bob
	configure_repo_profile "$case_dir/config" "$repo_path" bob

	(
		CDPATH=
		cd -- "$repo_path" || exit
		run_git_ident_with_fake_gh_and_ambient_tokens "$case_dir/config" "$fake_bin" "$log_path" gh repo view
	)
	status=$?

	assert_status 'ambient token command exits 0' 0 "$status"
	assert_log_contains 'ambient token lookup unsets GH_TOKEN' "$log_path" 'auth host=github.com user=bob GH_TOKEN=__unset__'
	assert_log_contains 'ambient token lookup unsets GITHUB_TOKEN' "$log_path" 'GITHUB_TOKEN=__unset__'
	assert_log_contains 'ambient token lookup unsets GH_ENTERPRISE_TOKEN' "$log_path" 'GH_ENTERPRISE_TOKEN=__unset__'
	assert_log_contains 'ambient token lookup unsets GITHUB_ENTERPRISE_TOKEN' "$log_path" 'GITHUB_ENTERPRISE_TOKEN=__unset__'
	assert_log_contains 'ambient token command uses selected token' "$log_path" 'run args=<repo><view> GH_TOKEN=token-bob'
	assert_log_contains 'ambient token command unsets GITHUB_TOKEN' "$log_path" 'GITHUB_TOKEN=__unset__'
	assert_log_contains 'ambient token command unsets GH_ENTERPRISE_TOKEN' "$log_path" 'GH_ENTERPRISE_TOKEN=__unset__'
	assert_log_contains 'ambient token command unsets GITHUB_ENTERPRISE_TOKEN' "$log_path" 'GITHUB_ENTERPRISE_TOKEN=__unset__'
}

test_gh_wrapper_fails_outside_repository_without_fallback() {
	case_dir=$tmpdir/outside-repo
	make_config "$case_dir"
	fake_bin=$case_dir/fake-bin
	log_path=$case_dir/gh.log
	make_fake_gh "$fake_bin"

	(
		CDPATH=
		cd -- "$case_dir" || exit
		run_git_ident_with_fake_gh "$case_dir/config" "$fake_bin" "$log_path" gh pr list
	)
	status=$?

	assert_status 'outside repo exits 1' 1 "$status"
	assert_output_contains 'outside repo error' 'error: not inside a git repository'
	assert_log_empty 'outside repo does not call gh' "$log_path"
}

test_gh_wrapper_fails_without_profile_without_fallback() {
	case_dir=$tmpdir/no-profile
	make_config "$case_dir"
	fake_bin=$case_dir/fake-bin
	log_path=$case_dir/gh.log
	repo_path=$case_dir/repo
	make_fake_gh "$fake_bin"
	make_repo "$repo_path"

	(
		CDPATH=
		cd -- "$repo_path" || exit
		run_git_ident_with_fake_gh "$case_dir/config" "$fake_bin" "$log_path" gh pr list
	)
	status=$?

	assert_status 'no profile exits 1' 1 "$status"
	assert_output_contains 'no profile error' 'error: no git-ident profile configured for this repository'
	assert_output_contains 'no profile hint' 'hint: run git ident use <profile>'
	assert_log_empty 'no profile does not call gh' "$log_path"
}

test_gh_wrapper_fails_when_profile_file_is_missing() {
	case_dir=$tmpdir/missing-profile
	make_config "$case_dir"
	fake_bin=$case_dir/fake-bin
	log_path=$case_dir/gh.log
	key=$fingerprint_one
	repo_path=$case_dir/repo
	make_fake_gh "$fake_bin"
	make_key "$key"
	make_repo "$repo_path"
	write_profile "$case_dir/config" bob 'Bob Kim' 'bob@example.com' "$key" gh github.com bob
	configure_repo_profile "$case_dir/config" "$repo_path" bob
	must rm "$case_dir/config/git-ident/profiles/bob.json"

	(
		CDPATH=
		cd -- "$repo_path" || exit
		run_git_ident_with_fake_gh "$case_dir/config" "$fake_bin" "$log_path" gh pr list
	)
	status=$?

	assert_status 'missing profile exits 1' 1 "$status"
	assert_output_contains 'missing profile error' 'error: profile does not exist: bob'
	assert_log_empty 'missing profile does not call gh' "$log_path"
}

test_gh_wrapper_fails_on_invalid_auth_without_fallback() {
	case_dir=$tmpdir/invalid-auth
	make_config "$case_dir"
	fake_bin=$case_dir/fake-bin
	log_path=$case_dir/gh.log
	key=$fingerprint_one
	repo_path=$case_dir/repo
	make_fake_gh "$fake_bin"
	make_key "$key"
	make_repo "$repo_path"
	write_profile "$case_dir/config" bob 'Bob Kim' 'bob@example.com' "$key" gh github.com bob
	configure_repo_profile "$case_dir/config" "$repo_path" bob
	write_profile "$case_dir/config" bob 'Bob Kim' 'bob@example.com' "$key" unsupported github.com bob

	(
		CDPATH=
		cd -- "$repo_path" || exit
		run_git_ident_with_fake_gh "$case_dir/config" "$fake_bin" "$log_path" gh pr list
	)
	status=$?

	assert_status 'invalid auth exits 1' 1 "$status"
	assert_output_contains 'invalid auth error' 'error: unsupported auth provider for profile bob: unsupported'
	assert_log_empty 'invalid auth does not call gh' "$log_path"
}

test_gh_wrapper_fails_when_token_lookup_fails_without_running_command() {
	case_dir=$tmpdir/token-failure
	make_config "$case_dir"
	fake_bin=$case_dir/fake-bin
	log_path=$case_dir/gh.log
	key=$fingerprint_one
	repo_path=$case_dir/repo
	make_fake_gh "$fake_bin"
	make_key "$key"
	make_repo "$repo_path"
	write_profile "$case_dir/config" missing 'Missing Kim' 'missing@example.com' "$key" gh github.com missing
	configure_repo_profile "$case_dir/config" "$repo_path" missing

	(
		CDPATH=
		cd -- "$repo_path" || exit
		run_git_ident_with_fake_gh "$case_dir/config" "$fake_bin" "$log_path" gh pr list
	)
	status=$?

	assert_status 'token failure exits 1' 1 "$status"
	assert_output_contains 'token failure error' 'error: GitHub account is not authenticated with gh: github.com/missing'
	assert_output_contains 'token failure hint' 'hint: run gh auth login --hostname github.com, then authenticate as missing'
	assert_log_contains 'token failure attempts lookup' "$log_path" 'auth host=github.com user=missing'
	assert_log_not_contains 'token failure does not run command' "$log_path" 'run args='
}

test_gh_wrapper_forwards_help_to_gh() {
	case_dir=$tmpdir/help
	make_config "$case_dir"
	fake_bin=$case_dir/fake-bin
	log_path=$case_dir/gh.log
	key=$fingerprint_one
	repo_path=$case_dir/repo
	make_fake_gh "$fake_bin"
	make_key "$key"
	make_repo "$repo_path"
	write_profile "$case_dir/config" bob 'Bob Kim' 'bob@example.com' "$key" gh github.com bob
	configure_repo_profile "$case_dir/config" "$repo_path" bob

	(
		CDPATH=
		cd -- "$repo_path" || exit
		run_git_ident_with_fake_gh "$case_dir/config" "$fake_bin" "$log_path" gh --help
	)
	status=$?

	assert_status 'gh help exits 0' 0 "$status"
	assert_output_contains 'gh help forwarded' 'fake gh help'
	assert_log_contains 'gh help runs gh help' "$log_path" 'run args=<--help> GH_TOKEN=token-bob'
}

test_gh_wrapper_requires_gh_args() {
	case_dir=$tmpdir/no-args
	make_config "$case_dir"

	run_git_ident "$case_dir/config" gh
	status=$?

	assert_status 'gh without args exits 1' 1 "$status"
	assert_output_contains 'gh without args usage' 'usage: git ident gh <gh-args>'
}

test_gh_wrapper_uses_repository_profile_token
test_gh_wrapper_unsets_ambient_tokens
test_gh_wrapper_fails_outside_repository_without_fallback
test_gh_wrapper_fails_without_profile_without_fallback
test_gh_wrapper_fails_when_profile_file_is_missing
test_gh_wrapper_fails_on_invalid_auth_without_fallback
test_gh_wrapper_fails_when_token_lookup_fails_without_running_command
test_gh_wrapper_forwards_help_to_gh
test_gh_wrapper_requires_gh_args

printf 'summary: %s passed, %s failed\n' "$pass_count" "$fail_count"

[ "$fail_count" -eq 0 ]
