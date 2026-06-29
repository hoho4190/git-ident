#!/bin/sh

git_ident_show() {
	profile=$1
	json_output=$2
	profile_path=$(git_ident_profile_path "$profile")

	git_ident_validate_profile_name "$profile"
	git_ident_require_profile "$profile" "$profile_path"

	if [ "$json_output" = true ]; then
		git_ident_profile_details_json "$profile" "$profile_path"
	else
		git_ident_profile_details_text "$profile" "$profile_path"
	fi
}
