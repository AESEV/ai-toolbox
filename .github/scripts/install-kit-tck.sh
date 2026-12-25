#!/usr/bin/env bash
# Installs a pinned kit-tck release after verifying its checksum.
set -euo pipefail

version=3.0.0-m.14
sha256=cc246acdf0343f83a4f80d54fadf889f13e193c4b907d0c6c5a84aec7a46ebd8

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
curl -fsSL --retry 3 -o "$tmp/kit-tck.tar.gz" \
  "https://github.com/docker/sandbox-kit-spec/releases/download/v$version/kit-tck_${version}_linux_amd64.tar.gz"
echo "$sha256  $tmp/kit-tck.tar.gz" | sha256sum --check --quiet
tar -xzf "$tmp/kit-tck.tar.gz" -C "$tmp" kit-tck
sudo install -m 0755 "$tmp/kit-tck" /usr/local/bin/kit-tck
