#!/usr/bin/env bash
# Clone the sibling application repos into the side-by-side layout this compose
# expects, then prepare the .env. Run from inside the OA-Cloud-Deploy/ directory.
#
# Run as your normal user (NOT with sudo): the clone uses your `gh`/git
# credentials, and sudo would look for root's instead and fail to auth.
set -euo pipefail

if [ "${EUID:-$(id -u)}" -eq 0 ] && [ -z "${ALLOW_ROOT:-}" ]; then
  echo "✗ Don't run bootstrap.sh with sudo — it needs your GitHub credentials." >&2
  echo "  Re-run as your normal user (set ALLOW_ROOT=1 to override)." >&2
  exit 1
fi

cd "$(dirname "$0")/.."   # parent dir that holds all the repos

# Repos are private, so clone over an authenticated channel. By default we use
# `gh` (the GitHub CLI), which picks up the auth you already set up on this host
# — no SSH key registration required. Set BACKEND_URL/FRONTEND_URL to force a
# specific git remote instead.
#
# Backend (also provides the prediction service + iot-ingest worker).
BACKEND_REPO="${BACKEND_REPO:-inokron-doo/OA-Cloud-Backend}"
BACKEND_BRANCH="${BACKEND_BRANCH:-main}"

# Frontend (Vite + React SPA, served by nginx).
FRONTEND_REPO="${FRONTEND_REPO:-inokron-doo/OA-Cloud-Frontend}"
FRONTEND_BRANCH="${FRONTEND_BRANCH:-main}"

clone_if_missing() {
  local repo="$1" dir="$2" branch="$3" url="${4:-}"
  if [ -d "$dir/.git" ]; then
    echo "✓ $dir already present — skipping"
    return
  fi
  echo "→ cloning $dir ($branch)"
  if [ -n "$url" ]; then
    git clone -b "$branch" "$url" "$dir"
  elif command -v gh >/dev/null 2>&1; then
    gh repo clone "$repo" "$dir" -- -b "$branch"
  else
    # No gh CLI — fall back to HTTPS (prompts for credentials if private).
    git clone -b "$branch" "https://github.com/$repo.git" "$dir"
  fi
}

clone_if_missing "$BACKEND_REPO" "OA-Cloud-Backend" "$BACKEND_BRANCH" "${BACKEND_URL:-}"
clone_if_missing "$FRONTEND_REPO" "OA-Cloud-Frontend" "$FRONTEND_BRANCH" "${FRONTEND_URL:-}"

cd OA-Cloud-Deploy
if [ ! -f .env ]; then
  cp .env.example .env
  echo "→ created .env from .env.example — edit it and fill in secrets"
fi

echo
echo "Next:  edit OA-Cloud-Deploy/.env, then:  docker compose up --build"
