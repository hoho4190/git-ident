#!/bin/sh
set -u

repo_dir=$(
	CDPATH=
	cd -- "$(dirname -- "$0")/../.." && pwd
)

tmpdir=$(mktemp -d "${TMPDIR:-/tmp}/git-ident-install-test.XXXXXX")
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

run_install() {
	bindir=$1
	mandir=$2

	BINDIR=$bindir MANDIR=$mandir "$repo_dir/scripts/install" >"$last_out" 2>"$last_err"
}

run_uninstall() {
	bindir=$1
	mandir=$2
	config_home=$3

	BINDIR=$bindir MANDIR=$mandir XDG_CONFIG_HOME=$config_home "$repo_dir/scripts/uninstall" >"$last_out" 2>"$last_err"
}

make_repo() {
	repo_path=$1

	must mkdir -p "$repo_path"
	must git -C "$repo_path" init -q
}

write_project_with_backup() {
	config_home=$1
	repo_path=$2

	must mkdir -p "$config_home/git-ident"
	cat >"$config_home/git-ident/projects.json" <<EOF || exit 1
{"version":1,"projects":{"$repo_path":{"profile":"alice","gitConfigBackup":{"commitMetadata":{"user.name":{"present":true,"value":"Original Name"},"user.email":{"present":true,"value":"original@example.com"},"user.useConfigOnly":{"present":false}},"signing":{"gpg.format":{"present":false},"user.signingKey":{"present":false},"commit.gpgSign":{"present":false},"tag.gpgSign":{"present":false}}}}}}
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

assert_path_is_symlink_to() {
	name=$1
	link_path=$2
	target_path=$3

	if [ -L "$link_path" ] && [ "$(readlink "$link_path")" = "$target_path" ]; then
		report_pass "$name"
	else
		report_fail "$name (bad symlink: $link_path)"
	fi
}

assert_path_absent() {
	name=$1
	path=$2

	if [ ! -e "$path" ] && [ ! -L "$path" ]; then
		report_pass "$name"
	else
		report_fail "$name (unexpected path: $path)"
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

test_install_and_uninstall_restore_backup() {
	case_dir=$tmpdir/install-uninstall
	bindir=$case_dir/bin
	mandir=$case_dir/share/man
	config_home=$case_dir/config
	repo_path=$case_dir/repo
	make_repo "$repo_path"
	write_project_with_backup "$config_home" "$repo_path"
	git -C "$repo_path" config --local user.name 'Alice Kim'
	git -C "$repo_path" config --local user.email 'alice@example.com'
	git -C "$repo_path" config --local user.useConfigOnly true

	run_install "$bindir" "$mandir"
	status=$?

	assert_status 'install exits 0' 0 "$status"
	assert_output_contains 'install output executable' "installed: $bindir/git-ident"
	assert_output_contains 'install output manual' "manual: $mandir/man1/git-ident.1"
	assert_path_is_symlink_to 'install executable symlink' "$bindir/git-ident" "$repo_dir/bin/git-ident"
	assert_path_is_symlink_to 'install manual symlink' "$mandir/man1/git-ident.1" "$repo_dir/share/man/man1/git-ident.1"

	run_uninstall "$bindir" "$mandir" "$config_home"
	status=$?

	assert_status 'uninstall exits 0' 0 "$status"
	assert_output_contains 'uninstall restores repository' "restored: $repo_path"
	assert_output_contains 'uninstall success output' 'Uninstalled git-ident successfully.'
	assert_path_absent 'uninstall removes executable symlink' "$bindir/git-ident"
	assert_path_absent 'uninstall removes manual symlink' "$mandir/man1/git-ident.1"
	assert_path_absent 'uninstall removes config dir' "$config_home/git-ident"
	assert_git_config 'uninstall restores user.name' "$repo_path" user.name 'Original Name'
	assert_git_config 'uninstall restores user.email' "$repo_path" user.email 'original@example.com'
	assert_git_config_absent 'uninstall removes useConfigOnly' "$repo_path" user.useConfigOnly
}

test_install_refuses_foreign_symlink() {
	case_dir=$tmpdir/install-foreign
	bindir=$case_dir/bin
	mandir=$case_dir/share/man
	must mkdir -p "$bindir" "$mandir/man1"
	must touch "$case_dir/other"
	must ln -s "$case_dir/other" "$bindir/git-ident"

	run_install "$bindir" "$mandir"
	status=$?

	assert_status 'install foreign symlink exits 1' 1 "$status"
	assert_output_contains 'install foreign symlink error' "error: $bindir/git-ident already points to $case_dir/other"
	assert_path_is_symlink_to 'install foreign symlink kept' "$bindir/git-ident" "$case_dir/other"
}

test_uninstall_refuses_foreign_symlink() {
	case_dir=$tmpdir/uninstall-foreign
	bindir=$case_dir/bin
	mandir=$case_dir/share/man
	config_home=$case_dir/config
	must mkdir -p "$bindir" "$mandir/man1"
	must touch "$case_dir/other"
	must ln -s "$case_dir/other" "$bindir/git-ident"

	run_uninstall "$bindir" "$mandir" "$config_home"
	status=$?

	assert_status 'uninstall foreign symlink exits 1' 1 "$status"
	assert_output_contains 'uninstall foreign symlink error' "error: refusing to remove $bindir/git-ident; it points to $case_dir/other"
	assert_path_is_symlink_to 'uninstall foreign symlink kept' "$bindir/git-ident" "$case_dir/other"
}

test_install_and_uninstall_restore_backup
test_install_refuses_foreign_symlink
test_uninstall_refuses_foreign_symlink

printf 'summary: %s passed, %s failed\n' "$pass_count" "$fail_count"

[ "$fail_count" -eq 0 ]
