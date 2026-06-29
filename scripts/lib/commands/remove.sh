#!/bin/sh

git_ident_remove() {
	profile=$1
	force_remove=$2
	profile_path=$(git_ident_profile_path "$profile")

	git_ident_validate_profile_name "$profile"

	if [ ! -e "$profile_path" ]; then
		printf '%s\n' "error: profile does not exist: $profile" >&2
		exit 1
	fi

	if ! project_roots=$(git_ident_projects_roots_for_profile "$profile"); then
		return 1
	fi
	if [ -n "$project_roots" ] && [ "$force_remove" != true ]; then
		printf '%s\n' "error: profile is used by tracked repositories: $profile" >&2
		printf '%s\n' "$project_roots" | while IFS= read -r project_root; do
			printf '  %s\n' "$project_root" >&2
		done
		printf '%s\n' 'hint: use --force to remove the profile file anyway' >&2
		return 1
	fi

	rm -- "$profile_path"

	printf '%s\n' "removed profile: $profile"
}
