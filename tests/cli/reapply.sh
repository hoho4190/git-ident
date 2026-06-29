#!/bin/sh
set -u

repo_dir=$(
	CDPATH=
	cd -- "$(dirname -- "$0")/../.." && pwd
)

tmpdir=$(mktemp -d "${TMPDIR:-/tmp}/git-ident-reapply-test.XXXXXX")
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

	PATH=$path_prefix:$repo_dir/bin:$PATH XDG_CONFIG_HOME=$config_home git ident "$@" >"$last_out" 2>"$last_err"
}

run_git_ident_stdin() {
	input=$1
	config_home=$2
	shift 2

	printf '%s' "$input" | PATH=$fake_agent_bin:$repo_dir/bin:$PATH XDG_CONFIG_HOME=$config_home git ident "$@" >"$last_out" 2>"$last_err"
}

run_git_ident_eof() {
	config_home=$1
	shift

	PATH=$fake_agent_bin:$repo_dir/bin:$PATH XDG_CONFIG_HOME=$config_home git ident "$@" >"$last_out" 2>"$last_err" </dev/null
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

write_project() {
	config_home=$1
	project_root=$2
	profile=$3

	cat >"$config_home/git-ident/projects.json" <<EOF || exit 1
{"version":1,"projects":{"$project_root":{"profile":"$profile","gitConfigBackup":{"commitMetadata":{"user.name":{"present":true,"value":"Original Name"},"user.email":{"present":true,"value":"original@example.com"},"user.useConfigOnly":{"present":false}},"signing":{"gpg.format":{"present":false},"user.signingKey":{"present":false},"commit.gpgSign":{"present":false},"tag.gpgSign":{"present":false}}}}}}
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

test_no_projects() {
	case_dir=$tmpdir/no-projects
	make_config "$case_dir"

	run_git_ident "$case_dir/config" reapply
	status=$?

	assert_status 'no projects exits 0' 0 "$status"
	assert_output_contains 'no repositories message' 'no repositories to reapply'
}

test_empty_projects() {
	case_dir=$tmpdir/empty-projects
	make_config "$case_dir"
	printf '%s\n' '{"version":1,"projects":{}}' >"$case_dir/config/git-ident/projects.json"

	run_git_ident "$case_dir/config" reapply
	status=$?

	assert_status 'empty projects exits 0' 0 "$status"
	assert_output_contains 'empty repositories message' 'no repositories to reapply'
}

test_malformed_projects() {
	case_dir=$tmpdir/malformed-json
	make_config "$case_dir"
	printf '%s\n' '{' >"$case_dir/config/git-ident/projects.json"

	run_git_ident "$case_dir/config" reapply
	status=$?

	assert_status 'malformed projects exits 1' 1 "$status"
	assert_output_contains 'malformed projects error' 'projects.json: invalid JSON object'
}

test_top_level_non_object() {
	case_dir=$tmpdir/top-non-object
	make_config "$case_dir"
	printf '%s\n' '[]' >"$case_dir/config/git-ident/projects.json"

	run_git_ident "$case_dir/config" reapply
	status=$?

	assert_status 'top-level non-object exits 1' 1 "$status"
	assert_output_contains 'top-level non-object error' 'projects.json: invalid JSON object'
}

test_projects_non_object_with_prune() {
	case_dir=$tmpdir/projects-non-object
	make_config "$case_dir"
	projects_path=$case_dir/config/git-ident/projects.json
	printf '%s\n' '{"version":1,"projects":[]}' >"$projects_path"
	cp "$projects_path" "$case_dir/before.json"

	run_git_ident "$case_dir/config" reapply --prune
	status=$?

	assert_status 'projects non-object exits 1' 1 "$status"
	assert_output_contains 'projects non-object error' 'projects.json: projects must be an object'
	if cmp -s "$case_dir/before.json" "$projects_path"; then
		report_pass 'malformed prune does not rewrite projects'
	else
		report_fail 'malformed prune rewrote projects'
	fi
}

test_unsupported_version() {
	case_dir=$tmpdir/unsupported-version
	make_config "$case_dir"
	printf '%s\n' '{"version":2,"projects":{}}' >"$case_dir/config/git-ident/projects.json"

	run_git_ident "$case_dir/config" reapply
	status=$?

	assert_status 'unsupported version exits 1' 1 "$status"
	assert_output_contains 'unsupported version error' 'projects.json: unsupported version'
}

test_valid_project_reapply() {
	case_dir=$tmpdir/valid-project
	make_config "$case_dir"
	key=$fingerprint_one
	repo_path=$case_dir/repo
	make_key "$key"
	make_repo "$repo_path"
	git -C "$repo_path" config --local user.name 'Wrong Name'
	git -C "$repo_path" config --local user.email 'wrong@example.com'
	write_profile "$case_dir/config" alice 'Alice Kim' 'alice@example.com' "$key" alice
	write_project "$case_dir/config" "$repo_path" alice

	run_git_ident "$case_dir/config" reapply
	status=$?

	assert_status 'valid project exits 0' 0 "$status"
	assert_output_contains 'valid project output' "applied profile: $repo_path (alice)"
	assert_git_config 'valid project user.name reapplied' "$repo_path" user.name 'Alice Kim'
	assert_git_config 'valid project user.email reapplied' "$repo_path" user.email 'alice@example.com'
	assert_file_contains 'backup metadata preserved' "$case_dir/config/git-ident/projects.json" 'Original Name'

	mkdir -p "$case_dir/outside"
	git -C "$repo_path" config --local user.name 'Changed Outside'
	(
		CDPATH=
		cd -- "$case_dir/outside" || exit
		run_git_ident "$case_dir/config" reapply
	)
	status=$?

	assert_status 'outside repo reapply exits 0' 0 "$status"
	assert_git_config 'outside repo reapply updated tracked repo' "$repo_path" user.name 'Alice Kim'
}

test_stale_missing() {
	case_dir=$tmpdir/stale-missing
	make_config "$case_dir"
	key=$fingerprint_one
	missing=$case_dir/missing-repo
	make_key "$key"
	write_profile "$case_dir/config" alice 'Alice Kim' 'alice@example.com' "$key" alice
	write_project "$case_dir/config" "$missing" alice

	run_git_ident "$case_dir/config" reapply
	status=$?

	assert_status 'stale missing exits 0' 0 "$status"
	assert_output_contains 'stale missing warning' "warning: repository $missing: missing"
	assert_file_contains 'stale missing entry kept' "$case_dir/config/git-ident/projects.json" "$missing"
}

test_stale_not_repo() {
	case_dir=$tmpdir/not-repo
	make_config "$case_dir"
	key=$fingerprint_one
	not_repo=$case_dir/not-repo
	make_key "$key"
	mkdir -p "$not_repo"
	write_profile "$case_dir/config" alice 'Alice Kim' 'alice@example.com' "$key" alice
	write_project "$case_dir/config" "$not_repo" alice

	run_git_ident "$case_dir/config" reapply
	status=$?

	assert_status 'not-repo exits 0' 0 "$status"
	assert_output_contains 'not-repo warning' "warning: repository $not_repo: not a git repository"
}

test_stale_root_mismatch() {
	case_dir=$tmpdir/root-mismatch
	make_config "$case_dir"
	key=$fingerprint_one
	repo_path=$case_dir/repo
	subdir=$repo_path/subdir
	make_key "$key"
	make_repo "$repo_path"
	mkdir -p "$subdir"
	write_profile "$case_dir/config" alice 'Alice Kim' 'alice@example.com' "$key" alice
	write_project "$case_dir/config" "$subdir" alice

	run_git_ident "$case_dir/config" reapply
	status=$?

	assert_status 'root mismatch exits 0' 0 "$status"
	assert_output_contains 'root mismatch warning' "warning: repository $subdir: repository root mismatch"
}

test_check_stale_warning() {
	case_dir=$tmpdir/check-stale-warning
	make_config "$case_dir"
	key=$fingerprint_one
	missing=$case_dir/missing-repo
	make_key "$key"
	write_profile "$case_dir/config" alice 'Alice Kim' 'alice@example.com' "$key" alice
	write_project "$case_dir/config" "$missing" alice

	run_git_ident "$case_dir/config" check
	status=$?

	assert_status 'check stale warning exits 0' 0 "$status"
	assert_output_contains 'check profile ok output' 'profile: alice (ok)'
	assert_output_contains 'check stale warning output' "warning: repository $missing: missing"
	assert_output_contains 'check repositories summary' 'repositories: checked 1'
	assert_output_contains 'check stale warning summary' 'check passed with 1 warning(s)'
}

test_check_does_not_read_agent() {
	case_dir=$tmpdir/check-no-agent
	make_config "$case_dir"
	key=$fingerprint_one
	fake_bin=$case_dir/fake-bin
	make_fake_ssh_add_failure "$fake_bin"
	write_profile "$case_dir/config" alice 'Alice Kim' 'alice@example.com' "$key" alice

	run_git_ident_with_path "$case_dir/config" "$fake_bin" check
	status=$?

	assert_status 'check no agent exits 0' 0 "$status"
	assert_output_contains 'check no agent profile ok' 'profile: alice (ok)'
}

test_edit_reapply_messages() {
	case_dir=$tmpdir/edit-reapply-messages
	make_config "$case_dir"
	key=$fingerprint_one
	repo_path=$case_dir/repo
	make_key "$key"
	make_repo "$repo_path"
	write_profile "$case_dir/config" alice 'Alice Kim' 'alice@example.com' "$key" alice
	write_project "$case_dir/config" "$repo_path" alice

	run_git_ident_stdin "$(printf '\n\n\n\nx')" "$case_dir/config" edit alice
	status=$?

	assert_status 'edit reapply messages exits 0' 0 "$status"
	assert_output_contains 'edit profile file updated message' 'updated profile file: alice'
	assert_output_contains 'edit reapply start message' 'reapplying profile to tracked repositories: alice'
	assert_output_contains 'edit applied project message' "applied profile: $repo_path"
	assert_output_contains 'edit final updated message' 'updated profile: alice'
}

test_entry_string() {
	case_dir=$tmpdir/entry-string
	make_config "$case_dir"
	repo_path=$case_dir/repo
	make_repo "$repo_path"
	printf '{"version":1,"projects":{"%s":"alice"}}\n' "$repo_path" >"$case_dir/config/git-ident/projects.json"

	run_git_ident "$case_dir/config" reapply
	status=$?

	assert_status 'entry string exits 1' 1 "$status"
	assert_output_contains 'entry string error' 'entry must be an object'
}

test_relative_key() {
	case_dir=$tmpdir/relative-key
	make_config "$case_dir"
	printf '%s\n' '{"version":1,"projects":{"relative/repo":{"profile":"alice"}}}' >"$case_dir/config/git-ident/projects.json"

	run_git_ident "$case_dir/config" reapply
	status=$?

	assert_status 'relative key exits 1' 1 "$status"
	assert_output_contains 'relative key error' 'path must be absolute'
}

test_empty_profile() {
	case_dir=$tmpdir/empty-profile
	make_config "$case_dir"
	repo_path=$case_dir/repo
	make_repo "$repo_path"
	printf '{"version":1,"projects":{"%s":{"profile":""}}}\n' "$repo_path" >"$case_dir/config/git-ident/projects.json"

	run_git_ident "$case_dir/config" reapply
	status=$?

	assert_status 'empty profile exits 1' 1 "$status"
	assert_output_contains 'empty profile error' 'profile must not be empty'
}

test_invalid_profile_name() {
	case_dir=$tmpdir/invalid-profile-name
	make_config "$case_dir"
	repo_path=$case_dir/repo
	make_repo "$repo_path"
	printf '{"version":1,"projects":{"%s":{"profile":"bad name"}}}\n' "$repo_path" >"$case_dir/config/git-ident/projects.json"

	run_git_ident "$case_dir/config" reapply
	status=$?

	assert_status 'invalid profile name exits 1' 1 "$status"
	assert_output_contains 'invalid profile name error' 'profile name must not contain whitespace'
}

test_missing_profile() {
	case_dir=$tmpdir/missing-profile
	make_config "$case_dir"
	repo_path=$case_dir/repo
	make_repo "$repo_path"
	write_project "$case_dir/config" "$repo_path" missing

	run_git_ident "$case_dir/config" reapply
	status=$?

	assert_status 'missing profile exits 1' 1 "$status"
	assert_output_contains 'missing profile error' 'profile does not exist: missing'
}

test_malformed_profile() {
	case_dir=$tmpdir/malformed-profile
	make_config "$case_dir"
	repo_path=$case_dir/repo
	make_repo "$repo_path"
	printf '%s\n' '{' >"$case_dir/config/git-ident/profiles/alice.json"
	write_project "$case_dir/config" "$repo_path" alice

	run_git_ident "$case_dir/config" reapply
	status=$?

	assert_status 'malformed profile exits 1' 1 "$status"
	assert_output_contains 'malformed profile error' 'profile is invalid: alice'
}

test_profile_non_object() {
	case_dir=$tmpdir/profile-non-object
	make_config "$case_dir"
	repo_path=$case_dir/repo
	make_repo "$repo_path"
	printf '%s\n' '[]' >"$case_dir/config/git-ident/profiles/alice.json"
	write_project "$case_dir/config" "$repo_path" alice

	run_git_ident "$case_dir/config" reapply
	status=$?

	assert_status 'profile non-object exits 1' 1 "$status"
	assert_output_contains 'profile non-object error' 'profile is invalid: alice'
}

test_profile_missing_field() {
	case_dir=$tmpdir/profile-missing-field
	make_config "$case_dir"
	key=$fingerprint_one
	repo_path=$case_dir/repo
	make_key "$key"
	make_repo "$repo_path"
	printf '{"name":"Alice","email":"alice@example.com","signingKey":"%s","auth":{"provider":"gh","host":"github.com"}}\n' "$key" >"$case_dir/config/git-ident/profiles/alice.json"
	write_project "$case_dir/config" "$repo_path" alice

	run_git_ident "$case_dir/config" reapply
	status=$?

	assert_status 'profile missing field exits 1' 1 "$status"
	assert_output_contains 'profile missing field error' 'auth.user must be a string'
}

test_bad_signing_key() {
	case_dir=$tmpdir/bad-signing
	make_config "$case_dir"
	repo_path=$case_dir/repo
	make_repo "$repo_path"
	write_profile "$case_dir/config" alice 'Alice Kim' 'alice@example.com' 'MD5:aa:bb:cc' alice
	write_project "$case_dir/config" "$repo_path" alice

	run_git_ident "$case_dir/config" reapply
	status=$?

	assert_status 'bad signing exits 1' 1 "$status"
	assert_output_contains 'bad signing error' 'signing key fingerprint must use SHA256:<fingerprint>'
}

test_bad_auth_provider() {
	case_dir=$tmpdir/bad-auth-provider
	make_config "$case_dir"
	key=$fingerprint_one
	repo_path=$case_dir/repo
	make_key "$key"
	make_repo "$repo_path"
	write_profile "$case_dir/config" alice 'Alice Kim' 'alice@example.com' "$key" alice
	perl -0pi -e 's/"provider":"gh"/"provider":"bad"/' "$case_dir/config/git-ident/profiles/alice.json"
	write_project "$case_dir/config" "$repo_path" alice

	run_git_ident "$case_dir/config" reapply
	status=$?

	assert_status 'bad auth provider exits 1' 1 "$status"
	assert_output_contains 'bad auth provider error' 'unsupported auth provider: bad'
}

test_bad_auth_host() {
	case_dir=$tmpdir/bad-auth-host
	make_config "$case_dir"
	key=$fingerprint_one
	repo_path=$case_dir/repo
	make_key "$key"
	make_repo "$repo_path"
	write_profile "$case_dir/config" alice 'Alice Kim' 'alice@example.com' "$key" alice
	perl -0pi -e 's/"host":"github.com"/"host":"example.com"/' "$case_dir/config/git-ident/profiles/alice.json"
	write_project "$case_dir/config" "$repo_path" alice

	run_git_ident "$case_dir/config" reapply
	status=$?

	assert_status 'bad auth host exits 1' 1 "$status"
	assert_output_contains 'bad auth host error' 'unsupported auth host: example.com'
}

test_continue_after_error() {
	case_dir=$tmpdir/continue-after-error
	make_config "$case_dir"
	key=$fingerprint_one
	bad_repo=$case_dir/repo-bad
	good_repo=$case_dir/repo-good
	make_key "$key"
	make_repo "$bad_repo"
	make_repo "$good_repo"
	git -C "$good_repo" config --local user.name 'Wrong Name'
	write_profile "$case_dir/config" alice 'Alice Kim' 'alice@example.com' "$key" alice
	cat >"$case_dir/config/git-ident/projects.json" <<EOF
{"version":1,"projects":{"$bad_repo":{"profile":"missing"},"$good_repo":{"profile":"alice"}}}
EOF

	run_git_ident "$case_dir/config" reapply
	status=$?

	assert_status 'continues after project error exits 1' 1 "$status"
	assert_output_contains 'continues after project error applies good' "applied profile: $good_repo (alice)"
	assert_git_config 'good project applied after earlier error' "$good_repo" user.name 'Alice Kim'
}

test_auth_mismatch() {
	case_dir=$tmpdir/auth-mismatch
	make_config "$case_dir"
	key=$fingerprint_one
	repo_path=$case_dir/repo
	make_key "$key"
	make_repo "$repo_path"
	git -C "$repo_path" config --local remote.origin.url 'https://bob@github.com/example/repo.git'
	write_profile "$case_dir/config" alice 'Alice Kim' 'alice@example.com' "$key" alice
	write_project "$case_dir/config" "$repo_path" alice

	run_git_ident "$case_dir/config" reapply
	status=$?

	assert_status 'auth mismatch exits 1' 1 "$status"
	assert_output_contains 'auth mismatch error' 'HTTPS origin uses a different GitHub user: bob'
}

test_prune_cancelled_by_no() {
	case_dir=$tmpdir/prune-n
	make_config "$case_dir"
	key=$fingerprint_one
	missing=$case_dir/missing-repo
	make_key "$key"
	write_profile "$case_dir/config" alice 'Alice Kim' 'alice@example.com' "$key" alice
	write_project "$case_dir/config" "$missing" alice

	run_git_ident_stdin 'n
' "$case_dir/config" reapply --prune
	status=$?

	assert_status 'prune n exits 0' 0 "$status"
	assert_output_contains 'prune n cancelled' 'prune cancelled'
	assert_file_contains 'prune n keeps stale entry' "$case_dir/config/git-ident/projects.json" "$missing"
}

test_prune_cancelled_by_eof() {
	case_dir=$tmpdir/prune-eof
	make_config "$case_dir"
	key=$fingerprint_one
	missing=$case_dir/missing-repo
	make_key "$key"
	write_profile "$case_dir/config" alice 'Alice Kim' 'alice@example.com' "$key" alice
	write_project "$case_dir/config" "$missing" alice

	run_git_ident_eof "$case_dir/config" reapply --prune
	status=$?

	assert_status 'prune EOF exits 0' 0 "$status"
	assert_output_contains 'prune EOF cancelled' 'prune cancelled'
	assert_file_contains 'prune EOF keeps stale entry' "$case_dir/config/git-ident/projects.json" "$missing"
}

test_prune_confirmed() {
	case_dir=$tmpdir/prune-y
	make_config "$case_dir"
	key=$fingerprint_one
	missing=$case_dir/missing-repo
	make_key "$key"
	write_profile "$case_dir/config" alice 'Alice Kim' 'alice@example.com' "$key" alice
	write_project "$case_dir/config" "$missing" alice

	run_git_ident_stdin 'y
' "$case_dir/config" reapply --prune
	status=$?

	assert_status 'prune y exits 0' 0 "$status"
	assert_output_contains 'prune y removed' 'removed stale repositories: 1'
	assert_file_not_contains 'prune y removes stale entry' "$case_dir/config/git-ident/projects.json" "$missing"
}

test_prune_with_apply_error() {
	case_dir=$tmpdir/prune-error-stale
	make_config "$case_dir"
	key=$fingerprint_one
	repo_path=$case_dir/repo
	missing=$case_dir/missing-repo
	make_key "$key"
	make_repo "$repo_path"
	cat >"$case_dir/config/git-ident/projects.json" <<EOF
{"version":1,"projects":{"$repo_path":{"profile":"missing"},"$missing":{"profile":"missing"}}}
EOF

	run_git_ident_stdin 'yes
' "$case_dir/config" reapply --prune
	status=$?

	assert_status 'prune with apply error exits 1' 1 "$status"
	assert_output_contains 'prune with apply error removed stale' 'removed stale repositories: 1'
	assert_file_not_contains 'prune with apply error removes stale entry' "$case_dir/config/git-ident/projects.json" "$missing"
}

test_prune_no_stale() {
	case_dir=$tmpdir/no-stale-prune
	make_config "$case_dir"
	key=$fingerprint_one
	repo_path=$case_dir/repo
	make_key "$key"
	make_repo "$repo_path"
	write_profile "$case_dir/config" alice 'Alice Kim' 'alice@example.com' "$key" alice
	write_project "$case_dir/config" "$repo_path" alice

	run_git_ident "$case_dir/config" reapply --prune
	status=$?

	assert_status 'no stale prune exits 0' 0 "$status"
	assert_output_contains 'no stale prune output' 'no stale repositories'
}

test_prune_stale_malformed_entry() {
	case_dir=$tmpdir/stale-entry-string
	make_config "$case_dir"
	missing=$case_dir/missing-repo
	printf '{"version":1,"projects":{"%s":"alice"}}\n' "$missing" >"$case_dir/config/git-ident/projects.json"

	run_git_ident_stdin 'y
' "$case_dir/config" reapply --prune
	status=$?

	assert_status 'stale malformed entry prune exits 1' 1 "$status"
	assert_output_contains 'stale malformed entry pruned' 'removed stale repositories: 1'
}

test_prune_stale_missing_profile() {
	case_dir=$tmpdir/stale-missing-profile
	make_config "$case_dir"
	missing=$case_dir/missing-repo
	printf '{"version":1,"projects":{"%s":{"profile":"missing"}}}\n' "$missing" >"$case_dir/config/git-ident/projects.json"

	run_git_ident_stdin 'yes
' "$case_dir/config" reapply --prune
	status=$?

	assert_status 'stale missing profile prune exits 1' 1 "$status"
	assert_output_contains 'stale missing profile pruned' 'removed stale repositories: 1'
}

test_cli_options() {
	case_dir=$tmpdir/cli
	make_config "$case_dir"

	run_git_ident "$case_dir/config" reapply --help
	status=$?
	assert_status 'reapply help exits 0' 0 "$status"
	assert_output_contains 'reapply help usage' 'usage: git ident reapply [--prune]'

	run_git_ident "$case_dir/config" reapply --wat
	status=$?
	assert_status 'reapply unknown option exits 1' 1 "$status"

	run_git_ident "$case_dir/config" reapply extra
	status=$?
	assert_status 'reapply extra arg exits 1' 1 "$status"

	run_git_ident "$case_dir/config" prune
	status=$?
	assert_status 'prune command removed exits 1' 1 "$status"
	assert_output_contains 'prune command removed unknown' 'unknown command: prune'
}

test_no_projects
test_empty_projects
test_malformed_projects
test_top_level_non_object
test_projects_non_object_with_prune
test_unsupported_version
test_valid_project_reapply
test_stale_missing
test_stale_not_repo
test_stale_root_mismatch
test_check_stale_warning
test_check_does_not_read_agent
test_edit_reapply_messages
test_entry_string
test_relative_key
test_empty_profile
test_invalid_profile_name
test_missing_profile
test_malformed_profile
test_profile_non_object
test_profile_missing_field
test_bad_signing_key
test_bad_auth_provider
test_bad_auth_host
test_continue_after_error
test_auth_mismatch
test_prune_cancelled_by_no
test_prune_cancelled_by_eof
test_prune_confirmed
test_prune_with_apply_error
test_prune_no_stale
test_prune_stale_malformed_entry
test_prune_stale_missing_profile
test_cli_options

printf 'summary: %s passed, %s failed\n' "$pass_count" "$fail_count"

[ "$fail_count" -eq 0 ]
