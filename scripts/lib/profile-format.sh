#!/bin/sh
git_ident_profile_details_json() {
	profile=$1
	profile_path=$2

	git_ident_jq -c \
		--arg profile "$profile" \
		"{profile: \$profile, name: .name, email: .email, signingKey: .signingKey, auth: .auth}" \
		"$profile_path"
}

git_ident_profile_details_text() {
	profile=$1
	profile_path=$2

	git_ident_jq -r \
		--arg profile "$profile" \
		"[
			\"profile: \(\$profile)\",
			\"name: \(.name)\",
			\"email: \(.email)\",
			\"signingKey: \(.signingKey)\",
			\"authProvider: \(.auth.provider // \"\")\",
			\"authHost: \(.auth.host // \"\")\",
			\"authUser: \(.auth.user // \"\")\"
		][]" \
		"$profile_path"
}

git_ident_profile_status_json() {
	project_root=$1
	remote_json=$2
	profile=$3
	profile_path=$4

	git_ident_jq -c \
		--arg repository "$project_root" \
		--argjson remote "$remote_json" \
		--arg profile "$profile" \
		"{repository: \$repository, remote: \$remote, profile: \$profile, name: .name, email: .email, signingKey: .signingKey, auth: .auth}" \
		"$profile_path"
}
