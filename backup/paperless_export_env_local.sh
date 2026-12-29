#!/usr/bin/env bash

# Export ENV for restic usage - local. Source this file on the backup host,
# then use restic:
#   . ./paperless_export_env_local.sh
#   restic snapshots

# ${BASH_SOURCE[0]:-$0}: bash sets BASH_SOURCE, zsh puts the sourced file in $0
. "$(dirname "$(readlink -f "${BASH_SOURCE[0]:-$0}")")/paperless_backup_load_env.sh" || return 1

if [ -z "${PAPERLESS_RESTIC_REPO_LOCAL:-}" ]; then
  echo "ERROR: PAPERLESS_RESTIC_REPO_LOCAL must be set (the local repository is on the backup host)" >&2
  return 1
fi

export RESTIC_REPOSITORY=$PAPERLESS_RESTIC_REPO_LOCAL
# Left over from the Azure export; restic ignores them for a local repository
unset AZURE_FORCE_CLI_CREDENTIAL

# Without a password in the settings file restic asks for it, unless
# RESTIC_PASSWORD_FILE or RESTIC_PASSWORD_COMMAND is set
if [ -n "${PAPERLESS_RESTIC_PASSWORD:-}" ]; then
  export RESTIC_PASSWORD=$PAPERLESS_RESTIC_PASSWORD
fi
