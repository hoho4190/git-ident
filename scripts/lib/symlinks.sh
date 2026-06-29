#!/bin/sh

git_ident_install_link() {
	target_path=$1
	symlink_path=$2

	if [ -e "$symlink_path" ] && [ ! -L "$symlink_path" ]; then
		printf '%s\n' "error: $symlink_path already exists and is not a symlink" >&2
		exit 1
	fi

	if [ -L "$symlink_path" ]; then
		existing_target=$(readlink "$symlink_path")
		if [ "$existing_target" != "$target_path" ]; then
			printf '%s\n' "error: $symlink_path already points to $existing_target" >&2
			exit 1
		fi
	else
		ln -s "$target_path" "$symlink_path"
	fi
}

git_ident_remove_link() {
	target_path=$1
	symlink_path=$2

	if [ ! -e "$symlink_path" ] && [ ! -L "$symlink_path" ]; then
		printf '%s\n' "not installed: $symlink_path"
		return
	fi

	if [ ! -L "$symlink_path" ]; then
		printf '%s\n' "error: $symlink_path exists and is not a symlink" >&2
		exit 1
	fi

	existing_target=$(readlink "$symlink_path")
	if [ "$existing_target" != "$target_path" ]; then
		printf '%s\n' "error: refusing to remove $symlink_path; it points to $existing_target" >&2
		exit 1
	fi

	rm "$symlink_path"
	printf '%s\n' "removed: $symlink_path"
}

git_ident_remove_empty_dir() {
	dir_path=$1

	if [ ! -d "$dir_path" ]; then
		return
	fi

	if rmdir "$dir_path" >/dev/null 2>&1; then
		printf '%s\n' "removed empty directory: $dir_path"
	fi
}
