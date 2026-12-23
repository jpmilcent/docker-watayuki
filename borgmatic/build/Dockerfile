FROM debian:13.7-slim

LABEL maintainer="Jean-Pascal Milcent"

# Installation de borgbackup, borgmatic, et du client SSH
RUN apt-get update && apt-get install -y --no-install-recommends \
    borgbackup \
    borgmatic \
    openssh-client \
    ca-certificates \
    && rm -rf /var/lib/apt/lists/*

# Définition des volumes par défaut
VOLUME /etc/borgmatic
VOLUME /root/.ssh
VOLUME /mnt/source

ENTRYPOINT ["borgmatic"]
