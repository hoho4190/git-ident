#!/bin/sh

git_ident_list() {
	# shellcheck disable=SC2154
	if [ ! -d "$git_ident_profiles_dir" ]; then
		return 0
	fi

	for profile_path in "$git_ident_profiles_dir"/*.json; do
		[ -e "$profile_path" ] || continue
		profile_file=${profile_path##*/}
		printf '%s\n' "${profile_file%.json}"
	done | LC_ALL=C sort
}
