#!/bin/sh

git_ident_config_dir=${XDG_CONFIG_HOME:-${HOME}/.config}/git-ident
git_ident_profiles_dir=$git_ident_config_dir/profiles

git_ident_profile_path() {
	profile=$1

	printf '%s/%s.json' "$git_ident_profiles_dir" "$profile"
}

git_ident_projects_path() {
	printf '%s/projects.json' "$git_ident_config_dir"
}

git_ident_prepare_profiles_dir() {
	mkdir -p "$git_ident_profiles_dir"
	chmod 700 "$git_ident_config_dir" "$git_ident_profiles_dir"
}

git_ident_prepare_config_dir() {
	mkdir -p "$git_ident_config_dir"
	chmod 700 "$git_ident_config_dir"
}
