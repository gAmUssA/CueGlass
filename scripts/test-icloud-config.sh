#!/bin/bash
set -euo pipefail
# Regression cases run by test-app-store-config.sh against actual built plists.
# Usage: test-icloud-config.sh APPSTORE_PLIST APPSTORE_ENT LOCAL_PLIST LOCAL_ENT OUTPUT_DIR
# Every case invokes the checker's CLI, checks its exact exit code and diagnostic,
# and verifies that a mutation actually differs. No signatures or credentials used.

# Match the diagnostic itself, never a key/field appearing only in an input path.
diagnostic_matches() {
  local err="$1" reason="$2" line file
  shift 2
  while IFS= read -r line; do
    case "$line" in
      'FAIL: '*) line="${line#FAIL: }" ;;
      'ERROR: '*) line="${line#ERROR: }" ;;
      *) continue ;;
    esac
    for file in "$@"; do line="${line#"$file"}"; done
    line="${line#: }"
    [[ "$line" != *"$reason"* ]] || return 0
  done <"$err"
  return 1
}

expect() {
  local label="$1" code="$2" reason="$3" rc=0
  shift 3
  "$checker" "$@" >"$cases/$label.out" 2>"$cases/$label.err" || rc=$?
  if [[ "$rc" != "$code" ]] || ! diagnostic_matches "$cases/$label.err" "$reason" "$2" "$3"; then
    echo "FAIL: $label: expected exit $code naming '$reason', got $rc: $(<"$cases/$label.err")" >&2
    exit 1
  fi
  echo "ok: $label exits $code ($reason)"
}

differs() {
  if cmp -s "$1" "$2"; then
    echo "FAIL: mutation did not change $1" >&2
    exit 1
  fi
}

main() {
  local key path mutation copy value reason expected container label field historical operation mode plist entitlements
  [[ $# == 5 ]] || { echo "usage: $0 APPSTORE_PLIST APPSTORE_ENT LOCAL_PLIST LOCAL_ENT OUTPUT_DIR" >&2; exit 2; }
  local app_plist="$1" app_ent="$2" local_plist="$3" local_ent="$4" cases="$5"
  local checker
  checker="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/check-icloud-config.sh"
  mkdir -p "$cases"

  # Revert each of the three entitlement additions independently, then corrupt its
  # value/type. Accept the real pair after each group, so a checker that always
  # rejects cannot pass. Values are compared literally, including trailing newlines.
  for key in com.apple.developer.icloud-container-identifiers com.apple.developer.ubiquity-container-identifiers com.apple.developer.icloud-services; do
    path="${key//./\\.}"
    for mutation in missing wrong-value wrong-type extra-element newline; do
      copy="$cases/$key-$mutation.entitlements"
      cp "$app_ent" "$copy"
      case "$mutation" in
        missing) plutil -remove "$path" "$copy" ;;
        wrong-value) plutil -replace "$path" -json '["iCloud.wrong.container"]' "$copy" ;;
        wrong-type) plutil -replace "$path" -string iCloud.io.gamov.cueglass "$copy" ;;
        extra-element) plutil -insert "$path.1" -string iCloud.other.container "$copy" ;;
        newline)
          value="$(plutil -extract "$path.0" raw "$copy")"
          # Replace the whole array: plutil -replace on an array index inserts on this host.
          plutil -replace "$path" -json "[\"$value\\n\"]" "$copy"
          ;;
      esac
      differs "$app_ent" "$copy"
      reason="${key##*.}"
      if [[ "$mutation" == wrong-value || "$mutation" == newline ]]; then
        [[ "$(plutil -extract "$path" raw "$copy")" == 1 ]] \
          || { echo "FAIL: $key-$mutation must remain a singleton array" >&2; exit 1; }
        expected=iCloud.io.gamov.cueglass
        [[ "$key" != com.apple.developer.icloud-services ]] || expected=CloudDocuments
        reason="$path.0 must equal '$expected' exactly"
      fi
      expect "$key-$mutation" 1 "$reason" app-store "$app_plist" "$copy"
    done
    "$checker" app-store "$app_plist" "$app_ent"
    copy="$cases/local-$key.entitlements"
    cp "$local_ent" "$copy"
    plutil -insert "$path" -json '["iCloud.io.gamov.cueglass"]' "$copy"
    differs "$local_ent" "$copy"
    expect "local-$key" 1 "$key" local "$local_plist" "$copy"
    "$checker" local "$local_plist" "$local_ent"
  done

  container='NSUbiquitousContainers.iCloud\.io\.gamov\.cueglass'
  for path in CueFlowICloudContainerIdentifier NSUbiquitousContainers "$container" \
    "$container.NSUbiquitousContainerIsDocumentScopePublic" \
    "$container.NSUbiquitousContainerName" "$container.NSUbiquitousContainerSupportedFolderLevels"; do
    label="${path##*.}"
    for mutation in missing wrong-type; do
      copy="$cases/$label-$mutation.plist"
      cp "$app_plist" "$copy"
      if [[ "$mutation" == missing ]]; then
        plutil -remove "$path" "$copy"
      else
        plutil -replace "$path" -integer 42 "$copy"
      fi
      differs "$app_plist" "$copy"
      # Removing the literal container leaves an empty NSUbiquitousContainers map.
      reason="$label"
      [[ "$path" != "$container" ]] || reason=NSUbiquitousContainers
      expect "$label-$mutation" 1 "$reason" app-store "$copy" "$app_ent"
    done
    "$checker" app-store "$app_plist" "$app_ent"
  done

  for field in CueFlowICloudContainerIdentifier NSUbiquitousContainerName NSUbiquitousContainerSupportedFolderLevels; do
    path="$container.$field"
    [[ "$field" != CueFlowICloudContainerIdentifier ]] || path="$field"
    for mutation in wrong-value newline; do
      copy="$cases/$field-$mutation.plist"
      cp "$app_plist" "$copy"
      value=wrong
      if [[ "$mutation" == newline ]]; then
        value="$(plutil -extract "$path" raw "$copy")"$'\n'
      fi
      plutil -replace "$path" -string "$value" "$copy"
      differs "$app_plist" "$copy"
      expect "$field-$mutation" 1 "$field" app-store "$copy" "$app_ent"
    done
  done
  copy="$cases/private-container.plist"
  cp "$app_plist" "$copy"
  plutil -replace "$container.NSUbiquitousContainerIsDocumentScopePublic" -bool NO "$copy"
  differs "$app_plist" "$copy"
  expect private-container 1 NSUbiquitousContainerIsDocumentScopePublic app-store "$copy" "$app_ent"

  for mutation in variable-key wrong-key extra-container; do
    copy="$cases/$mutation.plist"
    cp "$app_plist" "$copy"
    # This reject case deliberately preserves the build-variable text.
    # shellcheck disable=SC2016
    case "$mutation" in
      variable-key) value='{"$(CUEFLOW_ICLOUD_CONTAINER)":{}}' ;;
      wrong-key) value='{"iCloud.wrong.container":{}}' ;;
      extra-container) value='{"iCloud.io.gamov.cueglass":{},"iCloud.other.container":{}}' ;;
    esac
    plutil -replace NSUbiquitousContainers -json "$value" "$copy"
    differs "$app_plist" "$copy"
    expect "$mutation" 1 NSUbiquitousContainers app-store "$copy" "$app_ent"
  done

  for mutation in identifier containers; do
    copy="$cases/local-$mutation.plist"
    cp "$local_plist" "$copy"
    if [[ "$mutation" == identifier ]]; then
      plutil -replace CueFlowICloudContainerIdentifier -string iCloud.io.gamov.cueglass "$copy"
      reason=CueFlowICloudContainerIdentifier
    else
      plutil -insert NSUbiquitousContainers -json '{"iCloud.io.gamov.cueglass":{}}' "$copy"
      reason=NSUbiquitousContainers
    fi
    differs "$local_plist" "$copy"
    expect "local-$mutation" 1 "$reason" local "$copy" "$local_ent"
  done

  # HEAD~ at the start of this task: real pre-iCloud files, pinned so the test keeps
  # exercising history after future commits. Missing history fails; never skips.
  historical=0bd32e183f1cff43d8ec60099468b8fcc7db8578
  git show "$historical:CueFlow/Resources/Info.plist" >"$cases/historical.plist"
  git show "$historical:CueFlow/Resources/CueFlow-AppStore.entitlements" >"$cases/historical.entitlements"
  differs "$app_plist" "$cases/historical.plist"
  differs "$app_ent" "$cases/historical.entitlements"
  expect historical-plist 1 CueFlowICloudContainerIdentifier app-store "$cases/historical.plist" "$app_ent"
  expect historical-entitlements 1 icloud-container-identifiers app-store "$app_plist" "$cases/historical.entitlements"

  # No-verdict cases must exit 2, never count as a semantic rejection or acceptance.
  echo '<plist><dict>' >"$cases/malformed.plist"
  echo '"not a dictionary"' >"$cases/scalar.plist"
  expect missing-file 2 'missing or unreadable' app-store "$cases/nonexistent.plist" "$app_ent"
  expect malformed 2 'not a valid property list' app-store "$cases/malformed.plist" "$app_ent"
  expect scalar-root 2 'not a dictionary' app-store "$cases/scalar.plist" "$app_ent"
  mkdir -p "$cases/bin"
  cat >"$cases/bin/plutil" <<'WRAPPER'
#!/bin/bash
if [[ "$1" == "$FAIL_PLUTIL_OPERATION" ]]; then exit 73; fi
exec /usr/bin/plutil "$@"
WRAPPER
  chmod +x "$cases/bin/plutil"
  for operation in -type -extract -p; do
    for mode in app-store local; do
      plist="$app_plist" entitlements="$app_ent"
      if [[ "$mode" == local ]]; then plist="$local_plist"; entitlements="$local_ent"; fi
      PATH="$cases/bin:$PATH" FAIL_PLUTIL_OPERATION="$operation" \
        expect "query-failure-$mode-$operation" 2 cannot "$mode" "$plist" "$entitlements"
    done
  done
  "$checker" app-store "$app_plist" "$app_ent"
  "$checker" local "$local_plist" "$local_ent"
  echo 'PASS: iCloud configuration regression cases (unsigned inputs only)'
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  main "$@"
fi
