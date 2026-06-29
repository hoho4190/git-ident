#!/bin/sh

git_ident_apply_profile_to_current_project() {
	profile=$1
	profile_path=$2

	project_root=$(git_ident_project_root)
	projects_path=$(git_ident_projects_path)
	project_already_configured=false
	if git_ident_projects_has_project "$project_root"; then
		project_already_configured=true
	fi

	if ! auth_plan=$(git_ident_auth_preflight_json "$profile" "$profile_path"); then
		return 1
	fi
	if ! auth_applied=$(git_ident_auth_applied_json_from_plan "$auth_plan"); then
		return 1
	fi
	new_auth_context=$(printf '%s\n' "$auth_applied" | git_ident_jq -r '.context // empty')
	previous_auth_context=$(git_ident_projects_applied_auth_context "$project_root" "$projects_path")

	if [ -n "$previous_auth_context" ] && [ "$previous_auth_context" != "$new_auth_context" ]; then
		if ! git_ident_auth_restore_context "$project_root" "$projects_path" "$previous_auth_context"; then
			return 1
		fi
	fi

	if ! commit_metadata_backup=$(git_ident_commit_metadata_backup_json); then
		return 1
	fi
	if ! signing_backup=$(git_ident_signing_backup_json); then
		return 1
	fi
	if ! auth_backup=$(git_ident_auth_backup_json_from_plan "$auth_plan"); then
		return 1
	fi

	if ! git_ident_projects_set_profile "$project_root" "$profile" "$commit_metadata_backup" "$signing_backup" "$auth_backup" "$auth_applied"; then
		return 1
	fi
	if ! {
		git_ident_commit_metadata_apply "$profile_path" &&
			git_ident_signing_apply "$profile_path" &&
			git_ident_auth_apply "$auth_plan"
	}; then
		git_ident_commit_metadata_restore "$project_root" "$projects_path"
		git_ident_signing_restore "$project_root" "$projects_path"
		git_ident_auth_restore "$project_root" "$projects_path"
		if [ "$project_already_configured" != true ]; then
			git_ident_projects_remove_project "$project_root"
		fi
		return 1
	fi
}
