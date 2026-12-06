#!/bin/bash
set -euo pipefail
# Rejects a placeholder document type identifier in an app Info.plist (ADR 0017).
# App Store Connect refuses any identifier starting with com.example. (error 90847).
#
# Usage: scripts/check-document-type-identifiers.sh PLIST [PLIST...]
#
# Reads, case-insensitively:
#   CFBundleDocumentTypes[*].LSItemContentTypes[*]
#   UTExportedTypeDeclarations[*].UTTypeIdentifier
#   UTImportedTypeDeclarations[*].UTTypeIdentifier
# An absent key is accepted. Credential-free and offline; needs only plutil.
#
# Exit codes:
#   0  every file is free of com.example. identifiers at those key paths
#   1  at least one file holds one; stderr names the file, key path and identifier
#   2  usage error, or a file is missing, unreadable, not a property list or not a dictionary
FORBIDDEN_PREFIX="com.example."

usage_error() {
  echo "ERROR: $*" >&2
  exit 2
}

# Prints the element count of the array at a key path, or 0 when the key is absent.
array_count() {
  local file="$1" path="$2" kind
  if ! kind="$(plutil -type "$path" "$file" 2>/dev/null)"; then
    echo 0
    return 0
  fi
  [[ "$kind" == "array" ]] \
    || usage_error "$file: $path is a $kind, expected an array — fix the Info.plist structure"
  plutil -extract "$path" raw "$file" || usage_error "$file: cannot count the elements of $path"
}

# Prints "keypath<TAB>identifier" for every identifier the check reads.
# Runs in a command substitution, where errexit does not apply: every failure exits 2 explicitly.
identifiers() {
  local file="$1" types items i j path value key
  types="$(array_count "$file" CFBundleDocumentTypes)" || exit 2
  for ((i = 0; i < types; i++)); do
    items="$(array_count "$file" "CFBundleDocumentTypes.$i.LSItemContentTypes")" || exit 2
    for ((j = 0; j < items; j++)); do
      path="CFBundleDocumentTypes.$i.LSItemContentTypes.$j"
      value="$(plutil -extract "$path" raw "$file")" || usage_error "$file: cannot read $path as a string"
      printf '%s\t%s\n' "$path" "$value"
    done
  done
  for key in UTExportedTypeDeclarations UTImportedTypeDeclarations; do
    types="$(array_count "$file" "$key")" || exit 2
    for ((i = 0; i < types; i++)); do
      path="$key.$i.UTTypeIdentifier"
      if plutil -type "$path" "$file" >/dev/null 2>&1; then
        value="$(plutil -extract "$path" raw "$file")" || usage_error "$file: cannot read $path as a string"
        printf '%s\t%s\n' "$path" "$value"
      fi
    done
  done
}

check_file() {
  local file="$1" listing path value printed found=0
  [[ -f "$file" && -r "$file" ]] || usage_error "$file is missing or unreadable — pass the path of an existing Info.plist"
  plutil -lint -s "$file" >/dev/null 2>&1 \
    || usage_error "$file is not a valid property list — run plutil -lint $file for details"
  printed="$(plutil -p "$file")" || usage_error "$file cannot be printed by plutil -p"
  [[ "${printed:0:1}" == "{" ]] \
    || usage_error "$file is a property list whose root is not a dictionary — pass an Info.plist"
  # check_file runs under `if`, where errexit is off: propagate a read failure as exit 2.
  listing="$(identifiers "$file")" || exit 2
  while IFS=$'\t' read -r path value; do
    [[ -n "$path" ]] || continue
    if [[ "$(tr '[:upper:]' '[:lower:]' <<<"$value")" == "$FORBIDDEN_PREFIX"* ]]; then
      echo "FAIL: $file: $path is $value — identifiers starting with $FORBIDDEN_PREFIX are rejected by App Store Connect (error 90847); use the io.gamov.cueglass prefix (ADR 0017)" >&2
      found=1
    fi
  done <<<"$listing"
  return "$found"
}

main() {
  local file status=0
  [[ $# -gt 0 ]] || usage_error "usage: $0 PLIST [PLIST...]"
  for file in "$@"; do
    if check_file "$file"; then
      echo "ok: no $FORBIDDEN_PREFIX document type identifier in $file"
    else
      status=1
    fi
  done
  return "$status"
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  main "$@"
fi
