#!/usr/bin/env bash
set -Eeuo pipefail

export LC_ALL=C

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
DOCKER_ROOT="$(cd -- "${SCRIPT_DIR}/.." && pwd)"

if [[ ! -d "$DOCKER_ROOT" ]]; then
  printf '[ERREUR] Répertoire des stacks introuvable : %s\n' "$DOCKER_ROOT" >&2
  exit 1
fi

shopt -s nullglob
stack_directories=("$DOCKER_ROOT"/*/)
backup_count=0
failed_stacks=()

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

  if (cd -- "$stack_directory" && /usr/bin/bash "$backup_script"); then
    printf '[SUCCÈS] Sauvegarde de la stack %s terminée\n' "$stack_name"
  else
    status=$?
    printf '[ERREUR] Échec de la stack %s (code %s)\n' "$stack_name" "$status" >&2
    failed_stacks+=("$stack_name (code $status)")
  fi
done

if ((backup_count == 0)); then
  printf '[ERREUR] Aucun fichier backup.sh trouvé dans les dossiers de premier niveau de %s\n' \
    "$DOCKER_ROOT" >&2
  exit 1
fi

if ((${#failed_stacks[@]} > 0)); then
  printf '[ERREUR] Échec(s) de sauvegarde :\n' >&2
  printf '  - %s\n' "${failed_stacks[@]}" >&2
  printf '[ERREUR] Borgmatic ne sera pas lancé.\n' >&2
  exit 1
fi

printf '[INFO] Toutes les sauvegardes de stack sont terminées ; lancement de Borgmatic\n'
cd -- "$DOCKER_ROOT/borgmatic"
exec /usr/bin/docker compose run --rm -T borgmatic -v --syslog
