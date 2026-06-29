#!/bin/sh
# shellcheck disable=SC2016

git_ident_auth_context() {
	auth_host=$1

	printf 'https://%s' "$auth_host"
}

git_ident_auth_username_key() {
	auth_context=$1

	printf 'credential.%s.username' "$auth_context"
}

git_ident_auth_helper_key() {
	auth_context=$1

	printf 'credential.%s.helper' "$auth_context"
}

git_ident_auth_applied_json_from_plan() {
	auth_plan=$1

	auth_enabled=$(printf '%s\n' "$auth_plan" | git_ident_jq -r 'if .enabled == true then "yes" else "no" end')
	if [ "$auth_enabled" != yes ]; then
		git_ident_jq -cn 'null'
		return 0
	fi

	printf '%s\n' "$auth_plan" |
		git_ident_jq -c '{provider, host, user, context}'
}

git_ident_auth_backup_json_from_plan() {
	auth_plan=$1

	auth_enabled=$(printf '%s\n' "$auth_plan" | git_ident_jq -r 'if .enabled == true then "yes" else "no" end')
	if [ "$auth_enabled" != yes ]; then
		git_ident_jq -cn 'null'
		return 0
	fi

	auth_context=$(printf '%s\n' "$auth_plan" | git_ident_jq -r '.context')
	auth_username_key=$(git_ident_auth_username_key "$auth_context")
	auth_helper_key=$(git_ident_auth_helper_key "$auth_context")
	auth_username_backup=$(git_ident_git_config_backup_values_json "$auth_username_key")
	auth_helper_backup=$(git_ident_git_config_backup_values_json "$auth_helper_key")

	git_ident_jq -cn \
		--arg context "$auth_context" \
		--arg username_key "$auth_username_key" \
		--arg helper_key "$auth_helper_key" \
		--argjson username_backup "$auth_username_backup" \
		--argjson helper_backup "$auth_helper_backup" \
		'{
			context: $context,
			backup: {
				($username_key): $username_backup,
				($helper_key): $helper_backup
			}
		}'
}

git_ident_auth_apply() {
	auth_plan=$1

	auth_enabled=$(printf '%s\n' "$auth_plan" | git_ident_jq -r 'if .enabled == true then "yes" else "no" end')
	if [ "$auth_enabled" != yes ]; then
		return 0
	fi

	auth_context=$(printf '%s\n' "$auth_plan" | git_ident_jq -r '.context')
	auth_user=$(printf '%s\n' "$auth_plan" | git_ident_jq -r '.user')
	auth_username_key=$(git_ident_auth_username_key "$auth_context")
	auth_helper_key=$(git_ident_auth_helper_key "$auth_context")

	git_ident_git_config_unset_all_local "$auth_username_key" &&
		git_ident_git_config_unset_all_local "$auth_helper_key" &&
		git config --local --add "$auth_username_key" "$auth_user" &&
		git config --local --add "$auth_helper_key" '' &&
		git config --local --add "$auth_helper_key" '!git-ident credential-helper'
}

git_ident_auth_restore_context() {
	project_root=$1
	projects_path=$2
	auth_context=$3

	if [ -z "$auth_context" ]; then
		return 0
	fi

	auth_username_key=$(git_ident_auth_username_key "$auth_context")
	auth_helper_key=$(git_ident_auth_helper_key "$auth_context")

	auth_username_backup=$(git_ident_jq -c \
		--arg root "$project_root" \
		--arg context "$auth_context" \
		--arg key "$auth_username_key" \
		'.projects[$root].gitConfigBackup.auth[$context][$key] // {present: false, values: []}' \
		"$projects_path")
	auth_helper_backup=$(git_ident_jq -c \
		--arg root "$project_root" \
		--arg context "$auth_context" \
		--arg key "$auth_helper_key" \
		'.projects[$root].gitConfigBackup.auth[$context][$key] // {present: false, values: []}' \
		"$projects_path")

	git_ident_git_config_restore_values "$auth_username_backup" "$auth_username_key"
	git_ident_git_config_restore_values "$auth_helper_backup" "$auth_helper_key"
}

git_ident_auth_restore() {
	project_root=$1
	projects_path=$2

	auth_context=$(git_ident_projects_applied_auth_context "$project_root" "$projects_path")
	git_ident_auth_restore_context "$project_root" "$projects_path" "$auth_context"
}
