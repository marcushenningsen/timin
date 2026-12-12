# Deploying to Strato

Both sites are on the same Strato server, same SSH login:

| Parameter | Site            | Folder              |
|-----------|-----------------|---------------------|
| `staging` | dev.timin.space | `~/dev.timin.space` |
| `prod`    | timin.space     | `~/timin.space`     |

`scripts/deploy.sh` fetches the latest code from GitHub into `~/repos/timin`
and copies `web/modules/custom`, `web/themes/custom` and the exported config
(`config/sync`) into the chosen site. Core, contrib, `vendor/`, `settings.php`
and files are not touched. The database changes through update hooks and the
config import.

## Config management

The config of the site (fields, displays, roles, REST resources, ...) is
exported to `config/sync` in this repo and imported on deploy:

- Locally: change config in the UI or with Drush, then
  `drush cex -y`, review `git diff config/` and commit.
- Deploy: `drush deploy` runs `updb`, `cim` and `cr`. Config changed only on
  a server (in the UI there) is overwritten. Make config changes locally.
- Secrets are not exported: they go in `$config[...]` overrides in each
  site's `settings.local.php` (currently `smtp.settings` → `smtp_password`).
- Contrib modules come from Composer, not from this repo. A module enabled in
  `core.extension.yml` must be installed on the server before deploying.

## Deploying

1. Locally: commit and push to GitHub.
2. On Strato:
   ```sh
   ~/repos/timin/scripts/deploy.sh staging --dry-run   # lists changed files and shows the config diff
   ~/repos/timin/scripts/deploy.sh staging
   ```
3. Test on dev.timin.space, then the same with `prod`.

A deploy: check `config_sync_directory` → maintenance mode on → database
backup (`drush bb`) → copy code and config → `drush deploy` (updb, cim, cr)
→ maintenance mode off.

If a step fails, the script stops and the site stays in maintenance mode.
Fix the problem, then deploy again or switch it off by running
`drush maint:set 0` in that site's folder.





## One-time setup (on Strato)

1. Check that `rsync --version` works. Each site has its own Drush; the
   `drush` alias in `~/.bashrc` runs the one of the folder you're in:
   ```sh
   alias drush='/opt/RZphp84/bin/php-cli vendor/drush/drush/drush.php'
   ```
   `cd ~/dev.timin.space && drush status` and `cd ~/timin.space && drush status`
   should each show their own site URL and database.
2. Deploy key, so the server can read the GitHub repo:
   ```sh
   ssh-keygen -t ed25519 -f ~/.ssh/timin_deploy -N "" -C "strato-timin-deploy"
   cat ~/.ssh/timin_deploy.pub
   ```
   Add the key on GitHub: repo → Settings → Deploy keys (write access **off**).
   Then put this in `~/.ssh/config`:
   ```
   Host github-timin
     HostName github.com
     User git
     IdentityFile ~/.ssh/timin_deploy
     IdentitiesOnly yes
   ```
   Test with `ssh -T github-timin`. If it times out, use
   `HostName ssh.github.com` plus `Port 443`.
3. Clone:
   ```sh
   git clone github-timin:marcushenningsen/timin.git ~/repos/timin
   ```
4. Before the first deploy, back up the code uploaded by SFTP, because the
   deploy removes files that aren't in git:
   ```sh
   mkdir -p ~/backups
   cd ~/dev.timin.space/web && tar czf ~/backups/custom-dev-before-git.tar.gz modules/custom themes/custom
   cd ~/timin.space/web && tar czf ~/backups/custom-prod-before-git.tar.gz modules/custom themes/custom
   ```
   In the first dry run, check lines starting with `*deleting`.
5. Config sync: `settings.php` already sets
   `$settings['config_sync_directory'] = '../config/sync';` on both sites;
   `deploy.sh` stops if it points elsewhere. Add the secrets to the site's
   `web/sites/default/settings.local.php`:
   ```php
   $config['smtp.settings']['smtp_password'] = '…';
   ```
   The site must have the same site UUID as `config/sync/system.site.yml`
   (`drush cget system.site uuid`); a site installed separately needs
   `drush cset system.site uuid <uuid from the file>` once. Then run a dry run
   and check the config diff before the first real deploy.
