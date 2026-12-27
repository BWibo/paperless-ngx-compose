#!/usr/bin/env bash

# Crontab entry ###############################################################
# 0 4 * * * /path/to/paperless-backup-restic.sh >/dev/null 2>&1

# Note: Make sure export folder exists and restic repos are initialized!

# config ######################################################################
# Settings and secrets file (see README "Example environment settings")
SCRIPT_DIR="$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")"
. "${SCRIPT_DIR}/paperless_backup_load_env.sh" || exit 1

# Temp folder for backup data (db, export) before restic snapshots them
BACKUP_TEMP_DIR="${PAPERLESS_BACKUP_TEMP_DIR:-/tmp/paperless/export}"

LOGFILE="${PAPERLESS_LOGFILE:-/media/paperless/export/backup.log}"

# Restic
INCLUDE_FILE="${PAPERLESS_RESTIC_INCLUDE_FILE:-/paperless/backup/include.txt}"
EXCLUDE_FILE="${PAPERLESS_RESTIC_EXCLUDE_FILE:-/paperless/backup/exclude.txt}"
export RESTIC_PASSWORD="${PAPERLESS_RESTIC_PASSWORD:-changeMe}"
FORGET_POLICY="${PAPERLESS_RESTIC_FORGET_POLICY:---keep-within-daily 7d --keep-within-weekly 6m}"
RESTIC_REPOSITORY_LOCAL="${PAPERLESS_RESTIC_REPO_LOCAL:-/media/myhdd/restic/paperless}"
RESTIC_REPOSITORY_AZURE="${PAPERLESS_RESTIC_REPO_AZURE:-azure:restic:/paperless}"
RESTIC_ARGS="${PAPERLESS_RESTIC_ARGS:-}"

# Azure Storage Account and the service principal restic authenticates as.
# The service principal can add data but delete nothing except restic's lock
# files, so this host cannot destroy the Azure repository (see README
# "Ransomware-resistant Azure setup"). forget/prune for Azure therefore run
# from a trusted workstation: paperless_backup_restic_admin_azure.sh
export AZURE_ACCOUNT_NAME="${PAPERLESS_AZURE_ACCOUNT_NAME:-accountname}"
export AZURE_TENANT_ID="${PAPERLESS_AZURE_TENANT_ID:-}"
export AZURE_CLIENT_ID="${PAPERLESS_AZURE_CLIENT_ID:-}"
export AZURE_CLIENT_SECRET="${PAPERLESS_AZURE_CLIENT_SECRET:-}"
# restic prefers an account key or SAS token over Entra ID if one is set
unset AZURE_ACCOUNT_KEY AZURE_ACCOUNT_SAS

# script ######################################################################
ERR=0
printf "\n\n################################################################################\n" >> ${LOGFILE}
printf "  Paperless backup  `date --utc +%FT%TZ`\n" >> ${LOGFILE} 2>&1
printf "################################################################################\n\n" >> ${LOGFILE}

# Create temp folder
mkdir -p "${BACKUP_TEMP_DIR}"

# Create paperless export, check where export dir is mounted! Deault: /usr/src/paperless/export
docker exec -i paperless-webserver-1 document_exporter -sm /usr/src/paperless/export >> ${LOGFILE} 2>&1

errtmp=$?
ERR=$(($ERR + $errtmp))
echo "create paperless export" $errtmp >> ${LOGFILE}

# Create testic snapshot - local ----------------------------------------------
export RESTIC_REPOSITORY="${PAPERLESS_RESTIC_REPO_LOCAL}"
echo "$RESTIC_ARGS" | xargs \
restic backup --no-scan \
  --files-from "${INCLUDE_FILE}" \
  --iexclude-file "${EXCLUDE_FILE}" >> ${LOGFILE} 2>&1

errtmp=$?
ERR=$(($ERR + $errtmp))
echo "create restic snapshot - local" $errtmp >> ${LOGFILE} 2>&1

# Create restic snapshot - Azure ----------------------------------------------
export RESTIC_REPOSITORY="${PAPERLESS_RESTIC_REPO_AZURE}"
echo "$RESTIC_ARGS" | xargs \
restic backup --no-scan \
  --files-from "${INCLUDE_FILE}" \
  --iexclude-file "${EXCLUDE_FILE}" >> ${LOGFILE} 2>&1

errtmp=$?
ERR=$(($ERR + $errtmp))
echo "create restic snapshot - Azure" $errtmp >> ${LOGFILE}

# Cleanup paperless export ####################################################
rm -rf "${BACKUP_TEMP_DIR}"/*
errtmp=$?
ERR=$(($ERR + $errtmp))
echo "cleanup paperless export" $errtmp >> ${LOGFILE}

# Cleanup restic repos --------------------------------------------------------
# local only: this host has no delete permission on the Azure repository
export RESTIC_REPOSITORY="${PAPERLESS_RESTIC_REPO_LOCAL}"
echo "$FORGET_POLICY" "$RESTIC_ARGS" | xargs \
restic forget >> ${LOGFILE} 2>&1

errtmp=$?
ERR=$(($ERR + $errtmp))
echo "cleanup restic snapshots - local " $errtmp >> ${LOGFILE}

echo "Total ERR" $ERR >> ${LOGFILE}
