#!/bin/sh

git_ident_jq_version=1.8.1
git_ident_jq_bin=

git_ident_require_jq() {
	repo_dir=$1
	min_version=${2:-}

	if ! git_ident_jq_bin=$(git_ident_vendor_jq_path "$repo_dir"); then
		exit 1
	fi

	if [ ! -f "$git_ident_jq_bin" ]; then
		printf '%s\n' "error: bundled jq is missing: $git_ident_jq_bin" >&2
		exit 1
	fi

	if [ ! -x "$git_ident_jq_bin" ]; then
		printf '%s\n' "error: bundled jq is not executable: $git_ident_jq_bin" >&2
		exit 1
	fi

	jq_version=$("$git_ident_jq_bin" --version) || {
		printf '%s\n' "error: bundled jq failed to run: $git_ident_jq_bin" >&2
		exit 1
	}
	jq_version=${jq_version#jq-}

	if [ -n "$min_version" ] && ! git_ident_version_at_least "$jq_version" "$min_version"; then
		printf '%s\n' "error: bundled jq $min_version or newer is required; found jq $jq_version" >&2
		exit 1
	fi
}

git_ident_vendor_jq_path() {
	repo_dir=$1
	os_name=$(uname -s)
	arch_name=$(uname -m)

	case "$os_name" in
	Darwin)
		os_name=macos
		;;
	Linux)
		os_name=linux
		;;
	*)
		git_ident_unsupported_jq_platform "$os_name" "$arch_name"
		;;
	esac

	case "$arch_name" in
	arm64 | aarch64)
		arch_name=arm64
		;;
	x86_64 | amd64)
		arch_name=amd64
		;;
	*)
		git_ident_unsupported_jq_platform "$os_name" "$arch_name"
		;;
	esac

	printf '%s/vendor/jq/%s/%s-%s/jq\n' "$repo_dir" "$git_ident_jq_version" "$os_name" "$arch_name"
}

git_ident_unsupported_jq_platform() {
	os_name=$1
	arch_name=$2

	printf '%s\n' "error: unsupported platform for bundled jq: $os_name $arch_name" >&2
	printf '%s\n' 'supported platforms: macOS arm64/amd64, Linux arm64/amd64' >&2
	exit 1
}

git_ident_jq() {
	if [ -z "$git_ident_jq_bin" ]; then
		printf '%s\n' 'error: bundled jq is not initialized' >&2
		exit 1
	fi

	"$git_ident_jq_bin" "$@"
}

git_ident_version_at_least() {
	actual_version=$1
	minimum_version=$2

	awk -v actual="$actual_version" -v minimum="$minimum_version" '
    BEGIN {
      actual_count = split(actual, actual_parts, ".")
      minimum_count = split(minimum, minimum_parts, ".")
      count = actual_count > minimum_count ? actual_count : minimum_count

      for (part_index = 1; part_index <= count; part_index++) {
        actual_part = actual_parts[part_index] == "" ? 0 : actual_parts[part_index] + 0
        minimum_part = minimum_parts[part_index] == "" ? 0 : minimum_parts[part_index] + 0

        if (actual_part > minimum_part) {
          exit 0
        }

        if (actual_part < minimum_part) {
          exit 1
        }
      }

      exit 0
    }
  '
}
