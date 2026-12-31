# Borgmatic

Borgmatic est un outil de sauvegarde basé sur BorgBackup. Il permet de configurer et d'automatiser les sauvegardes de manière simple et efficace.

Ici nous utilisons Borgmatic pour sauvegarder les données du serveur hôte vers un dépôt Borg distant.

## Pré-requis

### Configuration de Borgmatic
Afin de l'utiliser, vous devez d'abord configurer les paramètres de sauvegarde dans le fichier `config/config.yaml`. À créer à partir du fichier `config/config.sample.yaml`. Ce fichier contient les informations nécessaires pour définir les sources de sauvegarde, les destinations et les options de compression.

### Configuration de la clé SSH
Il est nécessaire de créer une clé SSH pour l'accès au serveur de sauvegarde. Elle doit être placée dans le dossier `ssh/` de la stack. Vous pouvez le faire en utilisant les commandes suivantes :

```sh
chmod 700 ssh

# Générer la clé dédiée (sans passphrase pour permettre les sauvegardes automatisées sans intervention humaine)
ssh-keygen -t ed25519 -f ./ssh/id_ed25519 -N "" -C "borgmatic@<nom-du-serveur>"

# Ajuster les permissions de la clé privée
chmod 600 ./ssh/id_ed25519

# Générer le fichier known_hosts pour éviter les prompts de confirmation lors de la connexion SSH
ssh-keyscan -p 23 uXXXXXX-subX.your-storagebox.de >> ./ssh/known_hosts

```

## Exécution automatisée

La sauvegarde Borgmatic est déclenchée après les scripts `backup.sh` des stacks par le service systemd global. La configuration et les manipulations de l'hôte sont documentées dans le [README à la racine du dépôt](../README.md).
