#!/bin/sh

git_ident_credential_helper() {
	credential_operation=${1:-}

	case "$credential_operation" in
	get)
		git_ident_auth_helper_get
		;;
	store | erase | '')
		return 0
		;;
	*)
		return 0
		;;
	esac
}
