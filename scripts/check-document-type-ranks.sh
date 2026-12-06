#!/bin/bash
set -euo pipefail
# Rejects a document type without a valid LSHandlerRank in an app Info.plist.
# App Store Connect warns ITMS-90788 (Incomplete Document Type Configuration)
# for every CFBundleDocumentTypes entry that carries no LSHandlerRank.
#
# Usage: scripts/check-document-type-ranks.sh PLIST [PLIST...]
#
# Reads CFBundleDocumentTypes[*].LSHandlerRank. Every entry must carry one of
# Owner, Default, Alternate or None (Apple's LSHandlerRank values). An absent
# CFBundleDocumentTypes array is accepted. Credential-free and offline; needs only plutil.
#
# Exit codes:
#   0  every document type in every file carries a valid LSHandlerRank
#   1  at least one does not; stderr names the file, key path and CFBundleTypeName
#   2  usage error, or a file is missing, unreadable, not a property list or not a dictionary
VALID_RANKS=$'Owner\nDefault\nAlternate\nNone'

usage_error() {
  echo "ERROR: $*" >&2
  exit 2
}

# Prints the element count of CFBundleDocumentTypes, or 0 when the key is absent.
document_type_count() {
  local file="$1" kind
  if ! kind="$(plutil -type CFBundleDocumentTypes "$file" 2>/dev/null)"; then
    echo 0
    return 0
  fi
  [[ "$kind" == "array" ]] \
    || usage_error "$file: CFBundleDocumentTypes is a $kind, expected an array — fix the Info.plist structure"
  plutil -extract CFBundleDocumentTypes raw "$file" || usage_error "$file: cannot count the elements of CFBundleDocumentTypes"
}

check_file() {
  local file="$1" printed count i name rank path found=0
  [[ -f "$file" && -r "$file" ]] || usage_error "$file is missing or unreadable — pass the path of an existing Info.plist"
  plutil -lint -s "$file" >/dev/null 2>&1 \
    || usage_error "$file is not a valid property list — run plutil -lint $file for details"
  printed="$(plutil -p "$file")" || usage_error "$file cannot be printed by plutil -p"
  [[ "${printed:0:1}" == "{" ]] \
    || usage_error "$file is a property list whose root is not a dictionary — pass an Info.plist"
  # check_file runs under `if`, where errexit is off: propagate a read failure as exit 2.
  count="$(document_type_count "$file")" || exit 2
  for ((i = 0; i < count; i++)); do
    name="(no CFBundleTypeName)"
    if plutil -type "CFBundleDocumentTypes.$i.CFBundleTypeName" "$file" >/dev/null 2>&1; then
      name="$(plutil -extract "CFBundleDocumentTypes.$i.CFBundleTypeName" raw "$file")" \
        || usage_error "$file: cannot read CFBundleDocumentTypes.$i.CFBundleTypeName as a string"
    fi
    path="CFBundleDocumentTypes.$i.LSHandlerRank"
    if ! plutil -type "$path" "$file" >/dev/null 2>&1; then
      echo "FAIL: $file: $path is missing for '$name' — add LSHandlerRank (Owner, Default, Alternate or None) to that document type; App Store Connect warns ITMS-90788 without it" >&2
      found=1
      continue
    fi
    rank="$(plutil -extract "$path" raw "$file")" || usage_error "$file: cannot read $path as a string"
    if ! grep -F -x -q -- "$rank" <<<"$VALID_RANKS"; then
      echo "FAIL: $file: $path is '$rank' for '$name' — use one of Owner, Default, Alternate or None" >&2
      found=1
    fi
  done
  return "$found"
}

main() {
  local file status=0
  [[ $# -gt 0 ]] || usage_error "usage: $0 PLIST [PLIST...]"
  for file in "$@"; do
    if check_file "$file"; then
      echo "ok: every document type carries a valid LSHandlerRank in $file"
    else
      status=1
    fi
  done
  return "$status"
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  main "$@"
fi
