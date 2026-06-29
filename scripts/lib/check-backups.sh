#!/bin/sh
# shellcheck disable=SC2016,SC2154

git_ident_check_project_backup_shape() {
	projects_path=$1
	project_root=$2
	backup_valid=true

	backup_type=$(git_ident_jq -r --arg root "$project_root" '.projects[$root].gitConfigBackup | type' "$projects_path") || return 1
	case "$backup_type" in
	null)
		return 0
		;;
	object) ;;
	*)
		git_ident_check_error "repository $project_root: gitConfigBackup must be an object"
		return 1
		;;
	esac

	for backup_group in commitMetadata signing auth; do
		group_type=$(git_ident_jq -r --arg root "$project_root" --arg group "$backup_group" '.projects[$root].gitConfigBackup[$group] | type' "$projects_path")
		case "$group_type" in
		null | object) ;;
		*)
			git_ident_check_error "repository $project_root: gitConfigBackup.$backup_group must be an object"
			backup_valid=false
			;;
		esac
	done

	git_ident_check_single_backup_value "$projects_path" "$project_root" commitMetadata user.name || backup_valid=false
	git_ident_check_single_backup_value "$projects_path" "$project_root" commitMetadata user.email || backup_valid=false
	git_ident_check_single_backup_value "$projects_path" "$project_root" commitMetadata user.useConfigOnly || backup_valid=false
	git_ident_check_single_backup_value "$projects_path" "$project_root" signing gpg.format || backup_valid=false
	git_ident_check_single_backup_value "$projects_path" "$project_root" signing user.signingKey || backup_valid=false
	git_ident_check_single_backup_value "$projects_path" "$project_root" signing commit.gpgSign || backup_valid=false
	git_ident_check_single_backup_value "$projects_path" "$project_root" signing tag.gpgSign || backup_valid=false
	git_ident_check_auth_backup_values "$projects_path" "$project_root" || backup_valid=false

	[ "$backup_valid" = true ]
}

git_ident_check_single_backup_value() {
	projects_path=$1
	project_root=$2
	backup_group=$3
	config_key=$4
	backup_path=gitConfigBackup.$backup_group.$config_key

	backup_type=$(git_ident_jq -r --arg root "$project_root" --arg group "$backup_group" --arg key "$config_key" '.projects[$root].gitConfigBackup[$group][$key] | type' "$projects_path") || return 1
	case "$backup_type" in
	null)
		return 0
		;;
	object) ;;
	*)
		git_ident_check_error "repository $project_root: $backup_path is invalid"
		return 1
		;;
	esac

	backup_status=$(
		git_ident_jq -r \
			--arg root "$project_root" \
			--arg group "$backup_group" \
			--arg key "$config_key" \
			'
				.projects[$root].gitConfigBackup[$group][$key] as $backup
				| if (($backup.present | type) != "boolean") then "bad"
				  elif ($backup.present == true and (($backup.value | type) != "string")) then "bad"
				  else "ok"
				  end
			' \
			"$projects_path"
	) || return 1

	if [ "$backup_status" != ok ]; then
		git_ident_check_error "repository $project_root: $backup_path is invalid"
		return 1
	fi
}

git_ident_check_auth_backup_values() {
	projects_path=$1
	project_root=$2
	auth_valid=true

	auth_contexts=$(git_ident_jq -r --arg root "$project_root" '.projects[$root].gitConfigBackup.auth // {} | keys[]' "$projects_path") || return 1
	if [ -z "$auth_contexts" ]; then
		return 0
	fi

	while IFS= read -r auth_context; do
		git_ident_check_auth_backup_context "$projects_path" "$project_root" "$auth_context" || auth_valid=false
	done <<EOF
$auth_contexts
EOF

	[ "$auth_valid" = true ]
}

git_ident_check_auth_backup_context() {
	projects_path=$1
	project_root=$2
	auth_context=$3
	context_path=gitConfigBackup.auth.$auth_context
	context_valid=true

	context_type=$(git_ident_jq -r --arg root "$project_root" --arg context "$auth_context" '.projects[$root].gitConfigBackup.auth[$context] | type' "$projects_path") || return 1
	if [ "$context_type" != object ]; then
		git_ident_check_error "repository $project_root: $context_path is invalid"
		return 1
	fi

	git_ident_check_multi_backup_values "$projects_path" "$project_root" "$auth_context" "$(git_ident_auth_username_key "$auth_context")" || context_valid=false
	git_ident_check_multi_backup_values "$projects_path" "$project_root" "$auth_context" "$(git_ident_auth_helper_key "$auth_context")" || context_valid=false

	[ "$context_valid" = true ]
}

git_ident_check_multi_backup_values() {
	projects_path=$1
	project_root=$2
	auth_context=$3
	config_key=$4
	backup_path=gitConfigBackup.auth.$auth_context.$config_key

	backup_type=$(git_ident_jq -r --arg root "$project_root" --arg context "$auth_context" --arg key "$config_key" '.projects[$root].gitConfigBackup.auth[$context][$key] | type' "$projects_path") || return 1
	case "$backup_type" in
	null)
		return 0
		;;
	object) ;;
	*)
		git_ident_check_error "repository $project_root: $backup_path is invalid"
		return 1
		;;
	esac

	backup_status=$(
		git_ident_jq -r \
			--arg root "$project_root" \
			--arg context "$auth_context" \
			--arg key "$config_key" \
			'
				.projects[$root].gitConfigBackup.auth[$context][$key] as $backup
				| if (($backup.present | type) != "boolean") then "bad"
				  elif (($backup.values | type) != "array") then "bad"
				  elif any($backup.values[]; type != "string") then "bad"
				  else "ok"
				  end
			' \
			"$projects_path"
	) || return 1

	if [ "$backup_status" != ok ]; then
		git_ident_check_error "repository $project_root: $backup_path is invalid"
		return 1
	fi
}

git_ident_check_project_applied_auth() {
	projects_path=$1
	project_root=$2

	applied_auth_type=$(git_ident_jq -r --arg root "$project_root" '.projects[$root].appliedAuth | type' "$projects_path") || return 1
	case "$applied_auth_type" in
	null)
		return 0
		;;
	object) ;;
	*)
		git_ident_check_error "repository $project_root: appliedAuth must be an object"
		return 1
		;;
	esac

	applied_auth_status=$(
		git_ident_jq -r \
			--arg root "$project_root" \
			--arg provider "$git_ident_auth_provider" \
			--arg host "$git_ident_auth_host" \
			'
				.projects[$root].appliedAuth as $auth
				| if ($auth.provider == $provider)
					and ($auth.host == $host)
					and (($auth.user | type) == "string")
					and ($auth.user != "")
					and ($auth.context == ("https://" + $host))
				  then "ok"
				  else "bad"
				  end
			' \
			"$projects_path"
	) || {
		git_ident_check_error "repository $project_root: failed to read appliedAuth"
		return 1
	}

	if [ "$applied_auth_status" != ok ]; then
		git_ident_check_error "repository $project_root: appliedAuth is invalid"
		return 1
	fi
}
