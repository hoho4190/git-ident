#!/bin/sh
# shellcheck disable=SC2154

git_ident_check_profiles() {
	if [ ! -e "$git_ident_profiles_dir" ]; then
		printf '%s\n' 'profiles: none'
		return 0
	fi

	if [ ! -d "$git_ident_profiles_dir" ]; then
		git_ident_check_error "profiles path is not a directory: $git_ident_profiles_dir"
		return 0
	fi

	checked_profiles=0
	for profile_path in "$git_ident_profiles_dir"/*.json "$git_ident_profiles_dir"/.[!.]*.json "$git_ident_profiles_dir"/..?*.json; do
		[ -e "$profile_path" ] || continue
		[ -f "$profile_path" ] || {
			git_ident_check_error "profile path is not a file: $profile_path"
			continue
		}

		profile_file=${profile_path##*/}
		profile=${profile_file%.json}
		checked_profiles=$((checked_profiles + 1))
		git_ident_check_remember_profile "$profile"
		git_ident_check_profile_file "$profile" "$profile_path"
	done

	if [ "$checked_profiles" -eq 0 ]; then
		printf '%s\n' 'profiles: none'
	else
		printf 'profiles: checked %s\n' "$checked_profiles"
	fi
}

git_ident_check_profile_file() {
	profile=$1
	profile_path=$2
	profile_valid=true

	if profile_name_error=$(git_ident_profile_name_error "$profile"); then
		git_ident_check_error "profile $profile_path: $profile_name_error"
		profile_valid=false
	fi

	if ! git_ident_jq -e 'type == "object"' "$profile_path" >/dev/null 2>&1; then
		git_ident_check_error "profile $profile: invalid JSON object"
		git_ident_check_remember_invalid_profile "$profile"
		return 0
	fi

	for field in $(git_ident_profile_required_string_fields); do
		if field_error=$(git_ident_profile_string_field_error "$profile_path" "$field"); then
			git_ident_check_error "profile $profile: $field_error"
			profile_valid=false
		fi
	done

	if [ "$profile_valid" = true ]; then
		value_errors=$(git_ident_profile_value_error_lines "$profile_path")
		if [ -n "$value_errors" ]; then
			while IFS= read -r value_error; do
				git_ident_check_error "profile $profile: $value_error"
			done <<EOF
$value_errors
EOF
			profile_valid=false
		fi
	fi

	if [ "$profile_valid" = true ]; then
		printf 'profile: %s (ok)\n' "$profile"
	else
		git_ident_check_remember_invalid_profile "$profile"
	fi
}
