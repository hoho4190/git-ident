#!/bin/sh

git_ident_auth_provider=gh
git_ident_auth_host=github.com

git_ident_validate_auth_user() {
	auth_user=$1

	if auth_user_error=$(git_ident_auth_user_error "$auth_user"); then
		printf 'error: %s\n' "$auth_user_error" >&2
		exit 1
	fi
}

git_ident_auth_user_error() {
	auth_user=$1

	case "$auth_user" in
	'')
		printf '%s\n' 'GitHub auth user is required'
		return 0
		;;
	*[[:space:]]*)
		printf '%s\n' 'GitHub auth user must not contain whitespace'
		return 0
		;;
	esac

	return 1
}

git_ident_profile_auth_user() {
	profile_path=$1

	git_ident_jq -r '.auth.user // empty' "$profile_path"
}

git_ident_require_profile_auth() {
	profile=$1
	profile_path=$2

	auth_provider=$(git_ident_jq -r '.auth.provider // empty' "$profile_path")
	auth_host=$(git_ident_jq -r '.auth.host // empty' "$profile_path")
	auth_user=$(git_ident_profile_auth_user "$profile_path")

	if [ -z "$auth_user" ]; then
		printf '%s\n' "error: profile is missing GitHub auth user: $profile" >&2
		printf '%s\n' "hint: run git ident edit $profile" >&2
		return 1
	fi

	case "$auth_user" in
	*[[:space:]]*)
		printf '%s\n' 'error: GitHub auth user must not contain whitespace' >&2
		return 1
		;;
	esac

	if [ "$auth_provider" != "$git_ident_auth_provider" ]; then
		printf '%s\n' "error: unsupported auth provider for profile $profile: $auth_provider" >&2
		return 1
	fi

	if [ "$auth_host" != "$git_ident_auth_host" ]; then
		printf '%s\n' "error: unsupported auth host for profile $profile: $auth_host" >&2
		return 1
	fi
}

git_ident_auth_parse_https_url() {
	remote_url=$1

	case "$remote_url" in
	https://*) ;;
	*)
		git_ident_auth_parsed_https=false
		git_ident_auth_parsed_host=
		git_ident_auth_parsed_user=
		return 0
		;;
	esac

	remote_authority=${remote_url#https://}
	remote_authority=${remote_authority%%/*}
	remote_userinfo=
	remote_hostport=$remote_authority

	case "$remote_authority" in
	*@*)
		remote_userinfo=${remote_authority%@*}
		remote_hostport=${remote_authority#*@}
		;;
	esac

	remote_user=${remote_userinfo%%:*}
	remote_host=${remote_hostport%%:*}

	git_ident_auth_parsed_https=true
	git_ident_auth_parsed_host=$remote_host
	git_ident_auth_parsed_user=$remote_user
}

git_ident_auth_origin_urls() {
	git_ident_git_config_get_local remote.origin.url || true
	git config --local --get-all remote.origin.pushurl 2>/dev/null || true
}

git_ident_auth_preflight_json() {
	profile=$1
	profile_path=$2

	if ! git_ident_require_profile_auth "$profile" "$profile_path"; then
		return 1
	fi

	auth_host=$(git_ident_jq -r '.auth.host' "$profile_path")
	auth_user=$(git_ident_jq -r '.auth.user' "$profile_path")
	auth_context=$(git_ident_auth_context "$auth_host")
	auth_matches=false

	origin_urls=$(git_ident_auth_origin_urls)

	if [ -n "$origin_urls" ]; then
		while IFS= read -r remote_url; do
			[ -n "$remote_url" ] || continue
			git_ident_auth_parse_https_url "$remote_url"

			if [ "$git_ident_auth_parsed_https" != true ]; then
				continue
			fi

			if [ "$git_ident_auth_parsed_host" != "$auth_host" ]; then
				continue
			fi

			if [ -n "$git_ident_auth_parsed_user" ] && [ "$git_ident_auth_parsed_user" != "$auth_user" ]; then
				printf '%s\n' "error: HTTPS origin uses a different GitHub user: $git_ident_auth_parsed_user" >&2
				printf '%s\n' "hint: remove the username from the remote URL or use GitHub auth user: $git_ident_auth_parsed_user" >&2
				return 1
			fi

			auth_matches=true
		done <<EOF
$origin_urls
EOF
	fi

	if [ "$auth_matches" = true ]; then
		if ! gh auth token --hostname "$auth_host" --user "$auth_user" >/dev/null 2>&1; then
			printf '%s\n' "error: GitHub account is not authenticated with gh: $auth_host/$auth_user" >&2
			printf '%s\n' "hint: run gh auth login --hostname $auth_host, then authenticate as $auth_user" >&2
			return 1
		fi
	fi

	git_ident_jq -cn \
		--argjson enabled "$auth_matches" \
		--arg provider "$git_ident_auth_provider" \
		--arg host "$auth_host" \
		--arg user "$auth_user" \
		--arg context "$auth_context" \
		"{enabled: \$enabled, provider: \$provider, host: \$host, user: \$user, context: \$context}"
}

git_ident_auth_helper_project_root() {
	project_root=$(git rev-parse --show-toplevel 2>/dev/null) || return 1

	(
		CDPATH=
		cd -- "$project_root" && pwd -P
	)
}

git_ident_auth_helper_get() {
	credential_protocol=
	credential_host=
	credential_username=

	while IFS= read -r credential_line; do
		[ -n "$credential_line" ] || break
		case "$credential_line" in
		protocol=*) credential_protocol=${credential_line#protocol=} ;;
		host=*) credential_host=${credential_line#host=} ;;
		username=*) credential_username=${credential_line#username=} ;;
		esac
	done

	if [ "$credential_protocol" != https ] || [ "$credential_host" != "$git_ident_auth_host" ]; then
		return 0
	fi

	project_root=$(git_ident_auth_helper_project_root) || return 0
	profile=$(git_ident_current_profile "$project_root")
	if [ -z "$profile" ]; then
		return 0
	fi

	profile_path=$(git_ident_profile_path "$profile")
	if [ ! -e "$profile_path" ]; then
		return 0
	fi

	auth_provider=$(git_ident_jq -r '.auth.provider // empty' "$profile_path")
	auth_host=$(git_ident_jq -r '.auth.host // empty' "$profile_path")
	auth_user=$(git_ident_jq -r '.auth.user // empty' "$profile_path")

	if [ "$auth_provider" != "$git_ident_auth_provider" ] || [ "$auth_host" != "$credential_host" ] || [ -z "$auth_user" ]; then
		return 0
	fi

	if [ -n "$credential_username" ] && [ "$credential_username" != "$auth_user" ]; then
		return 0
	fi

	if ! auth_token=$(gh auth token --hostname "$auth_host" --user "$auth_user"); then
		printf '%s\n' "error: failed to get GitHub auth token for $auth_host/$auth_user" >&2
		return 1
	fi

	printf 'username=%s\n' "$auth_user"
	printf 'password=%s\n' "$auth_token"
}
