#!/usr/bin/env bash
set -euo pipefail
set -E

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"
source "${SCRIPT_DIR}/../shared/backup.lib.sh"

function main() {
  local certs_volume
  local vhost_volume

  initBackupScript "${SCRIPT_DIR}/${0##*/}"
  parseBackupArgs "$@"
  checkBackupVariables
  registerBackupTraps
  logInfo "Script ${SCRIPT_NAME} started at ${STARTED_AT}"

  certs_volume=$(getProxyVolumeName /etc/nginx/certs)
  vhost_volume=$(getProxyVolumeName /etc/nginx/vhost.d)

  createDailyBackup certs "$certs_volume"
  createDailyBackup vhost "$vhost_volume"
  removeOldBackups "*_${STACK}_*_backup.tar.gz" "Proxy"

  return 0
}

function getProxyVolumeName() {
  checkArgumentCount "${FUNCNAME[0]}" 1 "$#" || return 2
  local mount_path="$1"
  local format='{{range .Mounts}}{{if eq .Destination "%s"}}{{.Name}}{{end}}{{end}}'
  local volume_name

  printf -v format "$format" "$mount_path"
  if ! volume_name=$(docker inspect --format "$format" nginx-proxy); then
    logError "Unable to inspect nginx-proxy to find the volume mounted at ${mount_path}."
    return 1
  fi
  if [[ -z "$volume_name" ]]; then
    logError "No Docker volume found at ${mount_path} on nginx-proxy."
    return 1
  fi

  printf '%s' "$volume_name"
}

function createDailyBackup() {
  checkArgumentCount "${FUNCNAME[0]}" 2 "$#" || return 2
  local backup_type="$1"
  local volume_name="$2"
  local current_date
  local backup_file
  local temporary_file

  current_date=$(date +%F)
  backup_file="${BACKUP_DIR}/${current_date}_${STACK}_${backup_type}_backup.tar.gz"
  temporary_file=$(mktemp "${backup_file}.XXXXXX")
  TEMP_FILE="$temporary_file"

  logInfo "Creating daily ${current_date} ${backup_type} volume backup"

  docker run --rm \
    --mount "type=volume,source=${volume_name},target=/data,readonly" \
    alpine tar -czf - -C /data . > "$temporary_file"
  mv -f -- "$temporary_file" "$backup_file"
  TEMP_FILE=""

  logSuccess "Backup created: ${backup_file}"
}

main "$@"
