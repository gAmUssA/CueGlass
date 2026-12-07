#!/bin/bash
set -euo pipefail
# Rejects a document type without a valid LSHandlerRank in an app Info.plist.
# App Store Connect warns ITMS-90788 (Incomplete Document Type Configuration)
# for every CFBundleDocumentTypes entry that carries no LSHandlerRank.
#
# Usage: scripts/check-document-type-ranks.sh PLIST [PLIST...]
#
# Reads CFBundleDocumentTypes[*].LSHandlerRank. Every entry must carry a string
# exactly equal to Owner, Default, Alternate or None (Apple's LSHandlerRank values):
# no other type, no surrounding whitespace, no extra lines. An absent
# CFBundleDocumentTypes array is accepted. A key counts as absent only when the
# successfully printed dictionary does not list it; a failed plutil query is an error,
# never an absence. Credential-free and offline; needs only plutil.
#
# Exit codes:
#   0  every document type in every file carries a valid LSHandlerRank
#   1  at least one does not; stderr names the file, key path and CFBundleTypeName
#   2  usage error, a file is missing, unreadable, not a property list or not a dictionary,
#      or a plutil query on it failed (no verdict)

usage_error() {
  echo "ERROR: $*" >&2
  exit 2
}

# Succeeds when the plutil -p listing of a dictionary names KEY at its top level.
lists_key() {
  local printed="$1" key="$2"
  [[ $'\n'"$printed" == *$'\n  "'"$key"'" => '* ]]
}

# Prints the plutil type of a key path that the dictionary listing shows is present.
# Called in a command substitution: a failed query exits 2 from the subshell.
present_type() {
  local file="$1" path="$2"
  plutil -type "$path" "$file" \
    || usage_error "$file: plutil could not read the type of $path, which the file lists — rerun plutil -type $path $file for details"
}

# Sets EXACT_STRING to the complete string at a key path, trailing newlines included.
# plutil -extract raw appends exactly one newline; a sentinel keeps the value's own.
read_exact_string() {
  local file="$1" path="$2" out
  out="$(plutil -extract "$path" raw -o - "$file" && printf x)" \
    || usage_error "$file: plutil could not read $path as a string — rerun plutil -extract $path raw $file for details"
  out="${out%x}"
  [[ "$out" == *$'\n' ]] || usage_error "$file: unexpected plutil -extract raw output for $path (no trailing newline)"
  EXACT_STRING="${out%$'\n'}"
}

check_file() {
  local file="$1" printed kind count i entry entry_printed name rank path found=0
  [[ -f "$file" && -r "$file" ]] || usage_error "$file is missing or unreadable — pass the path of an existing Info.plist"
  plutil -lint -s "$file" >/dev/null 2>&1 \
    || usage_error "$file is not a valid property list — run plutil -lint $file for details"
  printed="$(plutil -p "$file")" || usage_error "$file cannot be printed by plutil -p"
  [[ "${printed:0:1}" == "{" ]] \
    || usage_error "$file is a property list whose root is not a dictionary — pass an Info.plist"
  lists_key "$printed" CFBundleDocumentTypes || return 0
  # check_file runs under `if`, where errexit is off: propagate a read failure as exit 2.
  kind="$(present_type "$file" CFBundleDocumentTypes)" || exit 2
  [[ "$kind" == "array" ]] \
    || usage_error "$file: CFBundleDocumentTypes is a $kind, expected an array — fix the Info.plist structure"
  count="$(plutil -extract CFBundleDocumentTypes raw -o - "$file")" \
    || usage_error "$file: cannot count the elements of CFBundleDocumentTypes"
  [[ "$count" =~ ^[0-9]+$ ]] || usage_error "$file: unexpected element count '$count' for CFBundleDocumentTypes"
  for ((i = 0; i < count; i++)); do
    entry="$(plutil -extract "CFBundleDocumentTypes.$i" xml1 -o - "$file")" \
      || usage_error "$file: cannot read CFBundleDocumentTypes.$i"
    entry_printed="$(plutil -p - <<<"$entry")" || usage_error "$file: cannot print CFBundleDocumentTypes.$i"
    [[ "${entry_printed:0:1}" == "{" ]] \
      || usage_error "$file: CFBundleDocumentTypes.$i is not a dictionary — fix the Info.plist structure"
    name="(no CFBundleTypeName)"
    if lists_key "$entry_printed" CFBundleTypeName; then
      kind="$(present_type "$file" "CFBundleDocumentTypes.$i.CFBundleTypeName")" || exit 2
      if [[ "$kind" == "string" ]]; then
        read_exact_string "$file" "CFBundleDocumentTypes.$i.CFBundleTypeName"
        name="$EXACT_STRING"
      else
        name="(CFBundleTypeName is a $kind)"
      fi
    fi
    path="CFBundleDocumentTypes.$i.LSHandlerRank"
    if ! lists_key "$entry_printed" LSHandlerRank; then
      echo "FAIL: $file: $path is missing for '$name' — add LSHandlerRank (Owner, Default, Alternate or None) to that document type; App Store Connect warns ITMS-90788 without it" >&2
      found=1
      continue
    fi
    kind="$(present_type "$file" "$path")" || exit 2
    if [[ "$kind" != "string" ]]; then
      echo "FAIL: $file: $path is a $kind for '$name' — use a string: Owner, Default, Alternate or None" >&2
      found=1
      continue
    fi
    read_exact_string "$file" "$path"
    rank="$EXACT_STRING"
    case "$rank" in
      Owner | Default | Alternate | None) ;;
      *)
        echo "FAIL: $file: $path is '$rank' for '$name' — use exactly one of Owner, Default, Alternate or None" >&2
        found=1
        ;;
    esac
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
