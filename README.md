# Yilgarn

## Configuration de l'hôte

- Modifier le fichier *.bashrc* de root : `vi /root/.bashrc`
  - Décommenter les lignes d'alias
  - Ajouter le prompt en couleur : `PS1='${debian_chroot:+($debian_chroot)}\[\033[01;31m\]\u@\h\[\033[00m\]:\[\033[01;34m\]\w\[\033[00m\]\$ '`
- Créer un fichier `/etc/profile.d/00-aliases.sh` et y mettre les alias communs à tous les utilisateurs : `alias ll='ls -al'`
- Modifier le message de connexion SSH :
  - Éditer le cron `crontab -e` et ajouter la ligne : `*/5 * * * * root /usr/bin/linux_logo -c -u -y -t "$R" > /etc/motd`
- Corriger le bug de copier/coller de Vim :
  - Éditer le fichier `vi /etc/vim/vimrc.local` et y ajouter :

    ```properties
    runtime! defaults.vim
    let g:skip_defaults_vim = 1
    set mouse=
    ```

- Remplacer le nom d'hote :
  - Éditer le fichier `vi /etc/hostname`
  - Remplacer `ns3302564` par `yilgarn`
  - Redémarrer le serveur
- Créer un utilisateur /admin/ : `adduser admin`
  - Modifier son fichier *.bachrc* :
    - Décommenter les lignes d'alias, activer la gestion de la coloration
- Installer Docker et Docker Compose
  - Ajouter l'utilisateur *admin* au groupe *docker*  : `usermod -aG docker admin`
  - Redémarrer la machine pour activer la prise en compte de Docker

## Docker installation

Ce dépot contient les scripts Docker pour installer et administrer le serveur Yilgarn.

### Synchronisation avec le serveur

Pour synchroniser ces fichiers avec le serveur utiliser `rsync` :

```shell
rsync -av --delete-excluded \
  --exclude='/.git' \
  --exclude='/.gitignore' \
  --exclude='/.gitkeep' \
  --exclude='/.editorconfig' \
  --exclude='/data' \
  --exclude='/backup' \
  ./ \
  admin@yilgarn:/home/admin/docker/
 ```

### Étapes

  1. Créer un réseau "nginx-proxy" : `docker network create nginx-proxy`
  2. Lancer les docker-compose à l'aide de la commande : `docker-compose up -d`

## Sauvegardes automatisées

Les scripts `backup.sh` des stacks produisent des sauvegardes locales de leurs données. Le lanceur `shared/run-backups.sh` recherche ces scripts dans les dossiers de premier niveau de `/home/admin/docker/`, à l'exception de `shared/` et `archives/`, puis les exécute séquentiellement. Si un script échoue, les autres sont tout de même tentés et Borgmatic est lancé mais l'unité systemd termine alors en échec.

Le service systemd exécute le lanceur puis Borgmatic une fois par jour à 03:00. Il utilise le Docker Engine système et s'exécute en tant que `root`. Avant de l'activer, vérifier que Docker et le plugin Docker Compose sont installés, que les stacks sont déployées sous `/home/admin/docker/`, et que la configuration et la clé SSH de Borgmatic sont prêtes (voir [borgmatic/README.md](./borgmatic/README.md)).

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

## Notes divers

### SMTP OVH

- Hôte : ssl0.ovh.net
- Port : 587
- Username : mailer@clapas.org (mettre l'adresse du compte email et pas un alias)
- Password : le mot de passe
- TLS : true
