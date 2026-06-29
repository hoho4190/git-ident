#!/bin/sh

git_ident_signing_key_command() {
	signing_key_fingerprint=$1

	git_ident_signing_key_from_agent "$signing_key_fingerprint"
}
