#!/bin/bash

#Nom            : Installation Server Web
#Description    : Installation de httpd sur l'instance (TP 5)
#Version        : 1.1 (adapté du squelette ESGI)
#Auteur         : ESGI / groupe 5

## Hostname Configuration
hostnamectl set-hostname "${name_instance}"

## Agent SSM : déjà présent sur Amazon Linux 2023, on s'assure qu'il tourne
systemctl enable --now amazon-ssm-agent

## Installation ServerWeb, avec nouvelles tentatives si le réseau n'est pas prêt
for tentative in 1 2 3 4 5; do
  dnf install -y httpd && break
  echo "Echec de dnf (tentative $tentative), nouvel essai dans 15 s"
  sleep 15
done

if ! rpm -q httpd > /dev/null; then
  echo "ERREUR : httpd non installe apres 5 tentatives" >&2
  exit 1
fi

echo "Response coming from server ${server_name}" > /var/www/html/index.html
systemctl enable --now httpd
