#!/bin/bash
# SPDX-FileCopyrightText: 2026 SUSE LLC
#
# SPDX-License-Identifier: GPL-2.0-only
#
# Downloads the package and advisory metadata of public openSUSE repositories (no credentials) and unpacks it.
# Usage: fetch.sh DIR      DIR gets NAME-primary.xml and NAME-updateinfo.xml per repository, about 2.5 GB
set -e
dir=${1:?usage: fetch.sh DIR}
mkdir -p "$dir" && cd "$dir"
while IFS='|' read -r name base; do
  curl -sfL --max-time 60 -o "repomd-$name.xml" "$base/repodata/repomd.xml"
  for kind in primary updateinfo; do
    path=$(grep -o "href=\"[^\"]*-$kind\.xml\.[a-z]*\"" "repomd-$name.xml" | head -1 | sed 's/href="//; s/"$//')
    [ -z "$path" ] && continue
    ext=${path##*.}
    curl -sfL --max-time 900 -o "$name-$kind.xml.$ext" "$base/$path"
    case $ext in
      zst) zstd -dfq "$name-$kind.xml.zst" -o "$name-$kind.xml" ;;
      gz) gzip -dc "$name-$kind.xml.gz" > "$name-$kind.xml" ;;
    esac
    echo "$name $kind $(du -h "$name-$kind.xml" | cut -f1)"
  done
done <<'LIST'
l156-oss|https://download.opensuse.org/distribution/leap/15.6/repo/oss
l156-nonoss|https://download.opensuse.org/distribution/leap/15.6/repo/non-oss
l156-upd-oss|https://download.opensuse.org/update/leap/15.6/oss
l156-upd-sle|https://download.opensuse.org/update/leap/15.6/sle
l160-oss|https://download.opensuse.org/distribution/leap/16.0/repo/oss
LIST
