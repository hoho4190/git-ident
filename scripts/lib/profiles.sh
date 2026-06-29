#!/bin/sh

git_ident_validate_profile_name() {
	profile=$1

	if profile_name_error=$(git_ident_profile_name_error "$profile"); then
		printf 'error: %s\n' "$profile_name_error" >&2
		exit 1
	fi
}

git_ident_profile_name_error() {
	profile=$1

	case "$profile" in
	'')
		printf '%s\n' 'profile name must not be empty'
		return 0
		;;
	-*)
		printf '%s\n' 'profile name must not start with -'
		return 0
		;;
	*[[:space:]]*)
		printf '%s\n' 'profile name must not contain whitespace'
		return 0
		;;
	*/*)
		printf '%s\n' 'profile name must not contain /'
		return 0
		;;
	. | ..)
		printf '%s\n' 'profile name must not be . or ..'
		return 0
		;;
	esac

	return 1
}

git_ident_require_profile() {
	profile=$1
	profile_path=$2

	if [ ! -e "$profile_path" ]; then
		printf '%s\n' "error: profile does not exist: $profile" >&2
		exit 1
	fi
}
