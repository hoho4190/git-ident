#!/bin/sh
# shellcheck disable=SC2016

git_ident_git_config_get_local() {
	config_key=$1

	git config --local --get "$config_key"
}

git_ident_git_config_set_local() {
	config_key=$1
	config_value=$2

	git config --local "$config_key" "$config_value"
}

git_ident_git_config_unset_local() {
	config_key=$1

	if git_ident_git_config_get_local "$config_key" >/dev/null 2>&1; then
		git config --local --unset "$config_key"
	fi
}

git_ident_git_config_unset_all_local() {
	config_key=$1

	git config --local --unset-all "$config_key" >/dev/null 2>&1 || true
}

git_ident_git_config_backup_value_json() {
	config_key=$1

	if config_value=$(git_ident_git_config_get_local "$config_key"); then
		git_ident_jq -cn --arg value "$config_value" '{present: true, value: $value}'
	else
		git_ident_jq -cn '{present: false}'
	fi
}

git_ident_git_config_backup_values_json() {
	config_key=$1

	if config_values=$(git config --local --get-all "$config_key"); then
		printf '%s\n' "$config_values" | git_ident_jq -R -s '{present: true, values: (split("\n")[:-1])}'
	else
		git_ident_jq -cn '{present: false, values: []}'
	fi
}

git_ident_git_config_backup_exists() {
	project_root=$1
	projects_path=$2
	backup_group=$3

	if [ ! -e "$projects_path" ]; then
		return 1
	fi

	backup_exists=$(
		git_ident_jq -r \
			--arg root "$project_root" \
			--arg group "$backup_group" \
			'if (.projects[$root].gitConfigBackup[$group]? | type) == "object" then "yes" else "no" end' \
			"$projects_path"
	)

	[ "$backup_exists" = yes ]
}

git_ident_git_config_restore_key() {
	project_root=$1
	projects_path=$2
	backup_group=$3
	config_key=$4

	config_present=$(
		git_ident_jq -r \
			--arg root "$project_root" \
			--arg group "$backup_group" \
			--arg key "$config_key" \
			'if .projects[$root].gitConfigBackup[$group][$key].present == true then "yes" else "no" end' \
			"$projects_path"
	)

	if [ "$config_present" = yes ]; then
		config_value=$(
			git_ident_jq -r \
				--arg root "$project_root" \
				--arg group "$backup_group" \
				--arg key "$config_key" \
				'.projects[$root].gitConfigBackup[$group][$key].value // ""' \
				"$projects_path"
		)
		git_ident_git_config_set_local "$config_key" "$config_value"
	else
		git_ident_git_config_unset_local "$config_key"
	fi
}

git_ident_git_config_restore_values() {
	values_json=$1
	config_key=$2

	git_ident_git_config_unset_all_local "$config_key"

	config_present=$(printf '%s\n' "$values_json" | git_ident_jq -r 'if .present == true then "yes" else "no" end')
	if [ "$config_present" != yes ]; then
		return 0
	fi

	printf '%s\n' "$values_json" |
		git_ident_jq -r '.values[]' |
		while IFS= read -r config_value; do
			git config --local --add "$config_key" "$config_value"
		done
}
