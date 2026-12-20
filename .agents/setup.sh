#!/usr/bin/env bash
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

run_root() {
  if [ "$(id -u)" -eq 0 ]; then
    "$@"
  elif command -v sudo >/dev/null 2>&1; then
    sudo "$@"
  else
    return 1
  fi
}

if ! command -v node >/dev/null 2>&1; then
  echo "Error: Node.js is required to run and check Antigravity plugin sidecars." >&2
  exit 1
fi
echo "Using Node.js $(node --version)"

if ! command -v shellcheck >/dev/null 2>&1; then
  if command -v apt-get >/dev/null 2>&1; then
    echo "Installing shellcheck..."
    run_root env DEBIAN_FRONTEND=noninteractive apt-get update -qq
    run_root env DEBIAN_FRONTEND=noninteractive apt-get install -y -qq --no-install-recommends shellcheck
  fi
fi

# Install dependencies for any plugin/sidecar package.json that declares them.
while IFS= read -r -d '' pkg_file; do
  pkg_dir="$(dirname "$pkg_file")"
  has_deps="$(node -e '
    const fs = require("node:fs");
    const pkg = JSON.parse(fs.readFileSync(process.argv[1], "utf8"));
    const count =
      Object.keys(pkg.dependencies || {}).length +
      Object.keys(pkg.devDependencies || {}).length;
    process.stdout.write(count > 0 ? "1" : "0");
  ' "$pkg_file")"

  if [ "$has_deps" = "1" ]; then
    echo "Installing npm dependencies in $pkg_dir..."
    if [ -f "$pkg_dir/package-lock.json" ]; then
      npm --prefix "$pkg_dir" ci --no-audit --no-fund
    else
      npm --prefix "$pkg_dir" install --no-audit --no-fund
    fi
  fi
done < <(find "$REPO_ROOT/plugins" -maxdepth 4 -name 'package.json' -not -path '*/node_modules/*' -print0)

# Verify installer script and list available plugins without mutating ~/.gemini.
bash "$REPO_ROOT/install.sh" --list
echo "antigravity-extensions environment setup complete."
