#!/bin/sh

git_ident_prompt_required() {
	label=$1
	value=

	printf '%s: ' "$label" >&2
	if ! IFS= read -r value; then
		printf '%s\n' "error: $label is required" >&2
		exit 1
	fi

	if [ -z "$value" ]; then
		printf '%s\n' "error: $label is required" >&2
		exit 1
	fi

	printf '%s' "$value"
}

git_ident_prompt_with_default() {
	label=$1
	default_value=$2
	value=

	printf '%s [%s]: ' "$label" "$default_value" >&2
	if ! IFS= read -r value; then
		printf '%s\n' "error: $label is required" >&2
		exit 1
	fi

	if [ -z "$value" ]; then
		printf '%s' "$default_value"
	else
		printf '%s' "$value"
	fi
}
