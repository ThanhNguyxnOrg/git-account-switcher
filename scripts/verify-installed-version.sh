#!/usr/bin/env bash
set -euo pipefail

tag="$1"
binary="$2"
installed="$("$binary" version)"
installed=${installed#$'\033[0;36m'}
installed=${installed%$'\033[0m'}
if [[ "$installed" != "git-account-switcher (gswitch) $tag" ]]; then
    printf '::error::Expected installed version %s, got %q\n' "$tag" "$installed"
    exit 1
fi
printf 'Verified installed version %s\n' "$tag"
