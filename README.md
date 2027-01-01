# Serveur

## Pré-requis

Il est nécessaire de préparer le serveur avant d'y déployer les stacks Docker.
Le serveur doit être un système Linux récent (Debian 13) avec un utilisateur `admin`.

Docker et Docker Compose doivent être installés. Le serveur doit être accessible via SSH avec une clé publique autorisée pour l'utilisateur `admin`. Il est recommandé de configurer un pare-feu pour autoriser uniquement les ports nécessaires (ssh, 80, 443).

Consultez la documentation d'installation et configuration du serveur sur memos.clapas.org pour plus de détails.

## Docker installation

Ce dépot contient les scripts Docker pour installer et administrer les services du serveur.

### Synchronisation avec le serveur

Pour synchroniser ces fichiers avec le serveur utiliser `rsync` :

```shell
rsync -avc \
  --exclude='/.git' \
  --exclude='/.gitignore' \
  --exclude='/.gitkeep' \
  --exclude='/.editorconfig' \
  --filter='P **/data/***' \
  --filter='P **/backup/***' \
  --exclude='**/data/*' \
  --exclude='**/backup/*' \
  ./ \
  admin@<serveur-name>:/home/admin/docker/
 ```

Si `data/` et `backup/` existent localement, leurs dossiers sont créés sur le serveur, mais leur contenu est exclu et protégé contre la suppression par `--delete-excluded`.

### Étapes

  1. Créer un réseau "nginx-proxy" : `docker network create nginx-proxy`
  2. Lancer les docker-compose à l'aide de la commande : `docker-compose up -d`

## Sauvegardes automatisées

Les scripts `backup.sh` des stacks produisent des sauvegardes locales de leurs données. Le lanceur `shared/run-backups.sh` recherche ces scripts dans les dossiers de premier niveau de `/home/admin/docker/`, à l'exception de `shared/` et `archives/`, puis les exécute séquentiellement. Si un script échoue, les autres sont tout de même tentés et un rapport au format UTF-8, incluant les journaux des stacks en échec, est envoyé à `root`. Borgmatic est lancé si au moins une sauvegarde de stack a réussi ; si toutes échouent, il n'est pas lancé. Dans tous les cas, l'unité systemd termine en échec dès qu'une stack échoue.

Pour lancer uniquement Borgmatic, sans réexécuter les sauvegardes des stacks, utiliser l'option `--borgmatic-only` :

```sh
sudo /home/admin/docker/shared/run-backups.sh --borgmatic-only
```

Le service systemd exécute le lanceur puis Borgmatic une fois par jour à 03:00. Il utilise le Docker Engine système et s'exécute en tant que `root`. Pour recevoir les rapports d'échec, la commande `mail` et la distribution locale des emails à `root` doivent être configurées sur l'hôte. Avant de l'activer, vérifier que Docker et le plugin Docker Compose sont installés, que les stacks sont déployées sous `/home/admin/docker/`, et que la configuration et la clé SSH de Borgmatic sont prêtes (voir [borgmatic/README.md](./borgmatic/README.md)).

### Installation du timer systemd sur l'hôte

Créer les liens symboliques vers les unités globales :

```sh
sudo ln -s /home/admin/docker/shared/systemd/docker-stacks-backup.service /etc/systemd/system/docker-stacks-backup.service
sudo ln -s /home/admin/docker/shared/systemd/docker-stacks-backup.timer /etc/systemd/system/docker-stacks-backup.timer
sudo systemctl daemon-reload
sudo systemctl enable --now docker-stacks-backup.timer
```

Le timer rattrape une exécution manquée après le redémarrage de l'hôte. Pour lancer immédiatement toute la séquence, démarrer le service ; pour suivre son état et ses journaux :

```sh
sudo systemctl start docker-stacks-backup.service
sudo systemctl status docker-stacks-backup.timer
sudo journalctl -u docker-stacks-backup.service
```

Adapter les chemins `/home/admin/docker/` dans l'unité `.service` si le dépôt est installé ailleurs. Le service attend `docker.service` et utilise un verrou pour éviter deux exécutions concurrentes.
