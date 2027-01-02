#!/usr/bin/env bash
# Create the two forks on GitHub and push the trollminus branch. Needs a PAT with repo scope.
#   export GITHUB_TOKEN=ghp_xxx        (classic PAT: repo scope)
#   ./scripts/fork_and_push.sh
set -euo pipefail
: "${GITHUB_TOKEN:?set GITHUB_TOKEN to a GitHub PAT with repo scope}"
OWNER="${GITHUB_OWNER:-emirex564-cyber}"
API=https://api.github.com
ROOT="$(cd "$(dirname "$0")/.." && pwd)"

fork_repo() {
  local upstream="$1" localdir="$2" branch="$3"
  echo "== fork $upstream -> $OWNER/${upstream#*/}"
  curl -fsS -X POST -H "Authorization: Bearer $GITHUB_TOKEN" -H "Accept: application/vnd.github+json" \
    "$API/repos/$upstream/forks" >/dev/null || echo "(fork already exists, continuing)"
  sleep 3
  cd "$localdir"
  git remote remove fork 2>/dev/null || true
  git remote add fork "https://x-access-token:$GITHUB_TOKEN@github.com/$OWNER/${upstream#*/}.git"
  git push -u fork "$branch":refs/heads/"$branch" --force-with-lease
}

fork_repo opa334/TrollStore "$ROOT/TrollStore" trollminus
fork_repo EliasGabr/Dopamine-iPhone11 "$ROOT/Dopamine-iPhone11" trollminus

echo
echo "Done. Now open GitHub Actions on $OWNER/Dopamine-iPhone11 -> 'Build Trollminus Installer' -> Run workflow."
echo "Or push again to trigger it: cd $ROOT/Dopamine-iPhone11 && git commit --allow-empty -m rebuild && git push fork trollminus"
