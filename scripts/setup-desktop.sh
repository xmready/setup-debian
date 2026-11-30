#!/usr/bin/bash

# Discussion, issues and change requests at:
#   https://github.com/xmready/setup-debian
#
# Purpose:
#   A script to setup a new debian based desktop/laptop
#
# Usage:
#   curl -fL https://raw.githubusercontent.com/xmready/setup-debian/main/scripts/setup-desktop.sh | bash -

set -euo pipefail

red="$(tput setaf 1 2>/dev/null || true)"
green="$(tput setaf 2 2>/dev/null || true)"
yellow="$(tput setaf 3 2>/dev/null || true)"
bold="$(tput bold 2>/dev/null || true)"
reset="$(tput sgr0 2>/dev/null || true)"
bel="$(tput bel 2>/dev/null || true)"
readonly red green yellow bold reset bel

success() { local msg="$*"; printf '%s\n' "${green}${bold}success: ${msg}${reset}"; }
info() { local msg="$*"; printf '%s\n' "${yellow}${bold}info: ${msg}${reset}"; }
err() { local msg="$*"; printf '%s\n' "${red}${bold}error: ${msg}${reset}${bel}" >&2; }
die() { err "$@"; exit 1; }

tmp_path='/tmp'
stage_path=''

cleanup() {
  local status=$?

  if [[ -n "$stage_path" ]]; then
    rm -rf -- "$stage_path"
  fi

  if [[ "$status" -eq 0 ]]; then
    rm -f -- "$tmp_path"/setup-*.sh "$tmp_path"/SHA256SUMS_*
  fi
}

main() {
  [[ "$EUID" -ne 0 ]] || die 'run as your normal sudo user, not root'

  sudo --validate || die 'sudo authentication failed'

  remote_url='https://github.com'
  setup_remote_name='xmready/setup-debian'
  version='v2.7.0'
  release_url="${remote_url}/${setup_remote_name}/releases/download/${version}"
  bundle_name="setup-debian-${version}"
  bundle_filename="${bundle_name}.tar.gz"
  sha256sums_filename='SHA256SUMS_DESKTOP'
  sha256sums_path="${tmp_path}/${sha256sums_filename}"
  setup_files=(
    'setup-desktop-apt.sh'
    'setup-desktop-shell.sh'
    'setup-desktop-tor.sh'
    'setup-desktop-signal.sh'
    'setup-desktop-vim.sh'
    'setup-desktop-rclone.sh'
    'setup-desktop-clamav.sh'
    'setup-desktop-ghcup.sh'
    'setup-desktop-kmonad.sh'
    'setup-desktop-flatpak.sh'
    'setup-desktop-incus.sh'
    'setup-desktop-commands.sh'
    'setup-desktop-harden.sh'
    'setup-apt-clean.sh'
  )

  trap cleanup EXIT

  info 'downloading setup files...'

  stage_path="$(mktemp --directory "${tmp_path}/setup-debian.XXXXXXXXXX")" \
    || die 'failed to create a staging directory'

  bundle_path="${stage_path}/${bundle_filename}"
  source_path="${stage_path}/${bundle_name}"

  if [[ ! -f "$sha256sums_path" ]]; then
    curl --fail --location --show-error --silent --output "$sha256sums_path" "${release_url}/${sha256sums_filename}" \
      || die "download failed for ${sha256sums_filename}"
  fi

  curl --fail --location --show-error --silent --output "$bundle_path" "${release_url}/${bundle_filename}" \
    || die "download failed for ${bundle_filename}"

  success 'setup files downloaded'

  info 'verifying checksums...'

  cd "$stage_path" \
    && awk -v name="$bundle_filename" '$2 == name' "$sha256sums_path" \
      | sha256sum --check --quiet --strict \
    || die 'checksum verification failed'

  success 'checksums verified'

  info 'unpacking setup files...'

  tar --extract --gzip --file "$bundle_path" --directory "$stage_path" \
    || die 'failed to unpack setup files'

  success 'setup files unpacked'

  for file in "${setup_files[@]}"; do
    bash "${source_path}/scripts/${file}" "$version" "file://${source_path}" \
      || die "${file} failed"
  done

  sudo shutdown --reboot +10 || die 'system reboot failed'
  info 'SYSTEM WILL REBOOT IN 10 MINUTES'
  exit 0
}

main "$@"
