#!/bin/bash
# Builds the website and uploads it to getstormglass.com. --dry-run only lists what would change.
# DEPLOY_HOST is the server as ssh knows it, for example root@example.com. Deletes nothing there. The virtual host is in server/getstormglass.com.conf; certbot adds HTTPS.
set -euo pipefail
cd "$(dirname "$0")/.."

host="${DEPLOY_HOST:?set it to the server, for example root@example.com}" dest=/var/www/stormglass out=dist.noindex/site
dry=()
[[ "${1:-}" == "--dry-run" ]] && dry=(--dry-run)

node website/build.mjs
! grep -l '\[OFFEN' "$out"/*.html || { echo "error: open questions in the legal pages" >&2; exit 1; }
compgen -G "$out/Stormglass-*.zip" >/dev/null || { echo "error: no app to download, run scripts/release.sh" >&2; exit 1; }

# The pages and the note for the app last, so that nobody is sent to files that are missing.
rsync -rlt --itemize-changes ${dry[@]+"${dry[@]}"} --exclude='*.html' --exclude=latest.json "$out/" "$host:$dest/"
rsync -rlt --itemize-changes ${dry[@]+"${dry[@]}"} "$out/" "$host:$dest/"
# Read-only for the web server, so that a hole in another site cannot swap the download.
[[ ${#dry[@]} -gt 0 ]] || ssh "$host" "chown -R root:root $dest && chmod -R u=rwX,go=rX $dest"
