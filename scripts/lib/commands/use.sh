#!/bin/sh

git_ident_use() {
	profile=$1
	profile_path=$(git_ident_profile_path "$profile")

	git_ident_validate_profile_name "$profile"

	if [ ! -e "$profile_path" ]; then
		printf '%s\n' "error: profile does not exist: $profile" >&2
		exit 1
	fi

	git_ident_apply_profile_to_current_project "$profile" "$profile_path"

	printf '%s\n' "using profile: $profile"
	if git_ident_use_has_ssh_only_remotes; then
		printf '%s\n' 'note: SSH remote authentication is handled by your SSH setup' >&2
	fi
}

git_ident_use_has_ssh_only_remotes() {
	remote_urls=$(git_ident_auth_origin_urls)
	has_remote=false

	if [ -z "$remote_urls" ]; then
		return 1
	fi

	while IFS= read -r remote_url; do
		[ -n "$remote_url" ] || continue
		has_remote=true

		case "$remote_url" in
		ssh://* | git@*:*) ;;
		*)
			return 1
			;;
		esac
	done <<EOF
$remote_urls
EOF

	[ "$has_remote" = true ]
}
