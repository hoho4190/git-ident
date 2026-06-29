#!/bin/sh
# shellcheck disable=SC2016

git_ident_commit_metadata_backup_exists() {
	project_root=$1
	projects_path=$2

	git_ident_git_config_backup_exists "$project_root" "$projects_path" commitMetadata
}

git_ident_commit_metadata_backup_json() {
	user_name_backup=$(git_ident_git_config_backup_value_json user.name)
	user_email_backup=$(git_ident_git_config_backup_value_json user.email)
	user_use_config_only_backup=$(git_ident_git_config_backup_value_json user.useConfigOnly)

	git_ident_jq -cn \
		--argjson user_name "$user_name_backup" \
		--argjson user_email "$user_email_backup" \
		--argjson user_use_config_only "$user_use_config_only_backup" \
		'{
			"user.name": $user_name,
			"user.email": $user_email,
			"user.useConfigOnly": $user_use_config_only
		}'
}

git_ident_commit_metadata_apply() {
	profile_path=$1

	profile_name=$(git_ident_jq -r '.name' "$profile_path")
	profile_email=$(git_ident_jq -r '.email' "$profile_path")

	git_ident_git_config_set_local user.name "$profile_name" &&
		git_ident_git_config_set_local user.email "$profile_email" &&
		git_ident_git_config_set_local user.useConfigOnly true
}

git_ident_commit_metadata_restore() {
	project_root=$1
	projects_path=$2

	if ! git_ident_commit_metadata_backup_exists "$project_root" "$projects_path"; then
		return 0
	fi

	git_ident_commit_metadata_restore_key "$project_root" "$projects_path" user.name
	git_ident_commit_metadata_restore_key "$project_root" "$projects_path" user.email
	git_ident_commit_metadata_restore_key "$project_root" "$projects_path" user.useConfigOnly
}

git_ident_commit_metadata_restore_key() {
	project_root=$1
	projects_path=$2
	config_key=$3

	git_ident_git_config_restore_key "$project_root" "$projects_path" commitMetadata "$config_key"
}
