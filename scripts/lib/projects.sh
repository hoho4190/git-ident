#!/bin/sh
# shellcheck disable=SC2016

git_ident_current_profile() {
	project_root=$1
	projects_path=$(git_ident_projects_path)

	if [ ! -e "$projects_path" ]; then
		return 0
	fi

	git_ident_jq -r \
		--arg root "$project_root" \
		".projects[\$root].profile // empty" \
		"$projects_path"
}

git_ident_projects_applied_auth_context() {
	project_root=$1
	projects_path=$2

	if [ ! -e "$projects_path" ]; then
		return 0
	fi

	git_ident_jq -r \
		--arg root "$project_root" \
		'.projects[$root].appliedAuth.context // empty' \
		"$projects_path"
}

git_ident_projects_has_project() {
	project_root=$1
	projects_path=$(git_ident_projects_path)

	if [ ! -e "$projects_path" ]; then
		return 1
	fi

	project_configured=$(
		git_ident_jq -r \
			--arg root "$project_root" \
			'(.projects // {}) as $projects | if ($projects | type) == "object" and ($projects | has($root)) then "yes" else "no" end' \
			"$projects_path"
	)

	[ "$project_configured" = yes ]
}

git_ident_projects_list_roots() {
	projects_path=$(git_ident_projects_path)

	if [ ! -e "$projects_path" ]; then
		return 0
	fi

	git_ident_jq -r \
		'(.projects // {}) | if type == "object" then keys[] else empty end' \
		"$projects_path"
}

git_ident_projects_roots_for_profile() {
	profile=$1
	projects_path=$(git_ident_projects_path)

	if [ ! -e "$projects_path" ]; then
		return 0
	fi

	git_ident_jq -r \
		--arg profile "$profile" \
		'(.projects // {}) | to_entries[] | select(.value.profile == $profile) | .key' \
		"$projects_path"
}

git_ident_projects_set_profile() {
	project_root=$1
	profile=$2
	commit_metadata_backup=$3
	signing_backup=$4
	auth_backup=$5
	applied_auth=$6
	projects_path=$(git_ident_projects_path)

	git_ident_prepare_config_dir

	projects_tmp=${projects_path}.$$.tmp
	trap 'rm -f "$projects_tmp"' EXIT HUP INT TERM

	umask 077

	if [ -e "$projects_path" ]; then
		git_ident_jq \
			--arg root "$project_root" \
			--arg profile "$profile" \
			--argjson commit_metadata_backup "$commit_metadata_backup" \
			--argjson signing_backup "$signing_backup" \
			--argjson auth_backup "$auth_backup" \
			--argjson applied_auth "$applied_auth" \
			'
					.version = (.version // 1)
					| .projects = (.projects // {})
					| .projects[$root] = (
						(.projects[$root] // {})
						| .profile = $profile
						| .gitConfigBackup = (.gitConfigBackup // {})
						| .gitConfigBackup.commitMetadata = (.gitConfigBackup.commitMetadata // $commit_metadata_backup)
						| .gitConfigBackup.signing = (.gitConfigBackup.signing // $signing_backup)
						| if $auth_backup == null then .
						  else
							.gitConfigBackup.auth = (.gitConfigBackup.auth // {})
							| .gitConfigBackup.auth[$auth_backup.context] = (.gitConfigBackup.auth[$auth_backup.context] // $auth_backup.backup)
						  end
						| if $applied_auth == null then del(.appliedAuth)
						  else .appliedAuth = $applied_auth
						  end
					)
				' \
			"$projects_path" >"$projects_tmp"
	else
		git_ident_jq -n \
			--arg root "$project_root" \
			--arg profile "$profile" \
			--argjson commit_metadata_backup "$commit_metadata_backup" \
			--argjson signing_backup "$signing_backup" \
			--argjson auth_backup "$auth_backup" \
			--argjson applied_auth "$applied_auth" \
			'
				{
					version: 1,
					projects: {
						($root): {
							profile: $profile,
							gitConfigBackup: {
								commitMetadata: $commit_metadata_backup,
								signing: $signing_backup
							}
						}
					}
				}
				| if $auth_backup == null then .
				  else .projects[$root].gitConfigBackup.auth[$auth_backup.context] = $auth_backup.backup
				  end
				| if $applied_auth == null then .
				  else .projects[$root].appliedAuth = $applied_auth
				  end
			' >"$projects_tmp"
	fi

	mv -- "$projects_tmp" "$projects_path"
	trap - EXIT HUP INT TERM
}

git_ident_projects_remove_project() {
	project_root=$1
	projects_path=$(git_ident_projects_path)

	projects_tmp=${projects_path}.$$.tmp
	trap 'rm -f "$projects_tmp"' EXIT HUP INT TERM

	umask 077

	git_ident_jq \
		--arg root "$project_root" \
		'.version = (.version // 1) | .projects = (.projects // {}) | del(.projects[$root])' \
		"$projects_path" >"$projects_tmp"

	mv -- "$projects_tmp" "$projects_path"
	trap - EXIT HUP INT TERM
}

git_ident_projects_remove_roots() {
	stale_roots_json=$1
	projects_path=$(git_ident_projects_path)

	projects_tmp=${projects_path}.$$.tmp
	trap 'rm -f "$projects_tmp"' EXIT HUP INT TERM

	umask 077

	git_ident_jq \
		--argjson stale_roots "$stale_roots_json" \
		'
			.version = (.version // 1)
			| .projects = (.projects // {})
			| reduce $stale_roots[] as $root (. ; del(.projects[$root]))
		' \
		"$projects_path" >"$projects_tmp"

	mv -- "$projects_tmp" "$projects_path"
	trap - EXIT HUP INT TERM
}
