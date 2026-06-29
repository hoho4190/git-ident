#!/bin/sh
# shellcheck disable=SC2016

git_ident_reapply() {
	reapply_prune=$1
	projects_path=$(git_ident_projects_path)
	git_ident_reapply_errors=0
	git_ident_reapply_stale_roots=
	git_ident_reapply_stale_count=0

	if [ ! -e "$projects_path" ]; then
		printf '%s\n' 'no repositories to reapply'
		if [ "$reapply_prune" = true ]; then
			printf '%s\n' 'no stale repositories'
		fi
		return 0
	fi

	git_ident_reapply_validate_projects_file "$projects_path" || return 1

	project_roots=$(git_ident_jq -r '(.projects // {}) | keys[]' "$projects_path") || {
		git_ident_reapply_error 'projects.json: failed to list projects'
		return 1
	}

	if [ -z "$project_roots" ]; then
		printf '%s\n' 'no repositories to reapply'
		if [ "$reapply_prune" = true ]; then
			printf '%s\n' 'no stale repositories'
		fi
		return 0
	fi

	while IFS= read -r project_root; do
		git_ident_reapply_project "$projects_path" "$project_root"
	done <<EOF
$project_roots
EOF

	if [ "$reapply_prune" = true ]; then
		git_ident_reapply_prune_stale_projects
	fi

	if [ "$git_ident_reapply_errors" -ne 0 ]; then
		return 1
	fi
}

git_ident_reapply_error() {
	printf 'error: %s\n' "$1" >&2
	git_ident_reapply_errors=$((git_ident_reapply_errors + 1))
}

git_ident_reapply_validate_projects_file() {
	projects_path=$1
	projects_valid=true

	if ! git_ident_jq -e 'type == "object"' "$projects_path" >/dev/null 2>&1; then
		git_ident_reapply_error "projects.json: invalid JSON object: $projects_path"
		return 1
	fi

	version_status=$(git_ident_jq -r 'if has("version") then if .version == 1 then "ok" else "bad" end else "ok" end' "$projects_path") || {
		git_ident_reapply_error 'projects.json: failed to read version'
		return 1
	}
	if [ "$version_status" != ok ]; then
		git_ident_reapply_error 'projects.json: unsupported version'
		projects_valid=false
	fi

	projects_type=$(git_ident_jq -r 'if has("projects") then .projects | type else "missing" end' "$projects_path") || {
		git_ident_reapply_error 'projects.json: failed to read projects'
		return 1
	}
	if [ "$projects_type" != object ] && [ "$projects_type" != missing ]; then
		git_ident_reapply_error 'projects.json: projects must be an object'
		projects_valid=false
	fi

	[ "$projects_valid" = true ]
}

git_ident_reapply_project() {
	projects_path=$1
	project_root=$2

	case "$project_root" in
	/*) ;;
	*)
		git_ident_reapply_error "repository $project_root: path must be absolute"
		return 0
		;;
	esac

	project_status=$(git_ident_project_status "$project_root")
	if [ "$project_status" != valid ]; then
		printf 'warning: %s\n' "$(git_ident_project_status_message "$project_root" "$project_status")" >&2
		git_ident_reapply_stale_roots=${git_ident_reapply_stale_roots}${project_root}'
'
		git_ident_reapply_stale_count=$((git_ident_reapply_stale_count + 1))
	fi

	if ! git_ident_reapply_read_project_profile "$projects_path" "$project_root"; then
		return 0
	fi
	profile=$git_ident_reapply_project_profile

	profile_path=$(git_ident_profile_path "$profile")
	if ! git_ident_reapply_validate_profile "$profile" "$profile_path" "$project_root"; then
		return 0
	fi

	if [ "$project_status" != valid ]; then
		return 0
	fi

	if (
		CDPATH=
		cd -- "$project_root"
		git_ident_apply_profile_to_current_project "$profile" "$profile_path"
	); then
		printf '%s\n' "applied profile: $project_root ($profile)"
		return 0
	fi

	git_ident_reapply_error "failed to apply profile: $project_root ($profile)"
}

git_ident_reapply_read_project_profile() {
	projects_path=$1
	project_root=$2
	git_ident_reapply_project_profile=

	entry_type=$(git_ident_jq -r --arg root "$project_root" '.projects[$root] | type' "$projects_path") || {
		git_ident_reapply_error "repository $project_root: failed to read entry"
		return 1
	}
	if [ "$entry_type" != object ]; then
		git_ident_reapply_error "repository $project_root: entry must be an object"
		return 1
	fi

	profile_type=$(git_ident_jq -r --arg root "$project_root" '.projects[$root].profile | type' "$projects_path") || {
		git_ident_reapply_error "repository $project_root: failed to read profile"
		return 1
	}
	if [ "$profile_type" != string ]; then
		git_ident_reapply_error "repository $project_root: profile must be a string"
		return 1
	fi

	profile=$(git_ident_jq -r --arg root "$project_root" '.projects[$root].profile' "$projects_path") || {
		git_ident_reapply_error "repository $project_root: failed to read profile"
		return 1
	}
	if [ -z "$profile" ]; then
		git_ident_reapply_error "repository $project_root: profile must not be empty"
		return 1
	fi

	if profile_name_error=$(git_ident_profile_name_error "$profile"); then
		git_ident_reapply_error "repository $project_root: $profile_name_error"
		return 1
	fi

	git_ident_reapply_project_profile=$profile
}

git_ident_reapply_validate_profile() {
	profile=$1
	profile_path=$2
	project_root=$3
	profile_valid=true

	if [ ! -e "$profile_path" ]; then
		git_ident_reapply_error "repository $project_root: profile does not exist: $profile"
		return 1
	fi

	if ! git_ident_jq -e 'type == "object"' "$profile_path" >/dev/null 2>&1; then
		git_ident_reapply_error "repository $project_root: profile is invalid: $profile"
		return 1
	fi

	for field in $(git_ident_profile_required_string_fields); do
		if field_error=$(git_ident_profile_string_field_error "$profile_path" "$field"); then
			git_ident_reapply_error "repository $project_root: profile $profile: $field_error"
			profile_valid=false
		fi
	done

	if [ "$profile_valid" = true ]; then
		value_errors=$(git_ident_profile_value_error_lines "$profile_path")
		if [ -n "$value_errors" ]; then
			while IFS= read -r value_error; do
				git_ident_reapply_error "repository $project_root: profile $profile: $value_error"
			done <<EOF
$value_errors
EOF
			profile_valid=false
		fi
	fi

	[ "$profile_valid" = true ]
}

git_ident_reapply_prune_stale_projects() {
	if [ "$git_ident_reapply_stale_count" -eq 0 ]; then
		printf '%s\n' 'no stale repositories'
		return 0
	fi

	printf '%s' 'Remove stale repositories from projects.json? [y/N]: ' >&2
	if ! IFS= read -r answer; then
		printf '%s\n' 'prune cancelled'
		return 0
	fi

	case "$answer" in
	y | yes)
		;;
	*)
		printf '%s\n' 'prune cancelled'
		return 0
		;;
	esac

	stale_roots_json=$(printf '%s' "$git_ident_reapply_stale_roots" | git_ident_jq -Rsc 'split("\n")[:-1]')
	git_ident_projects_remove_roots "$stale_roots_json"

	printf 'removed stale repositories: %s\n' "$git_ident_reapply_stale_count"
}
