#!/bin/sh
git_ident_check() {
	git_ident_check_errors=0
	git_ident_check_warnings=0
	git_ident_check_profile_names=
	git_ident_check_invalid_profiles=

	git_ident_check_profiles
	git_ident_check_projects

	if [ "$git_ident_check_errors" -eq 0 ] && [ "$git_ident_check_warnings" -eq 0 ]; then
		printf '%s\n' 'check passed'
	elif [ "$git_ident_check_errors" -eq 0 ]; then
		printf 'check passed with %s warning(s)\n' "$git_ident_check_warnings"
	else
		printf 'check found %s error(s), %s warning(s)\n' "$git_ident_check_errors" "$git_ident_check_warnings"
		return 1
	fi
}

git_ident_check_error() {
	printf 'error: %s\n' "$1"
	git_ident_check_errors=$((git_ident_check_errors + 1))
}

git_ident_check_warning() {
	printf 'warning: %s\n' "$1"
	git_ident_check_warnings=$((git_ident_check_warnings + 1))
}

git_ident_check_remember_profile() {
	profile=$1

	git_ident_check_profile_names=${git_ident_check_profile_names}${profile}'
'
}

git_ident_check_remember_invalid_profile() {
	profile=$1

	git_ident_check_invalid_profiles=${git_ident_check_invalid_profiles}${profile}'
'
}

git_ident_check_profile_seen() {
	profile=$1

	printf '%s' "$git_ident_check_profile_names" | grep -Fx -- "$profile" >/dev/null 2>&1
}

git_ident_check_profile_invalid() {
	profile=$1

	printf '%s' "$git_ident_check_invalid_profiles" | grep -Fx -- "$profile" >/dev/null 2>&1
}
