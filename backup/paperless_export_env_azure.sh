#!/usr/bin/env bash

# Export ENV for restic usage - Azure. Source this file on the backup host:
#   . ./paperless_export_env_azure.sh
#
# Authenticates as the append-only service principal, so restic can list,
# restore and back up, but not forget or prune. For those, use
# paperless_backup_restic_admin_azure.sh on a trusted workstation.

# ${BASH_SOURCE[0]:-$0}: bash sets BASH_SOURCE, zsh puts the sourced file in $0
. "$(dirname "$(readlink -f "${BASH_SOURCE[0]:-$0}")")/paperless_backup_load_env.sh" || return 1

export RESTIC_REPOSITORY=$PAPERLESS_RESTIC_REPO_AZURE
export RESTIC_PASSWORD=$PAPERLESS_RESTIC_PASSWORD

export AZURE_ACCOUNT_NAME=$PAPERLESS_AZURE_ACCOUNT_NAME
export AZURE_TENANT_ID=$PAPERLESS_AZURE_TENANT_ID
export AZURE_CLIENT_ID=$PAPERLESS_AZURE_CLIENT_ID
export AZURE_CLIENT_SECRET=$PAPERLESS_AZURE_CLIENT_SECRET
# restic prefers an account key or SAS token over Entra ID if one is set
unset AZURE_ACCOUNT_KEY AZURE_ACCOUNT_SAS
