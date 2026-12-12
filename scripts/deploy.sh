#!/usr/bin/env bash
# Deploys the custom code and the exported config from ~/repos/timin to a site on Strato.
# Usage: deploy.sh staging|prod [--dry-run]
# Without --dry-run it shows the same preview and then asks before deploying.
set -euo pipefail          # stop at the first failing command
set -x                     # print each command before running it

# Drush subprocesses call "php"; on Strato plain php is CGI, so use the
# ~/bin/php -> php-cli link instead.
export PATH="$HOME/bin:$PATH"

# The braces make bash read the whole script before running it,
# so "git pull" can safely replace this file while it runs.
{

case "${1:-}" in
  staging) SITE=~/dev.timin.space ;;
  prod)    SITE=~/timin.space ;;
  *) echo "Usage: deploy.sh staging|prod [--dry-run]"; exit 1 ;;
esac
DRUSH_ASK="/opt/RZphp84/bin/php-cli $SITE/vendor/drush/drush/drush.php"
DRUSH="$DRUSH_ASK -y"
RSYNC="rsync -rlt --checksum --delete --itemize-changes"

# settings.php of the site must point the config sync directory to
# $SITE/config/sync, which this script fills from the repo (see DEPLOY.md).
SYNC_SETTING=$(cd "$SITE/web" && $DRUSH status --field=config-sync </dev/null)
if [ -z "$SYNC_SETTING" ] || [ "$(cd "$SITE/web" && realpath -m "$SYNC_SETTING")" != "$(realpath -m "$SITE/config/sync")" ]; then
  echo "config_sync_directory in settings.php is '$SYNC_SETTING', expected '../config/sync'. Stopping."
  exit 1
fi

cd ~/repos/timin
git pull --ff-only </dev/null

# Preview: always shown, with --dry-run nothing else happens.
$RSYNC --dry-run web/modules/custom/ "$SITE/web/modules/custom/"
$RSYNC --dry-run web/themes/custom/  "$SITE/web/themes/custom/"
$RSYNC --dry-run config/sync/        "$SITE/config/sync/"
# Show the config changes the import would make, then answer "no".
$DRUSH_ASK config:import --source="$PWD/config/sync" --diff --no </dev/null || true
if [ "${2:-}" = "--dry-run" ]; then
  exit 0
fi

# Ask before changing the site. The answer is read from stdin: typed in an
# interactive session (ssh -t), or piped in ("echo j | ssh ...").
{ set +x; } 2>/dev/null
echo
echo "Deploy $(git log -1 --format='%h %s') to $1 ($SITE)?"
printf 'Type "j" to deploy, anything else stops: '
ANSWER=""
read -r ANSWER || true
if [ "$ANSWER" != "j" ]; then
  echo "Stopped. Nothing was changed on $1."
  exit 1
fi
set -x

$DRUSH maint:set 1

# Database backup (Backup and Migrate). "drush bb" reports success even
# when it fails, so look for an error in its output.
BACKUP=$($DRUSH bb 2>&1) || true
echo "$BACKUP"
if [[ "$BACKUP" == *"[error]"* ]]; then
  echo "Backup failed. Stopping; the site is still in maintenance mode."
  exit 1
fi

$RSYNC web/modules/custom/ "$SITE/web/modules/custom/"
$RSYNC web/themes/custom/  "$SITE/web/themes/custom/"
mkdir -p "$SITE/config/sync"
$RSYNC config/sync/        "$SITE/config/sync/"
# drush deploy = updb, cr, config:import (cim), cr, deploy hooks.
$DRUSH deploy
$DRUSH maint:set 0
echo "Deployed to $1."
exit

}
