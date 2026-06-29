#!/bin/sh
set -u

repo_dir=$(
	CDPATH=
	cd -- "$(dirname -- "$0")/../.." && pwd
)

tmpdir=$(mktemp -d "${TMPDIR:-/tmp}/git-ident-profile-recovery-test.XXXXXX")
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

run_git_ident_with_path() {
	config_home=$1
	path_prefix=$2
	shift 2

	PATH=$path_prefix:$fake_agent_bin:$repo_dir/bin:$PATH XDG_CONFIG_HOME=$config_home git ident "$@" >"$last_out" 2>"$last_err"
}

run_git_ident_stdin_with_path() {
	input=$1
	config_home=$2
	path_prefix=$3
	shift 3

	printf '%s\n' "$input" | PATH=$path_prefix:$fake_agent_bin:$repo_dir/bin:$PATH XDG_CONFIG_HOME=$config_home git ident "$@" >"$last_out" 2>"$last_err"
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

make_fake_git_fail_user_email() {
	fake_bin=$1
	real_git=$(command -v git)

	must mkdir -p "$fake_bin"
	cat >"$fake_bin/git" <<EOF || exit 1
#!/bin/sh
if [ "\${1:-}" = ident ]; then
	shift
	exec "$repo_dir/bin/git-ident" "\$@"
fi

if [ "\${1:-}" = config ] && [ "\${2:-}" = --local ] && [ "\${3:-}" = user.email ] && [ "\${4:-}" = alice@example.com ]; then
	printf '%s\n' 'injected git config failure: user.email' >&2
	exit 1
fi

exec "$real_git" "\$@"
EOF
	must chmod +x "$fake_bin/git"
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

assert_file_absent() {
	name=$1
	path=$2

	if [ -e "$path" ]; then
		report_fail "$name (unexpected file: $path)"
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
	key=$3
	expected=$4

	actual=$(git -C "$repo_path" config --local --get "$key" || true)
	if [ "$actual" = "$expected" ]; then
		report_pass "$name"
	else
		report_fail "$name (expected $key=$expected, got $actual)"
	fi
}

assert_git_config_absent() {
	name=$1
	repo_path=$2
	key=$3

	if git -C "$repo_path" config --local --get "$key" >/dev/null 2>&1; then
		report_fail "$name (unexpected config: $key)"
	else
		report_pass "$name"
	fi
}

test_use_auth_mismatch_does_not_write_state() {
	case_dir=$tmpdir/use-auth-mismatch
	make_config "$case_dir"
	key=$fingerprint_one
	repo_path=$case_dir/repo
	make_key "$key"
	make_repo "$repo_path"
	write_profile "$case_dir/config" alice 'Alice Kim' 'alice@example.com' "$key" alice
	git -C "$repo_path" config --local remote.origin.url 'https://bob@github.com/example/repo.git'
	git -C "$repo_path" config --local user.name 'Original Name'

	(
		CDPATH=
		cd -- "$repo_path" || exit
		run_git_ident "$case_dir/config" use alice
	)
	status=$?

	assert_status 'use auth mismatch exits 1' 1 "$status"
	assert_output_contains 'use auth mismatch error' 'error: HTTPS origin uses a different GitHub user: bob'
	assert_output_contains 'use auth mismatch hint' 'hint: remove the username from the remote URL or use GitHub auth user: bob'
	assert_git_config 'use auth mismatch keeps user.name' "$repo_path" user.name 'Original Name'
	assert_git_config_absent 'use auth mismatch leaves email unset' "$repo_path" user.email
	assert_git_config_absent 'use auth mismatch leaves signing command unset' "$repo_path" gpg.ssh.defaultKeyCommand
	assert_git_config_absent 'use auth mismatch leaves signing unset' "$repo_path" user.signingKey
	assert_git_config_absent 'use auth mismatch leaves credential username unset' "$repo_path" credential.https://github.com.username
	assert_file_absent 'use auth mismatch does not create projects.json' "$case_dir/config/git-ident/projects.json"
}

test_use_apply_failure_removes_new_project_entry_and_restores_config() {
	case_dir=$tmpdir/use-apply-failure
	make_config "$case_dir"
	fake_bin=$case_dir/fake-bin
	key=$fingerprint_one
	repo_path=$case_dir/repo
	make_fake_git_fail_user_email "$fake_bin"
	make_key "$key"
	make_repo "$repo_path"
	write_profile "$case_dir/config" alice 'Alice Kim' 'alice@example.com' "$key" alice
	git -C "$repo_path" config --local user.name 'Original Name'

	(
		CDPATH=
		cd -- "$repo_path" || exit
		run_git_ident_with_path "$case_dir/config" "$fake_bin" use alice
	)
	status=$?

	assert_status 'use apply failure exits 1' 1 "$status"
	assert_output_contains 'use apply failure injected error' 'injected git config failure: user.email'
	assert_git_config 'use apply failure restores user.name' "$repo_path" user.name 'Original Name'
	assert_git_config_absent 'use apply failure leaves user.email unset' "$repo_path" user.email
	assert_git_config_absent 'use apply failure leaves useConfigOnly unset' "$repo_path" user.useConfigOnly
	assert_git_config_absent 'use apply failure leaves gpg.format unset' "$repo_path" gpg.format
	assert_git_config_absent 'use apply failure leaves signing command unset' "$repo_path" gpg.ssh.defaultKeyCommand
	assert_git_config_absent 'use apply failure leaves signing key unset' "$repo_path" user.signingKey
	assert_file_absent_or_not_contains 'use apply failure removes project entry' "$case_dir/config/git-ident/projects.json" "$repo_path"
}

test_edit_reverts_profile_and_repository_on_reapply_failure() {
	case_dir=$tmpdir/edit-reapply-failure
	make_config "$case_dir"
	fake_bin=$case_dir/fake-bin
	key=$fingerprint_one
	repo_path=$case_dir/repo
	make_fake_gh "$fake_bin"
	make_key "$key"
	make_repo "$repo_path"
	write_profile "$case_dir/config" alice 'Alice Kim' 'alice@example.com' "$key" alice
	git -C "$repo_path" config --local remote.origin.url 'https://alice@github.com/example/repo.git'

	(
		CDPATH=
		cd -- "$repo_path" || exit
		run_git_ident_with_path "$case_dir/config" "$fake_bin" use alice
	)
	status=$?

	assert_status 'edit setup use exits 0' 0 "$status"

	edit_input=$(printf '%s\n%s\n%s\n%s\n' 'Changed Name' 'changed@example.com' "$key" bob)
	run_git_ident_stdin_with_path "$edit_input" "$case_dir/config" "$fake_bin" edit alice
	status=$?

	assert_status 'edit reapply failure exits 1' 1 "$status"
	assert_output_contains 'edit mismatch error' 'error: HTTPS origin uses a different GitHub user: alice'
	assert_output_contains 'edit restore message' 'error: restored previous profile after apply failure'
	assert_file_contains 'edit restores profile auth user' "$case_dir/config/git-ident/profiles/alice.json" '"user":"alice"'
	assert_file_contains 'edit restores profile name' "$case_dir/config/git-ident/profiles/alice.json" '"name":"Alice Kim"'
	assert_file_not_contains 'edit removes failed auth user from profile' "$case_dir/config/git-ident/profiles/alice.json" '"user":"bob"'
	assert_file_not_contains 'edit removes failed email from profile' "$case_dir/config/git-ident/profiles/alice.json" 'changed@example.com'
	assert_git_config 'edit keeps repository user.name' "$repo_path" user.name 'Alice Kim'
	assert_git_config 'edit keeps repository user.email' "$repo_path" user.email 'alice@example.com'
	assert_git_config 'edit keeps credential username' "$repo_path" credential.https://github.com.username alice
	assert_file_contains 'edit keeps projects profile entry' "$case_dir/config/git-ident/projects.json" "\"$repo_path\""
}

test_use_auth_mismatch_does_not_write_state
test_use_apply_failure_removes_new_project_entry_and_restores_config
test_edit_reverts_profile_and_repository_on_reapply_failure

printf 'summary: %s passed, %s failed\n' "$pass_count" "$fail_count"

[ "$fail_count" -eq 0 ]
