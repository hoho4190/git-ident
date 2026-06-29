#!/bin/sh
# shellcheck disable=SC2016

git_ident_status() {
	json_output=$1
	project_root=$(git_ident_project_root)
	remote_json=$(git_ident_status_remote_json)
	profile=$(git_ident_current_profile "$project_root")

	if [ -z "$profile" ]; then
		if [ "$json_output" = true ]; then
			git_ident_status_unset_json "$project_root" "$remote_json"
		else
			git_ident_status_unset_text "$project_root"
		fi

		return 0
	fi

	profile_path=$(git_ident_profile_path "$profile")
	git_ident_require_profile "$profile" "$profile_path"

	if [ "$json_output" = true ]; then
		git_ident_profile_status_json "$project_root" "$remote_json" "$profile" "$profile_path"
	else
		git_ident_status_text "$project_root" "$profile" "$profile_path"
	fi
}

git_ident_status_remote_url() {
	git config --local --get remote.origin.url 2>/dev/null || true
}

git_ident_status_remote_push_urls() {
	git config --local --get-all remote.origin.pushurl 2>/dev/null || true
}

git_ident_status_remote_json() {
	remote_url=$(git_ident_status_remote_url)
	remote_push_urls=$(git_ident_status_remote_push_urls)

	if [ -n "$remote_push_urls" ]; then
		printf '%s\n' "$remote_push_urls" |
			git_ident_jq -R -s \
				--arg url "$remote_url" \
				'{url: (if $url == "" then null else $url end), pushUrls: (split("\n")[:-1])}'
	else
		git_ident_jq -cn \
			--arg url "$remote_url" \
			'{url: (if $url == "" then null else $url end), pushUrls: []}'
	fi
}

git_ident_status_print_remote_text() {
	remote_url=$(git_ident_status_remote_url)
	remote_push_urls=$(git_ident_status_remote_push_urls)

	if [ -n "$remote_url" ]; then
		printf 'remoteUrl: %s\n' "$remote_url"
	else
		printf '%s\n' 'remoteUrl: none'
	fi

	if [ -n "$remote_push_urls" ]; then
		while IFS= read -r remote_push_url; do
			printf 'remotePushUrl: %s\n' "$remote_push_url"
		done <<EOF
$remote_push_urls
EOF
	fi
}

git_ident_status_unset_json() {
	project_root=$1
	remote_json=$2

	git_ident_jq -cn \
		--arg repository "$project_root" \
		--argjson remote "$remote_json" \
		'{repository: $repository, remote: $remote, profile: null}'
}

git_ident_status_unset_text() {
	project_root=$1

	printf 'repository: %s\n' "$project_root"
	git_ident_status_print_remote_text
	printf '%s\n' 'profile: none'
}

git_ident_status_text() {
	project_root=$1
	profile=$2
	profile_path=$3

	printf 'repository: %s\n' "$project_root"
	git_ident_status_print_remote_text
	git_ident_profile_details_text "$profile" "$profile_path"
}
