#!/bin/sh

git_ident_unset() {
	project_root=$(git_ident_project_root)
	projects_path=$(git_ident_projects_path)

	if [ ! -e "$projects_path" ]; then
		printf '%s\n' 'no profile configured for this repository'
		return 0
	fi

	if ! git_ident_projects_has_project "$project_root"; then
		printf '%s\n' 'no profile configured for this repository'
		return 0
	fi

	git_ident_commit_metadata_restore "$project_root" "$projects_path"
	git_ident_signing_restore "$project_root" "$projects_path"
	git_ident_auth_restore "$project_root" "$projects_path"

	git_ident_projects_remove_project "$project_root"

	printf '%s\n' 'unset profile for this repository'
}
