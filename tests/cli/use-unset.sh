#!/bin/sh
set -u

repo_dir=$(
	CDPATH=
	cd -- "$(dirname -- "$0")/../.." && pwd
)

tmpdir=$(mktemp -d "${TMPDIR:-/tmp}/git-ident-use-unset-test.XXXXXX")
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

make_fake_ssh_add_failure() {
	fake_bin=$1

	must mkdir -p "$fake_bin"
	cat >"$fake_bin/ssh-add" <<'EOF' || exit 1
#!/bin/sh
exit 1
EOF
	must chmod +x "$fake_bin/ssh-add"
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

make_fake_gh() {
	fake_bin=$1

	must mkdir -p "$fake_bin"
	cat >"$fake_bin/gh" <<'EOF' || exit 1
#!/bin/sh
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
	if [ "$host" = github.com ] && [ "$user" = alice ]; then
		printf '%s\n' 'token-alice'
		exit 0
	fi
fi
exit 1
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

assert_stdout_contains() {
	name=$1
	pattern=$2

	if grep -F -- "$pattern" "$last_out" >/dev/null 2>&1; then
		report_pass "$name"
	else
		report_fail "$name (missing from stdout: $pattern)"
	fi
}

assert_stderr_contains() {
	name=$1
	pattern=$2

	if grep -F -- "$pattern" "$last_err" >/dev/null 2>&1; then
		report_pass "$name"
	else
		report_fail "$name (missing from stderr: $pattern)"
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

assert_file_not_contains() {
	name=$1
	path=$2
	pattern=$3

	if grep -F -- "$pattern" "$path" >/dev/null 2>&1; then
		report_fail "$name (unexpected in $path: $pattern)"
	else
		report_pass "$name"
	fi
}

assert_file_absent_or_not_contains() {
	name=$1
	path=$2
	pattern=$3

	if [ ! -e "$path" ]; then
		report_pass "$name"
	elif grep -F -- "$pattern" "$path" >/dev/null 2>&1; then
		report_fail "$name (unexpected in $path: $pattern)"
	else
		report_pass "$name"
	fi
}

assert_git_config() {
	name=$1
	repo_path=$2
	config_key=$3
	expected_value=$4

	actual_value=$(git -C "$repo_path" config --local --get "$config_key" || true)
	if [ "$actual_value" = "$expected_value" ]; then
		report_pass "$name"
	else
		report_fail "$name (expected $config_key=$expected_value, got $actual_value)"
	fi
}

assert_git_config_absent() {
	name=$1
	repo_path=$2
	config_key=$3

	if git -C "$repo_path" config --local --get "$config_key" >/dev/null 2>&1; then
		report_fail "$name (unexpected config: $config_key)"
	else
		report_pass "$name"
	fi
}

test_use_and_unset_restore_local_config() {
	case_dir=$tmpdir/use-unset
	make_config "$case_dir"
	fake_bin=$case_dir/fake-bin
	key_path=$case_dir/signing/id_ed25519
	make_signing_key "$key_path"
	make_fake_ssh_add "$fake_bin" "$key_path.pub"
	key=$(signing_fingerprint "$key_path.pub")
	public_key=$(sed -n '1p' "$key_path.pub")
	repo_path=$case_dir/repo
	make_repo "$repo_path"
	write_profile "$case_dir/config" alice 'Alice Kim' 'alice@example.com' "$key" alice
	git -C "$repo_path" config --local user.name 'Original Name'
	git -C "$repo_path" config --local user.email 'original@example.com'
	git -C "$repo_path" config --local user.useConfigOnly false
	git -C "$repo_path" config --local gpg.ssh.defaultKeyCommand preexisting-command

	(
		CDPATH=
		cd -- "$repo_path" || exit
		run_git_ident_with_path "$case_dir/config" "$fake_bin" use alice
	)
	status=$?

	assert_status 'use exits 0' 0 "$status"
	assert_output_contains 'use output' 'using profile: alice'
	assert_file_not_contains 'use no remote omits ssh note' "$last_err" 'note: SSH remote authentication is handled by your SSH setup'
	assert_git_config 'use sets user.name' "$repo_path" user.name 'Alice Kim'
	assert_git_config 'use sets user.email' "$repo_path" user.email 'alice@example.com'
	assert_git_config 'use sets useConfigOnly' "$repo_path" user.useConfigOnly true
	assert_git_config 'use sets gpg.format' "$repo_path" gpg.format ssh
	assert_git_config 'use sets signing key literal' "$repo_path" user.signingKey "key::$public_key"
	assert_git_config 'use leaves default key command untouched' "$repo_path" gpg.ssh.defaultKeyCommand preexisting-command
	assert_file_contains 'use writes project entry' "$case_dir/config/git-ident/projects.json" "$repo_path"
	assert_file_contains 'use backs up original name' "$case_dir/config/git-ident/projects.json" 'Original Name'

	(
		CDPATH=
		cd -- "$repo_path" || exit
		run_git_ident "$case_dir/config" unset
	)
	status=$?

	assert_status 'unset exits 0' 0 "$status"
	assert_output_contains 'unset output' 'unset profile for this repository'
	assert_git_config 'unset restores user.name' "$repo_path" user.name 'Original Name'
	assert_git_config 'unset restores user.email' "$repo_path" user.email 'original@example.com'
	assert_git_config 'unset restores useConfigOnly' "$repo_path" user.useConfigOnly false
	assert_git_config_absent 'unset removes gpg.format' "$repo_path" gpg.format
	assert_git_config 'unset leaves default key command untouched' "$repo_path" gpg.ssh.defaultKeyCommand preexisting-command
	assert_git_config_absent 'unset removes signing key' "$repo_path" user.signingKey
	assert_file_not_contains 'unset removes project entry' "$case_dir/config/git-ident/projects.json" "$repo_path"
}

test_unset_without_profile_is_noop() {
	case_dir=$tmpdir/unset-noop
	make_config "$case_dir"
	repo_path=$case_dir/repo
	make_repo "$repo_path"
	git -C "$repo_path" config --local user.name 'Keep Me'

	(
		CDPATH=
		cd -- "$repo_path" || exit
		run_git_ident "$case_dir/config" unset
	)
	status=$?

	assert_status 'unset noop exits 0' 0 "$status"
	assert_output_contains 'unset noop message' 'no profile configured for this repository'
	assert_git_config 'unset noop keeps user.name' "$repo_path" user.name 'Keep Me'
}

test_use_without_agent_key_fails() {
	case_dir=$tmpdir/use-missing-agent-key
	make_config "$case_dir"
	fake_bin=$case_dir/fake-bin
	make_fake_ssh_add_failure "$fake_bin"
	repo_path=$case_dir/repo
	make_repo "$repo_path"
	write_profile "$case_dir/config" alice 'Alice Kim' 'alice@example.com' 'SHA256:1111111111111111111111111111111111111111111' alice

	(
		CDPATH=
		cd -- "$repo_path" || exit
		run_git_ident_with_path "$case_dir/config" "$fake_bin" use alice
	)
	status=$?

	assert_status 'use missing agent exits 1' 1 "$status"
	assert_output_contains 'use missing agent error' 'error: SSH agent is not available or has no keys'
	assert_git_config_absent 'use missing agent leaves signing key unset' "$repo_path" user.signingKey
	assert_file_absent_or_not_contains 'use missing agent does not keep project entry' "$case_dir/config/git-ident/projects.json" "$repo_path"
}

test_ssh_remote_note() {
	case_dir=$tmpdir/ssh-remote-note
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

	(
		CDPATH=
		cd -- "$repo_path" || exit
		run_git_ident_with_path "$case_dir/config" "$fake_bin" use alice
	)
	status=$?

	assert_status 'ssh remote use exits 0' 0 "$status"
	assert_stdout_contains 'ssh remote use stdout' 'using profile: alice'
	assert_stderr_contains 'ssh remote note stderr' 'note: SSH remote authentication is handled by your SSH setup'
	assert_git_config_absent 'ssh remote does not configure https username' "$repo_path" credential.https://github.com.username
	assert_git_config_absent 'ssh remote does not configure https helper' "$repo_path" credential.https://github.com.helper
}

test_https_credential_helper_and_unset_restore() {
	case_dir=$tmpdir/https-auth
	make_config "$case_dir"
	fake_bin=$case_dir/fake-bin
	key_path=$case_dir/signing/id_ed25519
	make_signing_key "$key_path"
	make_fake_ssh_add "$fake_bin" "$key_path.pub"
	key=$(signing_fingerprint "$key_path.pub")
	repo_path=$case_dir/repo
	make_fake_gh "$fake_bin"
	make_repo "$repo_path"
	write_profile "$case_dir/config" alice 'Alice Kim' 'alice@example.com' "$key" alice
	git -C "$repo_path" config --local remote.origin.url 'https://github.com/example/repo.git'

	(
		CDPATH=
		cd -- "$repo_path" || exit
		run_git_ident_with_path "$case_dir/config" "$fake_bin" use alice
	)
	status=$?

	assert_status 'https use exits 0' 0 "$status"
	assert_file_not_contains 'https use omits ssh note' "$last_err" 'note: SSH remote authentication is handled by your SSH setup'
	assert_git_config 'https username configured' "$repo_path" credential.https://github.com.username alice
	git -C "$repo_path" config --local --get-all credential.https://github.com.helper >"$case_dir/helpers.txt" 2>/dev/null || true
	assert_file_contains 'https helper configured' "$case_dir/helpers.txt" '!git-ident credential-helper'

	printf 'protocol=https\nhost=github.com\n\n' |
		PATH=$fake_bin:$repo_dir/bin:$PATH XDG_CONFIG_HOME=$case_dir/config git -C "$repo_path" credential fill >"$last_out" 2>"$last_err"
	status=$?

	assert_status 'credential fill exits 0' 0 "$status"
	assert_output_contains 'credential fill username' 'username=alice'
	assert_output_contains 'credential fill token' 'password=token-alice'

	(
		CDPATH=
		cd -- "$repo_path" || exit
		run_git_ident_with_path "$case_dir/config" "$fake_bin" unset
	)
	status=$?

	assert_status 'https unset exits 0' 0 "$status"
	assert_git_config_absent 'https unset removes username' "$repo_path" credential.https://github.com.username
	assert_git_config_absent 'https unset removes helper' "$repo_path" credential.https://github.com.helper
}

test_use_and_unset_restore_local_config
test_unset_without_profile_is_noop
test_use_without_agent_key_fails
test_ssh_remote_note
test_https_credential_helper_and_unset_restore

printf 'summary: %s passed, %s failed\n' "$pass_count" "$fail_count"

[ "$fail_count" -eq 0 ]
