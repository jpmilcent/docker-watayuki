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
successful_stacks=0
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
    ((successful_stacks += 1))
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

  if command -v mail >/dev/null 2>&1; then
    if ! printf 'Échec(s) de sauvegarde des stacks Docker :\n\n%s\n' \
      "$(printf '  - %s\n' "${failed_stacks[@]}")" |
      mail -s 'Échec des sauvegardes de stacks Docker' root; then
      printf '[ERREUR] Impossible d’envoyer le rapport à root avec mail.\n' >&2
    fi
  else
    printf '[ERREUR] Commande mail introuvable : impossible d’envoyer le rapport à root.\n' >&2
  fi

  if ((successful_stacks == 0)); then
    printf '[ERREUR] Aucune sauvegarde de stack n’a réussi ; Borgmatic ne sera pas lancé.\n' >&2
    exit 1
  fi
fi

if ((${#failed_stacks[@]} == 0)); then
  printf '[INFO] Toutes les sauvegardes de stack sont terminées ; lancement de Borgmatic\n'
else
  printf '[INFO] Au moins une sauvegarde de stack a réussi ; lancement de Borgmatic malgré les échecs\n'
fi
cd -- "$DOCKER_ROOT/borgmatic"
if /usr/bin/docker compose up \
  --abort-on-container-exit \
  --exit-code-from borgmatic \
  --force-recreate \
  borgmatic; then
  borgmatic_status=0
else
  borgmatic_status=$?
fi

if ((${#failed_stacks[@]} > 0)); then
  exit 1
fi
exit "$borgmatic_status"
