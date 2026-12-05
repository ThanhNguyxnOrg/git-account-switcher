#!/usr/bin/env bash
set -euo pipefail

tag="$1"
bin_dir="$2"
version="${tag#v}"
bash_version="$(sed -n -e $'s/\r$//' -e 's/^SCRIPT_VERSION="\([^"]*\)"$/\1;/p' "$bin_dir/git-account-switcher")"
ps_version="$(sed -n -e $'s/\r$//' -e 's/^[$]SCRIPT_VERSION = "\([^"]*\)"$/\1;/p' "$bin_dir/git-account-switcher.ps1")"
bash_version="${bash_version%;}"
ps_version="${ps_version%;}"

if [[ "$tag" != v?* || "$version" != "$bash_version" || "$version" != "$ps_version" ]]; then
    printf '::error::Release version mismatch: tag=%q (version=%q), Bash SCRIPT_VERSION=%q, PowerShell SCRIPT_VERSION=%q\n' \
        "$tag" "$version" "$bash_version" "$ps_version"
    exit 1
fi
printf 'Verified Bash and PowerShell versions match tag %s\n' "$tag"
