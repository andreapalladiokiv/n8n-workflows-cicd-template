#!/usr/bin/env bash
# One-time local setup: git repo, hooks, .env with a generated encryption key.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

if [ ! -d .git ]; then
  git init -q
  echo "✓ initialized git repository"
fi

git config core.hooksPath .githooks
echo "✓ git hooksPath -> .githooks"

chmod +x .githooks/* bin/* 2>/dev/null || true

# Install the n8n-sync engine from GitHub Packages (npm: @andreapalladiokiv/n8n-sync).
# GitHub Packages requires a token even for PUBLIC packages — any GitHub account's own
# PAT with the read:packages scope works, no collaborator access on the repo needed.
# Prompt for one interactively if it's missing; persist to ~/.npmrc so future installs
# (in this repo or any other using the scope) don't ask again.
if [ -z "${NODE_AUTH_TOKEN:-}" ] && ! grep -qs 'npm.pkg.github.com' "${HOME}/.npmrc" 2>/dev/null; then
  if [ -t 0 ]; then
    echo ""
    echo "n8n-sync (@andreapalladiokiv/n8n-sync) installs from GitHub Packages, which needs a"
    echo "token even though the package is public. Create one (read:packages scope) at:"
    echo "  https://github.com/settings/tokens/new?scopes=read:packages&description=n8n-sync"
    read -rsp "Paste the token (or press Enter to skip): " NODE_AUTH_TOKEN
    echo ""
    if [ -n "$NODE_AUTH_TOKEN" ]; then
      printf '//npm.pkg.github.com/:_authToken=%s\n' "$NODE_AUTH_TOKEN" >> "${HOME}/.npmrc"
      chmod 600 "${HOME}/.npmrc" 2>/dev/null || true
      export NODE_AUTH_TOKEN
      echo "✓ token saved to ~/.npmrc (covers all npm.pkg.github.com installs, not just this repo)"
    fi
  else
    echo "• non-interactive shell — set NODE_AUTH_TOKEN (a read:packages PAT) and re-run"
  fi
fi

if [ -n "${NODE_AUTH_TOKEN:-}" ] || grep -qs 'npm.pkg.github.com' "${HOME}/.npmrc" 2>/dev/null; then
  npm install --no-audit --no-fund && echo "✓ n8n-sync installed (@andreapalladiokiv/n8n-sync)"
else
  echo "• skipped — set NODE_AUTH_TOKEN (a read:packages PAT), then run 'npm install' to get n8n-sync"
fi

# --- mergiraf: structured JSON merge driver, pinned & vendored into ./.bin ---
# Fetched per-clone so it does NOT depend on a globally installed mergiraf
# (no brew/cargo). If unavailable, workflow merges fall back to git's line merge.
MERGIRAF_VERSION="0.17.0"
MERGIRAF_BIN=""
install_mergiraf() {
  local os arch target ext binname url tmp
  os="$(uname -s)"; arch="$(uname -m)"
  case "$arch" in x86_64|amd64) arch=x86_64 ;; arm64|aarch64) arch=aarch64 ;; esac
  case "$os" in
    Linux)                target="${arch}-unknown-linux-gnu"; ext="tar.gz"; binname="mergiraf" ;;
    Darwin)               target="${arch}-apple-darwin";      ext="tar.gz"; binname="mergiraf" ;;
    MINGW*|MSYS*|CYGWIN*) target="x86_64-pc-windows-gnu";      ext="zip";    binname="mergiraf.exe" ;;
    *) echo "⚠ mergiraf: unsupported OS '$os' — install manually"; return 1 ;;
  esac
  MERGIRAF_BIN="$ROOT/.bin/$binname"
  if [ -x "$MERGIRAF_BIN" ] && "$MERGIRAF_BIN" --version 2>/dev/null | grep -q "$MERGIRAF_VERSION"; then return 0; fi
  command -v curl >/dev/null 2>&1 || { echo "⚠ curl required to fetch mergiraf"; return 1; }
  url="https://codeberg.org/mergiraf/mergiraf/releases/download/v${MERGIRAF_VERSION}/mergiraf_${target}.${ext}"
  mkdir -p "$ROOT/.bin"
  echo "  downloading mergiraf ${MERGIRAF_VERSION} (${target}) ..."
  if [ "$ext" = "tar.gz" ]; then
    curl -fsSL "$url" | tar -xz -C "$ROOT/.bin" "$binname" || return 1
  else
    # Windows .zip — try unzip, then bsdtar (Win10+ `tar`), then PowerShell.
    tmp="$ROOT/.bin/mergiraf.zip"
    curl -fsSL "$url" -o "$tmp" || return 1
    if command -v unzip >/dev/null 2>&1; then unzip -o -q "$tmp" "$binname" -d "$ROOT/.bin"
    elif tar -xf "$tmp" -C "$ROOT/.bin" "$binname" 2>/dev/null; then :
    elif command -v powershell.exe >/dev/null 2>&1 && command -v cygpath >/dev/null 2>&1; then
      powershell.exe -NoProfile -Command "Expand-Archive -Force '$(cygpath -w "$tmp")' '$(cygpath -w "$ROOT/.bin")'" >/dev/null
    else echo "⚠ need unzip, tar, or powershell to extract mergiraf"; rm -f "$tmp"; return 1; fi
    rm -f "$tmp"
  fi
  chmod +x "$MERGIRAF_BIN" 2>/dev/null || true
}
if install_mergiraf; then
  git config merge.mergiraf.name "mergiraf structured JSON merge"
  git config merge.mergiraf.driver "\"$MERGIRAF_BIN\" merge --git %O %A %B -p %P -l %L"
  echo "✓ mergiraf vendored in ./.bin + merge driver registered"
else
  echo "• mergiraf not installed — workflow merges use git's line-based merge"
fi

if [ ! -f .env ]; then
  cp .env.example .env
  key="$(openssl rand -hex 16 2>/dev/null || head -c 16 /dev/urandom | od -An -tx1 | tr -d ' \n')"
  # Portable in-place edit (GNU & BSD sed).
  if sed --version >/dev/null 2>&1; then
    sed -i "s/^N8N_ENCRYPTION_KEY=.*/N8N_ENCRYPTION_KEY=${key}/" .env
  else
    sed -i '' "s/^N8N_ENCRYPTION_KEY=.*/N8N_ENCRYPTION_KEY=${key}/" .env
  fi
  echo "✓ created .env with a generated N8N_ENCRYPTION_KEY"
else
  echo "• .env already exists — left untouched"
fi

mkdir -p workflows
echo ""
echo "Setup complete. Next steps:"
echo "  make up        # start n8n + postgres   ->  http://localhost:5678"
echo "  make export    # save UI workflows to ./workflows/ before committing"
echo "  make import    # load ./workflows/ into n8n after a pull/merge"
