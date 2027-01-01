#!/usr/bin/env bash
set -euo pipefail
set -E

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"
source "${SCRIPT_DIR}/../shared/backup.lib.sh"

function main() {
  local certs_volume
  local vhost_volume
  local acme_volume

  initBackupScript "${SCRIPT_DIR}/${0##*/}"
  parseBackupArgs "$@"
  checkBackupVariables
  registerBackupTraps
  logInfo "Script ${SCRIPT_NAME} started at ${STARTED_AT}"

  certs_volume=$(getContainerVolumeName nginx-proxy /etc/nginx/certs)
  vhost_volume=$(getContainerVolumeName nginx-proxy /etc/nginx/vhost.d)
  acme_volume=$(getContainerVolumeName nginx-proxy-letsencrypt /etc/acme.sh)

  createDailyBackup certs "$certs_volume"
  createDailyBackup vhost "$vhost_volume"
  createDailyBackup acme "$acme_volume"
  removeOldBackups "*_${STACK}_*_backup.tar.gz" "Proxy"

  return 0
}

function getContainerVolumeName() {
  checkArgumentCount "${FUNCNAME[0]}" 2 "$#" || return 2
  local container_name="$1"
  local mount_path="$2"
  local format='{{range .Mounts}}{{if eq .Destination "%s"}}{{.Name}}{{end}}{{end}}'
  local volume_name

  printf -v format "$format" "$mount_path"
  if ! volume_name=$(docker inspect --format "$format" "$container_name"); then
    logError "Unable to inspect ${container_name} to find the volume mounted at ${mount_path}."
    return 1
  fi
  if [[ -z "$volume_name" ]]; then
    logError "No Docker volume found at ${mount_path} on ${container_name}."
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
