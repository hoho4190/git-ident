#!/bin/sh
# shellcheck disable=SC2016

git_ident_validate_signing_key_fingerprint() {
	signing_key_fingerprint=$1

	if signing_key_fingerprint_error=$(git_ident_signing_key_fingerprint_error "$signing_key_fingerprint"); then
		printf 'error: %s\n' "$signing_key_fingerprint_error" >&2
		exit 1
	fi
}

git_ident_signing_key_fingerprint_error() {
	signing_key_fingerprint=$1

	case "$signing_key_fingerprint" in
	SHA256:?*) ;;
	*)
		printf '%s\n' 'signing key fingerprint must use SHA256:<fingerprint>'
		return 0
		;;
	esac

	signing_key_fingerprint_body=${signing_key_fingerprint#SHA256:}
	case "$signing_key_fingerprint_body" in
	*[!A-Za-z0-9+/]*)
		printf '%s\n' 'signing key fingerprint must use SHA256:<fingerprint>'
		return 0
		;;
	esac

	return 1
}

git_ident_signing_backup_exists() {
	project_root=$1
	projects_path=$2

	git_ident_git_config_backup_exists "$project_root" "$projects_path" signing
}

git_ident_signing_backup_json() {
	gpg_format_backup=$(git_ident_git_config_backup_value_json gpg.format)
	user_signing_key_backup=$(git_ident_git_config_backup_value_json user.signingKey)
	commit_gpg_sign_backup=$(git_ident_git_config_backup_value_json commit.gpgSign)
	tag_gpg_sign_backup=$(git_ident_git_config_backup_value_json tag.gpgSign)

	git_ident_jq -cn \
		--argjson gpg_format "$gpg_format_backup" \
		--argjson user_signing_key "$user_signing_key_backup" \
		--argjson commit_gpg_sign "$commit_gpg_sign_backup" \
		--argjson tag_gpg_sign "$tag_gpg_sign_backup" \
		'{
			"gpg.format": $gpg_format,
			"user.signingKey": $user_signing_key,
			"commit.gpgSign": $commit_gpg_sign,
			"tag.gpgSign": $tag_gpg_sign
		}'
}

git_ident_signing_key_from_agent() {
	signing_key_fingerprint=$1

	if signing_key_error=$(git_ident_signing_key_fingerprint_error "$signing_key_fingerprint"); then
		printf 'error: %s\n' "$signing_key_error" >&2
		return 1
	fi

	if ! agent_keys=$(ssh-add -L 2>/dev/null); then
		printf '%s\n' 'error: SSH agent is not available or has no keys' >&2
		return 1
	fi

	if [ -z "$agent_keys" ]; then
		printf '%s\n' 'error: SSH agent is not available or has no keys' >&2
		return 1
	fi

	while IFS= read -r agent_key; do
		[ -n "$agent_key" ] || continue

		key_fingerprint=$(
			printf '%s\n' "$agent_key" |
				ssh-keygen -l -E sha256 -f - 2>/dev/null |
				awk '{print $2}'
		) || key_fingerprint=

		if [ "$key_fingerprint" = "$signing_key_fingerprint" ]; then
			printf 'key::%s\n' "$agent_key"
			return 0
		fi
	done <<EOF
$agent_keys
EOF

	printf '%s\n' "error: signing key fingerprint not found in SSH agent: $signing_key_fingerprint" >&2
	return 1
}

git_ident_signing_apply() {
	profile_path=$1

	signing_key=$(git_ident_jq -r '.signingKey' "$profile_path")

	if signing_key_error=$(git_ident_signing_key_fingerprint_error "$signing_key"); then
		printf 'error: %s\n' "$signing_key_error" >&2
		return 1
	fi

	signing_key_value=$(git_ident_signing_key_from_agent "$signing_key") || return 1

	git_ident_git_config_set_local gpg.format ssh &&
		git_ident_git_config_set_local user.signingKey "$signing_key_value" &&
		git_ident_git_config_set_local commit.gpgSign true &&
		git_ident_git_config_set_local tag.gpgSign true
}

git_ident_signing_restore() {
	project_root=$1
	projects_path=$2

	if ! git_ident_signing_backup_exists "$project_root" "$projects_path"; then
		return 0
	fi

	git_ident_signing_restore_key "$project_root" "$projects_path" gpg.format
	git_ident_signing_restore_key "$project_root" "$projects_path" user.signingKey
	git_ident_signing_restore_key "$project_root" "$projects_path" commit.gpgSign
	git_ident_signing_restore_key "$project_root" "$projects_path" tag.gpgSign
}

git_ident_signing_restore_key() {
	project_root=$1
	projects_path=$2
	config_key=$3

	git_ident_git_config_restore_key "$project_root" "$projects_path" signing "$config_key"
}
