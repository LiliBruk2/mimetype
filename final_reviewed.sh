#!/usr/bin/env bash
set -euo pipefail
IFS=$'\n\t'

recursive=false
verbose=false
success_count=0
fail_count=0

print_usage() {
  cat <<EOF
Usage: ${0##*/} [-r] [-v] [-h] file_or_dir [file_or_dir...]
  -r    Recursively process directories.
  -v    Verbose mode: show each file being processed and warnings.
  -h    Show this help message and exit.

Supported formats:
  - gzip (.gz)
  - bzip2 (.bz2)
  - zip (.zip)
  - compress (.Z)
  - tar (.tar)
Note: File extensions are ignored; detection is based on 'file' output.
EOF
}

check_required_commands() {
  local -a missing_cmds=()
  for cmd in file tar gzip bzip2 unzip uncompress; do
    command -v "$cmd" >/dev/null 2>&1 || missing_cmds+=("$cmd")
  done
  if (( ${#missing_cmds[@]} > 0 )); then
    echo "Missing required commands: ${missing_cmds[*]}" >&2
    exit 1
  fi
}

unpack_file() {
  local file="$1"
  local mime
  mime=$(file --mime-type -b "$file")
  [[ "$verbose" == true ]] && echo "Processing: $file (MIME: $mime)"

  case "$mime" in
    application/gzip)
      if [[ "$file" == *.tar.gz || "$file" == *.tgz ]]; then
        tar -xzf "$file" && ((success_count++)) || ((fail_count++))
      else
        gunzip -k "$file" 2>/dev/null && ((success_count++)) || ((fail_count++))
      fi
      ;;
    application/x-bzip2)
      if [[ "$file" == *.tar.bz2 ]]; then
        tar -xjf "$file" && ((success_count++)) || ((fail_count++))
      else
        bunzip2 -kc "$file" > "${file%.bz2}" 2>/dev/null && ((success_count++)) || ((fail_count++))
      fi
      ;;
    application/x-tar)
      tar -xf "$file" && ((success_count++)) || ((fail_count++))
      ;;
    application/zip)
      unzip -o "$file" > /dev/null && ((success_count++)) || ((fail_count++))
      ;;
    application/x-compress)
      uncompress "$file" 2>/dev/null && ((success_count++)) || ((fail_count++))
      ;;
    *)
      [[ "$verbose" == true ]] && echo "Unsupported file type: $mime"
      ((fail_count++))
      ;;
  esac
}

process_path() {
  local path="$1"
  if [[ -f "$path" ]]; then
    unpack_file "$path"
  elif [[ -d "$path" && "$recursive" == true ]]; then
    while IFS= read -r -d '' file; do
      [[ -f "$file" ]] && unpack_file "$file"
    done < <(find "$path" -type f -print0)
  elif [[ -d "$path" ]]; then
    [[ "$verbose" == true ]] && echo "Skipping directory (use -r to recurse): $path"
  else
    echo "Skipping invalid path: $path"
  fi
}

main() {
  check_required_commands
  while [[ $# -gt 0 ]]; do
    process_path "$1"
    shift
  done
  echo "Successfully unpacked: $success_count"
  echo "Failed to unpack: $fail_count"
}

while getopts ":rvh" opt; do
  case $opt in
    r) recursive=true ;;
    v) verbose=true ;;
    h) print_usage; exit 0 ;;
    \?) echo "Unknown option: -$OPTARG" >&2; print_usage >&2; exit 1 ;;
  esac
done
shift $((OPTIND -1))

[[ $# -eq 0 ]] && { print_usage >&2; exit 1; }

main "$@"
