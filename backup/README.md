# Backup Paperless with Restic

* Backup to a local HDD
* Backup to Azure Blob storage, set up so that a compromised backup host cannot destroy it

## Threat model

Whatever the backup job can do, an attacker on the backup host can do too. So the host
authenticates to Azure as a service principal that can add data but delete nothing except
restic's lock files, blob versioning keeps overwritten data, and everything that deletes
(`forget`, `prune`) runs from a trusted workstation with `az login`.

Not protected: the local HDD repository (an attacker on the host can delete it), and
confidentiality (the restic password has to be on the host).

The full explanation, the one-time Azure runbook and the recovery steps are in the
[nextcloud-compose backup README](https://github.com/BWibo/nextcloud-compose/blob/main/backup/README.md#ransomware-resistant-azure-setup).
The setup is the same; this repository ships its own copy of the role definition
([`azure/restic-append-only-role.json`](azure/restic-append-only-role.json)). If both
repositories live in one container, one service principal and one role assignment serve
both: add one `locks/*` path per repository to the condition.

## Backup every night at 03:30 (prune Sundays at 04:00)

Add this to `crontab -e`. The jobs log to the systemd journal via `logger` (collected
by the observability stack, which alerts on failed/missing runs) and keep the local
log file via `tee`; `LOGFILE=/dev/stdout` redirects the scripts' internal `>>` appends
into the pipe. Note the backup script reads `PAPERLESS_LOGFILE`, the prune script
`PAPERLESS_BACKUP_LOGFILE`:

```text
30 3 * * * PAPERLESS_LOGFILE=/dev/stdout /home/bruno/paperless-ngx-compose/backup/paperless_backup_restic.sh 2>&1 | tee -a /home/bruno/paperless-backup-restic.log | logger -t paperless-backup
0 4 * * 0 PAPERLESS_BACKUP_LOGFILE=/dev/stdout /home/bruno/paperless-ngx-compose/backup/paperless_backup_restic_prune.sh 2>&1 | tee -a /home/bruno/paperless-backup-restic.log | logger -t paperless-prune
```

The `logger -t` tags (`paperless-backup`, `paperless-prune`) are matched by the
`backup_alerts` Loki rules in the home-monitoring-stack repo — keep them in sync.

The nightly job backs up to both repositories and runs `forget` on the local one. The
weekly job prunes and checks the **local** repository only.

## Monthly admin run (Azure)

On the workstation (needs `restic`, `az`, `jq`):

```bash
az login
./paperless_backup_restic_admin_azure.sh --dry-run   # shows what forget would remove
./paperless_backup_restic_admin_azure.sh
```

The script authenticates as you and asks for the restic password. It stops without changing
anything if a blob was overwritten (restic never overwrites, so that is tampering), then
runs check, `forget --prune`, check, and purges the old blob versions after you confirmed.

## Example environment settings

The scripts load their settings from `~/.config/restic-backup/paperless.env` (override the
path with `PAPERLESS_BACKUP_ENV_FILE`). The file holds secrets, so the scripts refuse it
unless only the owner can read it (`chmod 600`). Do not put these values into
`/etc/environment`, which every user and process on the host can read.

A variable that is already set in the process environment wins over the file. That is what
lets the crontab lines above redirect the logs with `PAPERLESS_LOGFILE=/dev/stdout` and
`PAPERLESS_BACKUP_LOGFILE=/dev/stdout`.

```shell
###############################################################################
# Paperless restic backup settings
###############################################################################

# General settings ------------------------------------------------------------
# Log file and temp folder path
PAPERLESS_BACKUP_LOGFILE="/home/me/paperless-backup-restic.log"
PAPERLESS_BACKUPDIR_TEMP="/tmp/paperless_backup/db"

# Restic settings -------------------------------------------------------------
# Include and exclude file location
PAPERLESS_RESTIC_INCLUDE_FILE="/paperless/backup/include.txt"
PAPERLESS_RESTIC_EXCLUDE_FILE="/paperless/backup/exclude.txt"

# Restic encryption key
PAPERLESS_RESTIC_PASSWORD="changeMe"
# Restic snapshot cleanup policy. Keep the --keep-within-* form: count-based
# policies can be tricked by fake snapshots in an append-only repository.
PAPERLESS_RESTIC_FORGET_POLICY="--keep-within-daily 56d --keep-within-weekly 6m --keep-within-monthly 1y --keep-within-yearly 5y"
# Restic local and remote repo location
PAPERLESS_RESTIC_REPO_LOCAL="/media/intenso/restic/paperless"
PAPERLESS_RESTIC_REPO_AZURE="azure:restic:/paperless"

# Additional restic args
# PAPERLESS_RESTIC_ARGS="-vv --dry-run"

# Additional args for restic prune command
# PAPERLESS_RESTIC_PRUNE_ARGS="-v"

# Azure storage account and the append-only service principal
PAPERLESS_AZURE_ACCOUNT_NAME="accountname"
PAPERLESS_AZURE_TENANT_ID="00000000-0000-0000-0000-000000000000"
PAPERLESS_AZURE_CLIENT_ID="00000000-0000-0000-0000-000000000000"
PAPERLESS_AZURE_CLIENT_SECRET="changeMe"
```

The workstation that does the admin run needs the same file with only
`PAPERLESS_AZURE_ACCOUNT_NAME`, `PAPERLESS_RESTIC_REPO_AZURE`,
`PAPERLESS_RESTIC_FORGET_POLICY` and, if the backup host sets it,
`PAPERLESS_RESTIC_ARGS`. No secret belongs there. The admin run passes
`PAPERLESS_RESTIC_ARGS` to `forget` as the backup host does, so an option such as
`--group-by host` (one retention series across path changes) must be the same on both.

### Using restic by hand

Source one of the export files, then call `restic` as usual:

```bash
. ./paperless_export_env_azure.sh   # or paperless_export_env_local.sh on the backup host
restic snapshots
```

`paperless_export_env_azure.sh` reads the settings file and prints who restic authenticates as:

- with `PAPERLESS_AZURE_CLIENT_SECRET` in the file (backup host): the append-only service
  principal. Listing, restoring and backing up work, `forget` and `prune` do not;
- without it (workstation): you, through `az login`, with full rights. restic asks for the
  repository password, unless `RESTIC_PASSWORD_FILE` or `RESTIC_PASSWORD_COMMAND` is set.
  For `forget` and `prune` prefer the [monthly admin run](#monthly-admin-run-azure): it checks for
  tampering first and purges the blob versions that `prune` leaves behind.
