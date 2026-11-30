#!/usr/bin/bash

# Discussion, issues and change requests at:
#   https://github.com/xmready/setup-debian
#
# Purpose:
#   A script to build the release bundle, generate the setup file checksums
#   and sign them with pgp
#
# Usage:
#   Run from a checkout of the release tag, with the signing key in your keyring:
#     ./scripts/sign-checksums.sh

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

main() {
  scripts_path="$(dirname "$(realpath "${BASH_SOURCE[0]}")")"
  tmp_path='/tmp'
  key_fingerprint='31310B484B30ADABE8527D0E17AF13F5D2F5013A'
  setup_files=(
    'setup-desktop.sh'
    'setup-dev.sh'
    'setup-server.sh'
  )
  sha256sums_filenames=(
    'SHA256SUMS_DESKTOP'
    'SHA256SUMS_DEV'
    'SHA256SUMS_SERVER'
  )
  bundle_dirs=(
    'configs'
    'scripts'
    'templates'
  )

  cd "$scripts_path" || die "failed to change working directory to ${scripts_path}"

  repo_path="$(git rev-parse --show-toplevel)" \
    || die 'failed to find the repo root'

  repo_status="$(git status --porcelain)" \
    || die 'failed to get repo status'

  [[ -z "$repo_status" ]] \
    || die 'repo has uncommitted or untracked files, commit them before signing'

  release_version="$(git describe --exact-match --match 'v*.*.*' HEAD 2>/dev/null)" \
    || die 'HEAD has no release tag, check out the release tag before signing'

  for file in "${setup_files[@]}"; do
    [[ "$(grep --count --extended-regexp -- "^[[:space:]]*version='${release_version//./\\.}'$" "$file")" -eq 1 ]] \
      || die "${file} is not set to version ${release_version}"
  done

  gpg --list-secret-keys "$key_fingerprint" > /dev/null \
    || die "private key ${key_fingerprint} not found"

  bundle_name="setup-debian-${release_version}"
  bundle_filename="${bundle_name}.tar.gz"
  release_files=("${setup_files[@]}" "$bundle_filename")

  info "creating ${bundle_filename}..."

  git -C "$repo_path" archive \
      --format=tar.gz \
      --prefix="${bundle_name}/" \
      --output="${tmp_path}/${bundle_filename}" \
      "$release_version" \
      "${bundle_dirs[@]}" \
    || die "failed to create ${bundle_filename}"

  success "${bundle_filename} created"

  info 'copying setup files...'

  cp -- "${setup_files[@]}" "$tmp_path" \
    || die 'failed to copy setup files'

  success "setup files copied to ${tmp_path}"

  cd "$tmp_path" || die "failed to change working directory to ${tmp_path}"

  info 'creating checksums...'

  for i in "${!setup_files[@]}"; do
    sha256sum -- "${setup_files[i]}" "$bundle_filename" > "${sha256sums_filenames[i]}" \
      || die "failed to create ${sha256sums_filenames[i]}"
  done

  success 'checksums created'

  info 'signing checksums...'

  for file in "${sha256sums_filenames[@]}"; do
    gpg \
        --local-user "$key_fingerprint" \
        --detach-sign \
        --armor \
        --yes \
        --output "${file}.sign" \
        "$file" \
      || die "failed to sign ${file}"

    release_files+=("$file" "${file}.sign")
  done

  success 'checksums signed'

  info 'verifying checksums and signatures...'

  for file in "${sha256sums_filenames[@]}"; do
    sha256sum --check --strict "$file" \
      && gpg --verify "${file}.sign" "$file" \
      || die "failed to verify ${file}"
  done

  success 'checksums and signatures verified'

  info "release files to upload from ${tmp_path}:"

  for file in "${release_files[@]}"; do
    info "${reset}  ${file}"
  done
}

main "$@"
