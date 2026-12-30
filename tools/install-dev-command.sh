#!/bin/bash
#
# Installs a `tad` command that runs Tad from this source checkout, without
# packaging the app:
#
#   ./tools/install-dev-command.sh [--force] [directory]
#
# The directory (default: ~/bin) should be on your PATH. The command runs
# whatever was last built here, so build first (see doc/building.md).
set -e

MARKER="# Runs Tad from its source checkout"
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

force=
dir="$HOME/bin"
for arg in "$@"; do
  case "$arg" in
    --force) force=1 ;;
    -*) echo "usage: $0 [--force] [directory]" >&2; exit 1 ;;
    *) dir="$arg" ;;
  esac
done
target="$dir/tad"

# Replace only a command this script wrote, not an installed Tad's:
if [ -e "$target" ] || [ -L "$target" ]; then
  if [ -z "$force" ] && { [ -L "$target" ] || ! grep -qF "$MARKER" "$target"; }; then
    echo "$target exists, and isn't this script's. Use --force to replace it." >&2
    exit 1
  fi
  rm "$target" # (not written through, if it's a link)
fi

mkdir -p "$dir"
{
  printf '#!/bin/bash\n%s (tools/install-dev-command.sh wrote this).\n' "$MARKER"
  printf 'REPO=%q\n' "$REPO"
  cat <<'COMMAND'
if [ ! -f "$REPO/node_modules/electron/path.txt" ] || [ ! -f "$REPO/packages/tad-app/dist/main.bundle.js" ]; then
  echo "tad: $REPO isn't built. Run npm install and npm run build there." >&2
  exit 1
fi
ELECTRON="$REPO/node_modules/electron/dist/$(cat "$REPO/node_modules/electron/path.txt")"

# Tad runs in its own folder here, so the files' paths have to be absolute:
opts=(); files=(); foreground=; stdin=
for arg in "$@"; do
  case "$arg" in
    -) stdin=1 ;;
    -f|--foreground|-h|--help) foreground=1; opts+=("$arg") ;;
    -*) opts+=("$arg") ;;
    /*|*://*) files+=("$arg") ;;
    *) files+=("$PWD/$arg") ;;
  esac
done

# Piped data (some-command | tad, or tad -) is saved to a file:
if [ -n "$stdin" ] || { [ ${#files[@]} -eq 0 ] && [ -z "$foreground" ] && [ -p /dev/stdin ]; }; then
  saved="$(mktemp -d "${TMPDIR:-/tmp}/tad-XXXXXX")/stdin"
  cat > "$saved"
  files+=("$saved")
fi

cd "$REPO/packages/tad-app" || exit 1
# The options go before the ".": after it, Tad misreads them.
if [ -n "$foreground" ]; then
  exec "$ELECTRON" "${opts[@]}" . "${files[@]}" </dev/null
fi
nohup "$ELECTRON" "${opts[@]}" . "${files[@]}" </dev/null >/dev/null 2>&1 &
COMMAND
} > "$target"
chmod +x "$target"
echo "Installed $target, which runs Tad from $REPO"

case ":$PATH:" in
  *":$dir:"*) ;;
  *) echo "$dir isn't on your PATH: add it to use the tad command." ;;
esac
