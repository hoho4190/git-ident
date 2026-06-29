#!/bin/sh
# shellcheck disable=SC2016

git_ident_check_projects() {
	projects_path=$(git_ident_projects_path)

	if [ ! -e "$projects_path" ]; then
		printf '%s\n' 'projects.json: none'
		return 0
	fi

	if ! git_ident_jq -e 'type == "object"' "$projects_path" >/dev/null 2>&1; then
		git_ident_check_error "projects.json: invalid JSON object: $projects_path"
		return 0
	fi

	git_ident_check_projects_shape "$projects_path" || return 0
	git_ident_check_project_entries "$projects_path"
}

git_ident_check_projects_shape() {
	projects_path=$1
	projects_shape_valid=true

	version_status=$(git_ident_jq -r 'if has("version") then if .version == 1 then "ok" else "bad" end else "ok" end' "$projects_path") || {
		git_ident_check_error "projects.json: failed to read version"
		return 1
	}
	if [ "$version_status" != ok ]; then
		git_ident_check_error 'projects.json: unsupported version'
		projects_shape_valid=false
	fi

	projects_type=$(git_ident_jq -r 'if has("projects") then .projects | type else "missing" end' "$projects_path") || {
		git_ident_check_error 'projects.json: failed to read projects'
		return 1
	}
	if [ "$projects_type" != object ] && [ "$projects_type" != missing ]; then
		git_ident_check_error 'projects.json: projects must be an object'
		projects_shape_valid=false
	fi

	[ "$projects_shape_valid" = true ]
}

git_ident_check_project_entries() {
	projects_path=$1
	project_count=0

	project_roots=$(git_ident_jq -r '(.projects // {}) | keys[]' "$projects_path") || {
		git_ident_check_error 'projects.json: failed to list projects'
		return 0
	}

	if [ -z "$project_roots" ]; then
		printf '%s\n' 'repositories: none'
		return 0
	fi

	while IFS= read -r project_root; do
		project_count=$((project_count + 1))
		git_ident_check_project_entry "$projects_path" "$project_root"
	done <<EOF
$project_roots
EOF

	printf 'repositories: checked %s\n' "$project_count"
}

git_ident_check_project_entry() {
	projects_path=$1
	project_root=$2
	project_valid=true

	case "$project_root" in
	/*) ;;
	*)
		git_ident_check_error "repository $project_root: path must be absolute"
		project_valid=false
		;;
	esac

	entry_type=$(git_ident_jq -r --arg root "$project_root" '.projects[$root] | type' "$projects_path") || {
		git_ident_check_error "repository $project_root: failed to read entry"
		return 0
	}
	if [ "$entry_type" != object ]; then
		git_ident_check_error "repository $project_root: entry must be an object"
		return 0
	fi

	profile_type=$(git_ident_jq -r --arg root "$project_root" '.projects[$root].profile | type' "$projects_path")
	if [ "$profile_type" != string ]; then
		git_ident_check_error "repository $project_root: profile must be a string"
		project_valid=false
	else
		profile=$(git_ident_jq -r --arg root "$project_root" '.projects[$root].profile' "$projects_path")
		if [ -z "$profile" ]; then
			git_ident_check_error "repository $project_root: profile must not be empty"
			project_valid=false
		elif profile_name_error=$(git_ident_profile_name_error "$profile"); then
			git_ident_check_error "repository $project_root: $profile_name_error"
			project_valid=false
		elif ! git_ident_check_profile_seen "$profile"; then
			git_ident_check_error "repository $project_root: profile does not exist: $profile"
			project_valid=false
		elif git_ident_check_profile_invalid "$profile"; then
			git_ident_check_error "repository $project_root: profile is invalid: $profile"
			project_valid=false
		fi
	fi

	git_ident_check_project_backup_shape "$projects_path" "$project_root" || project_valid=false
	git_ident_check_project_applied_auth "$projects_path" "$project_root" || project_valid=false

	project_status=$(git_ident_project_status "$project_root")
	if [ "$project_status" != valid ]; then
		git_ident_check_warning "$(git_ident_project_status_message "$project_root" "$project_status")"
		project_valid=false
	fi

	if [ "$project_valid" = true ]; then
		printf 'repository: %s ok\n' "$project_root"
	fi
}
