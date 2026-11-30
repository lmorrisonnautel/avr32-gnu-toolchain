#!/bin/bash
# Download the pinned source archives and verify their SHA-256 checksums.
set -euo pipefail

cd /sources
list=/sources/sources.list

while read -r sha name url; do
    case "${sha}" in
        ""|\#*) continue ;;
    esac
    echo "Fetching ${name}"
    curl -fL --retry 5 --retry-delay 3 --connect-timeout 30 -o "${name}" "${url}"
    echo "${sha}  ${name}" | sha256sum -c -
done < "${list}"
