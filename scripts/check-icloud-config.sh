#!/bin/bash
set -euo pipefail
# Usage: scripts/check-icloud-config.sh app-store|local BUILT_INFO_PLIST ENTITLEMENTS
# Offline, plutil-only check of processed Info.plist and CODE_SIGN_ENTITLEMENTS.
# Unsigned builds have no embedded entitlements; this does NOT verify a signature,
# provisioning profile, registered container, or sync. ADR 0018 is proposed.
# Exit 0: matches; 1: configuration mismatch (file/key named on stderr);
# 2: usage, missing/malformed input, or failed plutil query (no verdict).

error() { echo "ERROR: $*" >&2; exit 2; }
mismatch() { echo "FAIL: $*" >&2; exit 1; }

dictionary() {
  local file="$1" path="$2" xml
  if [[ -z "$path" ]]; then
    PRINTED="$(plutil -p "$file")" || error "$file: cannot print dictionary"
  else
    xml="$(plutil -extract "$path" xml1 -o - "$file")" || error "$file: cannot read $path"
    PRINTED="$(plutil -p - <<<"$xml")" || error "$file: cannot print $path"
  fi
  [[ "${PRINTED:0:1}" == "{" ]] || error "$file: $path is not a dictionary"
}

lists_key() { [[ $'\n'"$PRINTED" == *$'\n  "'"$1"'" => '* ]]; }

require_type() {
  local file="$1" parent="$2" key="$3" expected="$4" kind
  dictionary "$file" "$parent"
  lists_key "$key" || mismatch "$file: ${parent:+$parent.}$key is missing"
  # plutil key paths escape dots in a literal dictionary key.
  KEY_PATH="${parent:+$parent.}${key//./\\.}"
  kind="$(plutil -type "$KEY_PATH" "$file")" || error "$file: cannot read type of $KEY_PATH"
  [[ "$kind" == "$expected" ]] || mismatch "$file: $KEY_PATH has type $kind, expected $expected"
}

exact_raw() {
  local file="$1" path="$2" expected="$3" out
  # Preserve trailing newlines in values; plutil itself appends one newline.
  out="$(plutil -extract "$path" raw -o - "$file" && printf x)" || error "$file: cannot read $path"
  out="${out%x}"
  [[ "$out" == *$'\n' ]] || error "$file: unexpected raw output for $path"
  [[ "${out%$'\n'}" == "$expected" ]] || mismatch "$file: $path must equal '$expected' exactly"
}

scalar() {
  require_type "$1" "$2" "$3" "$4"
  exact_raw "$1" "$KEY_PATH" "$5"
}

single_string_array() {
  local file="$1" key="$2" expected="$3" path kind
  require_type "$file" '' "$key" array
  path="$KEY_PATH"
  exact_raw "$file" "$path" 1
  kind="$(plutil -type "$path.0" "$file")" || error "$file: cannot read type of $path.0"
  [[ "$kind" == string ]] || mismatch "$file: $path.0 must be a string"
  exact_raw "$file" "$path.0" "$expected"
}

absent() {
  local file="$1" key="$2"
  dictionary "$file" ''
  if lists_key "$key"; then
    mismatch "$file: $key must be absent in Local configurations"
  fi
}

main() {
  [[ $# == 3 ]] || error "usage: $0 app-store|local BUILT_INFO_PLIST ENTITLEMENTS"
  local mode="$1" plist="$2" entitlements="$3" file key container_path
  case "$mode" in app-store | local) ;; *) error "unknown mode: $mode" ;; esac
  for file in "$plist" "$entitlements"; do
    [[ -f "$file" && -r "$file" ]] || error "$file is missing or unreadable"
    plutil -lint -s "$file" >/dev/null 2>&1 || error "$file is not a valid property list"
    dictionary "$file" ''
  done
  if [[ "$mode" == local ]]; then
    scalar "$plist" '' CueFlowICloudContainerIdentifier string ''
    absent "$plist" NSUbiquitousContainers
    for key in com.apple.developer.icloud-container-identifiers com.apple.developer.ubiquity-container-identifiers com.apple.developer.icloud-services; do
      absent "$entitlements" "$key"
    done
  else
    # Intentionally literal, independent of build settings and the input files.
    single_string_array "$entitlements" com.apple.developer.icloud-container-identifiers iCloud.io.gamov.cueglass
    single_string_array "$entitlements" com.apple.developer.ubiquity-container-identifiers iCloud.io.gamov.cueglass
    single_string_array "$entitlements" com.apple.developer.icloud-services CloudDocuments
    scalar "$plist" '' CueFlowICloudContainerIdentifier string iCloud.io.gamov.cueglass
    require_type "$plist" '' NSUbiquitousContainers dictionary
    exact_raw "$plist" NSUbiquitousContainers iCloud.io.gamov.cueglass
    require_type "$plist" NSUbiquitousContainers iCloud.io.gamov.cueglass dictionary
    container_path="$KEY_PATH"
    scalar "$plist" "$container_path" NSUbiquitousContainerIsDocumentScopePublic bool true
    scalar "$plist" "$container_path" NSUbiquitousContainerName string CueGlass
    scalar "$plist" "$container_path" NSUbiquitousContainerSupportedFolderLevels string Any
  fi
  echo "ok: $mode iCloud configuration: $plist and $entitlements"
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  main "$@"
fi
