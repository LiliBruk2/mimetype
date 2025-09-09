#!/usr/bin/env bash
set -uo pipefail
IFS=$'\n\t'

# Flags & counters
r=false; v=false; no_clobber=false; safe_mode=false
dest=""  # default: dirname of each archive
success=0; fail=0; ignored=0

usage(){
  cat <<EOF
Usage: ${0##*/} [-r] [-v] [-n] [-d <dest>] [--safe] <file|dir> [more...]
  -r           Recurse into directories
  -v           Verbose output
  -n           No clobber (keep old files): tar --keep-old-files, unzip -n
  -d <dest>    Destination directory for extraction (created if missing)
  --safe       Validate archive paths to guard against ZipSlip/path traversal
  -h           Show this help and exit
Supported: tar, tar.gz/tgz, tar.bz2, tar.xz, tar.Z, zip,
           gz/bz2/xz/Z (single files)
EOF
  exit 1
}

# Parse flags
args=()
while (( $# )); do
  case "$1" in
    -r) r=true ;;
    -v) v=true ;;
    -n) no_clobber=true ;;
    -d) shift; [[ $# -gt 0 ]] || usage; dest="$1" ;;
    --safe) safe_mode=true ;;
    -h|--help) usage ;;
    --) shift; break ;;
    -*) usage ;;
    *) args+=("$1") ;;
  esac
  shift || true
done
while (( $# )); do args+=("$1"); shift; done
((${#args[@]})) || usage

# Dependencies
need(){ command -v "$1" >/dev/null 2>&1 || { echo "Error: '$1' not found." >&2; exit 1; }; }
have(){ command -v "$1" >/dev/null 2>&1; }
for c in file tar unzip; do need "$c"; done
# For .Z we need either 'uncompress' or 'gzip' (with -S .Z)
if ! have uncompress && ! have gzip; then
  echo "Error: need 'uncompress' or 'gzip' for .Z support." >&2; exit 1
fi
# For single-file gz/bz2/xz fallback:
if ! have gzip; then echo "Error: 'gzip' required for .gz fallback." >&2; exit 1; fi
have bzip2 || have bunzip2 || { echo "Error: 'bzip2' (or bunzip2) required for .bz2 fallback." >&2; exit 1; }
have xz || have unxz   || { echo "Error: 'xz' (or unxz) required for .xz fallback." >&2; exit 1; }

# Prepare destination if provided
if [[ -n "$dest" ]]; then
  mkdir -p "$dest" || { echo "Error: cannot create dest '$dest'." >&2; exit 1; }
fi

# MIME helpers
is_mime(){ file -b --mime-type "$1" | grep -qE "$2"; }
is_tar_like(){ is_mime "$1" 'application/(x-)?(tar|gzip|x-bzip2|x-xz)'; }
is_zip(){ is_mime "$1" 'application/zip'; }
is_Z(){ is_mime "$1" 'application/x-compress'; }   # .Z

# No-clobber switches
tar_nc=()
unzip_nc=()
$no_clobber && tar_nc+=(--keep-old-files) && unzip_nc+=(-n) || unzip_nc+=(-o)

# Safe derive output path for single-file decompressors
derive_out(){
  local f="$1" to="${2:-$(dirname "$f")}" base="${f%.*}"
  local name="$(basename "$base")"
  local out="${to}/${name}"
  if $no_clobber && [[ -e "$out" ]]; then
    local i=1
    while [[ -e "${out}_$i" ]]; do ((i++)); done
    out="${out}_$i"
  fi
  printf '%s' "$out"
}

# ZipSlip guards (only if --safe). Return 0 if SAFE, 1 if UNSAFE.
guard_tar(){ tar -tf "$1" | awk '/^\/|(^|\/)\.\.(\/|$)/ {bad=1} END{ exit bad }'; }
guard_zip(){ unzip -Z1 "$1" | awk '/^\/|(^|\/)\.\.(\/|$)/ {bad=1} END{ exit bad }'; }

# Extractors
unpack_tarish(){
  local f="$1" to="${2:-$(dirname "$f")}"
  $v && echo "Unpacking $(basename "$f") -> $to"
  if $safe_mode && ! guard_tar "$f"; then
    $v && echo "Unsafe paths in $(basename "$f")"; return 1
  fi
