#!/bin/sh
set -u

repo_dir=$(
	CDPATH=
	cd -- "$(dirname -- "$0")/../.." && pwd
)

tmpdir=$(mktemp -d "${TMPDIR:-/tmp}/git-ident-add-edit-test.XXXXXX")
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

run_git_ident_stdin() {
	input=$1
	config_home=$2
	shift 2

	printf '%s\n' "$input" | PATH=$repo_dir/bin:$PATH XDG_CONFIG_HOME=$config_home git ident "$@" >"$last_out" 2>"$last_err"
}

make_config() {
	case_dir=$1

	must mkdir -p "$case_dir/config"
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
	shift

	must mkdir -p "$fake_bin"
	cat >"$fake_bin/ssh-add" <<EOF || exit 1
#!/bin/sh
if [ "\${1:-}" = -L ]; then
EOF
	for public_key_path; do
		printf '\tcat %s\n' "$public_key_path" >>"$fake_bin/ssh-add" || exit 1
	done
	cat >>"$fake_bin/ssh-add" <<'EOF' || exit 1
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

	must mkdir -p "$config_home/git-ident/profiles"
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

assert_git_config() {
	name=$1
	repo_path=$2
	config_key=$3
	expected=$4

	actual=$(git -C "$repo_path" config --local --get "$config_key" || true)
	if [ "$actual" = "$expected" ]; then
		report_pass "$name"
	else
		report_fail "$name (expected $config_key=$expected, got $actual)"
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

test_add_happy_path() {
	case_dir=$tmpdir/add-happy
	make_config "$case_dir"
	key=$fingerprint_one
	input=$(printf '%s\n%s\n%s\n%s\n' 'Alice Kim' 'alice@example.com' "$key" alice)

	run_git_ident_stdin "$input" "$case_dir/config" add alice
	status=$?

	assert_status 'add exits 0' 0 "$status"
	assert_output_contains 'add output' 'created profile: alice'
	assert_file_contains 'add writes profile name' "$case_dir/config/git-ident/profiles/alice.json" '"name": "Alice Kim"'
	assert_file_contains 'add writes profile email' "$case_dir/config/git-ident/profiles/alice.json" '"email": "alice@example.com"'
	assert_file_contains 'add writes signing key' "$case_dir/config/git-ident/profiles/alice.json" "\"signingKey\": \"$key\""
	assert_file_contains 'add writes auth user' "$case_dir/config/git-ident/profiles/alice.json" '"user": "alice"'
}

test_add_errors() {
	case_dir=$tmpdir/add-errors
	make_config "$case_dir"
	key=$fingerprint_one
	write_profile "$case_dir/config" alice 'Alice Kim' 'alice@example.com' "$key" alice
	input=$(printf '%s\n%s\n%s\n%s\n' 'Alice Kim' 'alice@example.com' "$key" alice)

	run_git_ident_stdin "$input" "$case_dir/config" add alice
	status=$?

	assert_status 'add duplicate exits 1' 1 "$status"
	assert_output_contains 'add duplicate error' 'error: profile already exists: alice'
	assert_file_contains 'add duplicate keeps original profile' "$case_dir/config/git-ident/profiles/alice.json" '"email":"alice@example.com"'

	bad_key_input=$(printf '%s\n%s\n%s\n%s\n' 'Bob Lee' 'bob@example.com' 'relative.pub' bob)
	run_git_ident_stdin "$bad_key_input" "$case_dir/config" add bob
	status=$?

	assert_status 'add bad signing exits 1' 1 "$status"
	assert_output_contains 'add bad signing error' 'error: signing key fingerprint must use SHA256:<fingerprint>'
	assert_file_absent 'add bad signing does not write profile' "$case_dir/config/git-ident/profiles/bob.json"

	md5_key_input=$(printf '%s\n%s\n%s\n%s\n' 'Bob Lee' 'bob@example.com' 'MD5:aa:bb:cc' bob)
	run_git_ident_stdin "$md5_key_input" "$case_dir/config" add bob
	status=$?

	assert_status 'add md5 signing exits 1' 1 "$status"
	assert_output_contains 'add md5 signing error' 'error: signing key fingerprint must use SHA256:<fingerprint>'
	assert_file_absent 'add md5 signing does not write profile' "$case_dir/config/git-ident/profiles/bob.json"

	bad_auth_input=$(printf '%s\n%s\n%s\n%s\n' 'Carol Park' 'carol@example.com' "$key" 'bad user')
	run_git_ident_stdin "$bad_auth_input" "$case_dir/config" add carol
	status=$?

	assert_status 'add bad auth exits 1' 1 "$status"
	assert_output_contains 'add bad auth error' 'error: GitHub auth user must not contain whitespace'
	assert_file_absent 'add bad auth does not write profile' "$case_dir/config/git-ident/profiles/carol.json"
}

test_add_help_and_options() {
	case_dir=$tmpdir/add-options
	make_config "$case_dir"

	run_git_ident "$case_dir/config" add --help
	status=$?

	assert_status 'add help exits 0' 0 "$status"
	assert_output_contains 'add help usage' 'usage: git ident add <profile>'

	run_git_ident "$case_dir/config" add --bad
	status=$?

	assert_status 'add unknown option exits 1' 1 "$status"
	assert_output_contains 'add unknown option error' 'error: unknown option: --bad'
	assert_output_contains 'add unknown option usage' 'usage: git ident add <profile>'
}

test_edit_happy_path_reapplies_tracked_repository() {
	case_dir=$tmpdir/edit-happy
	make_config "$case_dir"
	fake_bin=$case_dir/fake-bin
	key_path1=$case_dir/signing/id_ed25519_one
	key_path2=$case_dir/signing/id_ed25519_two
	make_signing_key "$key_path1"
	make_signing_key "$key_path2"
	make_fake_ssh_add "$fake_bin" "$key_path1.pub" "$key_path2.pub"
	key1=$(signing_fingerprint "$key_path1.pub")
	key2=$(signing_fingerprint "$key_path2.pub")
	public_key2=$(sed -n '1p' "$key_path2.pub")
	repo_path=$case_dir/repo
	make_repo "$repo_path"
	write_profile "$case_dir/config" alice 'Alice Kim' 'alice@example.com' "$key1" alice

	(
		CDPATH=
		cd -- "$repo_path" || exit
		PATH=$fake_bin:$PATH run_git_ident "$case_dir/config" use alice
	)
	status=$?

	assert_status 'edit setup use exits 0' 0 "$status"

	input=$(printf '%s\n%s\n%s\n%s\n' 'Alice Updated' 'alice.updated@example.com' "$key2" alice2)
	PATH=$fake_bin:$PATH run_git_ident_stdin "$input" "$case_dir/config" edit alice
	status=$?

	assert_status 'edit exits 0' 0 "$status"
	assert_output_contains 'edit updates profile file message' 'updated profile file: alice'
	assert_output_contains 'edit reapply message' 'reapplying profile to tracked repositories: alice'
	assert_output_contains 'edit applied repository message' "applied profile: $repo_path"
	assert_output_contains 'edit final message' 'updated profile: alice'
	assert_file_contains 'edit writes updated name' "$case_dir/config/git-ident/profiles/alice.json" '"name": "Alice Updated"'
	assert_file_contains 'edit writes updated email' "$case_dir/config/git-ident/profiles/alice.json" '"email": "alice.updated@example.com"'
	assert_file_contains 'edit writes updated key' "$case_dir/config/git-ident/profiles/alice.json" "\"signingKey\": \"$key2\""
	assert_file_contains 'edit writes updated auth user' "$case_dir/config/git-ident/profiles/alice.json" '"user": "alice2"'
	assert_git_config 'edit reapplies user.name' "$repo_path" user.name 'Alice Updated'
	assert_git_config 'edit reapplies user.email' "$repo_path" user.email 'alice.updated@example.com'
	assert_git_config 'edit reapplies signing key literal' "$repo_path" user.signingKey "key::$public_key2"
	assert_git_config_absent 'edit leaves default key command untouched' "$repo_path" gpg.ssh.defaultKeyCommand
}

test_edit_validation_failure_keeps_existing_state() {
	case_dir=$tmpdir/edit-validation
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

	(
		CDPATH=
		cd -- "$repo_path" || exit
		PATH=$fake_bin:$PATH run_git_ident "$case_dir/config" use alice
	)
	status=$?

	assert_status 'edit validation setup use exits 0' 0 "$status"

	input=$(printf '%s\n%s\n%s\n%s\n' 'Broken Name' 'broken@example.com' "$key" 'bad user')
	run_git_ident_stdin "$input" "$case_dir/config" edit alice
	status=$?

	assert_status 'edit bad auth exits 1' 1 "$status"
	assert_output_contains 'edit bad auth error' 'error: GitHub auth user must not contain whitespace'
	assert_file_contains 'edit bad auth keeps profile name' "$case_dir/config/git-ident/profiles/alice.json" '"name":"Alice Kim"'
	assert_file_contains 'edit bad auth keeps profile email' "$case_dir/config/git-ident/profiles/alice.json" '"email":"alice@example.com"'
	assert_file_contains 'edit bad auth keeps auth user' "$case_dir/config/git-ident/profiles/alice.json" '"user":"alice"'
	assert_file_not_contains 'edit bad auth does not write failed name' "$case_dir/config/git-ident/profiles/alice.json" 'Broken Name'
	assert_git_config 'edit bad auth keeps repository user.name' "$repo_path" user.name 'Alice Kim'
	assert_git_config 'edit bad auth keeps repository user.email' "$repo_path" user.email 'alice@example.com'
	assert_git_config 'edit bad auth keeps repository signing key literal' "$repo_path" user.signingKey "key::$public_key"
}

test_add_happy_path
test_add_errors
test_add_help_and_options
test_edit_happy_path_reapplies_tracked_repository
test_edit_validation_failure_keeps_existing_state

printf 'summary: %s passed, %s failed\n' "$pass_count" "$fail_count"

[ "$fail_count" -eq 0 ]
