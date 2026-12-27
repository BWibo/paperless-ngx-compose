#!/usr/bin/env bash

# Prunes and checks the LOCAL restic repository.
#
# The Azure repository is pruned from a trusted workstation with
# paperless_backup_restic_admin_azure.sh: this host has no delete permission
# there (see README "Ransomware-resistant Azure setup").

# Crontab entry ###############################################################
# 0 4 * * 0 /path/to/backup/paperless_backup_restic_prune.sh >/dev/null 2>&1

# config ######################################################################
# Settings and secrets file (see README "Example environment settings")
SCRIPT_DIR="$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")"
. "${SCRIPT_DIR}/paperless_backup_load_env.sh" || exit 1

# General settings
LOGFILE="${PAPERLESS_BACKUP_LOGFILE:-/media/paperless/export/backup.log}"

# Restic setings
export RESTIC_PASSWORD="${PAPERLESS_RESTIC_PASSWORD:-changeMe}"
RESTIC_REPOSITORY_LOCAL="${PAPERLESS_RESTIC_REPO_LOCAL:-/media/myhdd/restic/paperless}"
RESTIC_PRUNE_ARGS="${PAPERLESS_RESTIC_PRUNE_ARGS:-}"

# script ######################################################################
ERR=0
printf "\n\n" >> ${LOGFILE}
echo "-- Paperless restic prune" `date --utc +%FT%TZ` "-----------------------------" \
  >> ${LOGFILE}
printf "\n\n" >> ${LOGFILE}

# Cleanup restic repo - local #################################################
export RESTIC_REPOSITORY="${RESTIC_REPOSITORY_LOCAL}"
echo "$RESTIC_PRUNE_ARGS"  | xargs \
restic prune >> ${LOGFILE} 2>&1

errtmp=$?
ERR=$(($ERR + $errtmp))
echo "prune restic snapshots - local " $errtmp >> ${LOGFILE}

restic check >> ${LOGFILE} 2>&1

errtmp=$?
ERR=$(($ERR + $errtmp))
echo "check restic repo - local " $errtmp >> ${LOGFILE}

printf "\n\n" >> ${LOGFILE}
echo "Total ERR" $ERR >> ${LOGFILE}
echo "-- Paperless restic prune" `date --utc +%FT%TZ` "done!-----------------------------" \
  >> ${LOGFILE}
printf "\n\n" >> ${LOGFILE}
