#!/usr/bin/env bash
set -Eeuo pipefail

export LC_ALL=C

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
DOCKER_ROOT="$(cd -- "${SCRIPT_DIR}/.." && pwd)"

backup_count=0
successful_stacks=0
failed_stacks=()
failed_stack_logs=()
borgmatic_only=0
backup_log_dir=""

function showUsage() {
  cat <<EOF
Usage: ${BASH_SOURCE[0]##*/} [options]

Options:
  -b, --borgmatic-only  Run Borgmatic without running stack backup scripts
  -h, --help            Show this help
EOF
}

function parseArguments() {
  while (($# > 0)); do
    case "$1" in
      -b|--borgmatic-only)
        borgmatic_only=1
        ;;
      -h|--help)
        showUsage
        exit 0
        ;;
      *)
        printf '[ERREUR] Option inconnue : %s\n' "$1" >&2
        showUsage >&2
        return 2
        ;;
    esac
    shift
  done
}

function cleanupBackupLogs() {
  if [[ -n "$backup_log_dir" && -d "$backup_log_dir" ]]; then
    rm -rf -- "$backup_log_dir" || {
      printf '[ERREUR] Impossible de supprimer les journaux temporaires : %s\n' \
        "$backup_log_dir" >&2
    }
  fi
}

trap cleanupBackupLogs EXIT

function runStackBackups() {
  local stack_directory
  local stack_name
  local backup_script
  local stack_log
  local status
  local -a stack_directories

  if [[ ! -d "$DOCKER_ROOT" ]]; then
    printf '[ERREUR] Répertoire des stacks introuvable : %s\n' "$DOCKER_ROOT" >&2
    return 1
  fi

  if ! backup_log_dir=$(mktemp -d); then
    printf '[ERREUR] Impossible de créer le répertoire temporaire des journaux.\n' >&2
    return 1
  fi

  shopt -s nullglob
  stack_directories=("$DOCKER_ROOT"/*/)

  for stack_directory in "${stack_directories[@]}"; do
    stack_name="${stack_directory%/}"
    stack_name="${stack_name##*/}"

    case "$stack_name" in
      shared|archives)
        continue
        ;;
    esac

    backup_script="${stack_directory}backup.sh"
    [[ -f "$backup_script" ]] || continue

    ((backup_count += 1))
    printf '[INFO] Lancement de la sauvegarde de la stack %s\n' "$stack_name"
    stack_log="${backup_log_dir}/${stack_name}.log"

    if (cd -- "$stack_directory" && /usr/bin/bash "$backup_script") 2>&1 | tee "$stack_log"; then
      printf '[SUCCÈS] Sauvegarde de la stack %s terminée\n' "$stack_name"
      ((successful_stacks += 1))
    else
      status=$?
      printf '[ERREUR] Échec de la stack %s (code %s)\n' "$stack_name" "$status" >&2
      failed_stacks+=("$stack_name (code $status)")
      failed_stack_logs+=("$stack_log")
    fi
  done

  if ((backup_count == 0)); then
    printf '[ERREUR] Aucun fichier backup.sh trouvé dans les dossiers de premier niveau de %s\n' \
      "$DOCKER_ROOT" >&2
    return 1
  fi
}

function sendFailureReport() {
  local i

  if ! command -v mail >/dev/null 2>&1; then
    return 1
  fi

  {
    printf 'To: root\n'
    printf 'Subject: Docker stack backup failures\n'
    printf 'MIME-Version: 1.0\n'
    printf 'Content-Type: text/plain; charset=UTF-8\n'
    printf 'Content-Transfer-Encoding: base64\n\n'
    {
      printf 'Échec(s) de sauvegarde des stacks Docker :\n\n'
      for ((i = 0; i < ${#failed_stacks[@]}; i++)); do
        printf '  - %s\n\n' "${failed_stacks[i]}"
        printf '%s\n' "----- Journal de ${failed_stacks[i]} -----"
        sed -E 's/\x1B\[[0-9;]*m//g' < "${failed_stack_logs[i]}"
        printf '\n'
      done
    } | base64
  } | mail -t
}

function runBorgmatic() {
  if ! cd -- "$DOCKER_ROOT/borgmatic"; then
    printf '[ERREUR] Répertoire de Borgmatic introuvable : %s\n' \
      "$DOCKER_ROOT/borgmatic" >&2
    return 1
  fi

  /usr/bin/docker compose up \
    --abort-on-container-exit \
    --exit-code-from borgmatic \
    --force-recreate \
    borgmatic
}

function main() {
  local borgmatic_status

  if ! parseArguments "$@"; then
    return 2
  fi

  if ((borgmatic_only)); then
    printf '[INFO] Mode Borgmatic uniquement ; les sauvegardes de stacks sont ignorées\n'
    if runBorgmatic; then
      return 0
    else
      return $?
    fi
  fi

  if ! runStackBackups; then
    return 1
  fi

  if ((${#failed_stacks[@]} > 0)); then
    printf '[ERREUR] Échec(s) de sauvegarde :\n' >&2
    printf '  - %s\n' "${failed_stacks[@]}" >&2

    if ! sendFailureReport; then
      printf '[ERREUR] Impossible d’envoyer le rapport à root avec mail.\n' >&2
    fi

    if ((successful_stacks == 0)); then
      printf '[ERREUR] Aucune sauvegarde de stack n’a réussi ; Borgmatic ne sera pas lancé.\n' >&2
      return 1
    fi

    printf '[INFO] Au moins une sauvegarde de stack a réussi ; lancement de Borgmatic malgré les échecs\n'
  else
    printf '[INFO] Toutes les sauvegardes de stack sont terminées ; lancement de Borgmatic\n'
  fi

  if runBorgmatic; then
    borgmatic_status=0
  else
    borgmatic_status=$?
  fi

  if ((${#failed_stacks[@]} > 0)); then
    return 1
  fi

  return "$borgmatic_status"
}

main "$@"
