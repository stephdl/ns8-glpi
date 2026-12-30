# Guide de l'utilisateur

[English](../user-guide.md) · **Français** · [Español](../es/user-guide.md) · [Italiano](../it/user-guide.md) · [Deutsch](../de/user-guide.md)

Ce guide s'adresse aux personnes qui utilisent GLPI : les utilisateurs qui ouvrent des tickets
et les administrateurs qui les gèrent. Votre administrateur vous donne l'adresse, par exemple
`https://glpi.example.org/`.

## Connexion

Ouvrez l'adresse. Connectez-vous avec votre compte du domaine.
Utilisez votre nom d'utilisateur, pas votre adresse email.

Certains comptes n'existent que dans GLPI, comme l'administrateur local `glpi`. Ils se
connectent sur la même page.

## Votre profil

```mermaid
flowchart LR
    U["Domain user"] -- "first login" --> SS["Self-Service<br/>own tickets"]
    A["Member of the<br/>administrators group"] -- "first login" --> SA["Super-Admin<br/>everything"]
    SS -. "changed by an admin<br/>in GLPI" .-> O["Technician or<br/>other profile"]
```

GLPI crée votre compte à votre première connexion. Vous recevez le profil Self-Service : vous
ouvrez des tickets et suivez les vôtres. Les membres du groupe des administrateurs choisi par
votre administrateur NS8 reçoivent à la place le profil Super-Admin, et peuvent tout modifier.

Un administrateur GLPI peut vous donner un autre profil, comme Technicien, depuis l'interface
de GLPI.

Votre nom et votre email viennent du domaine, et sont mis à jour à chaque connexion.
Modifiez-les dans le domaine, pas dans GLPI.

## Langue

GLPI s'ouvre dans la langue par défaut choisie par votre administrateur. Changez-la dans vos
préférences, depuis le menu qui porte votre nom en haut à droite.

## Notifications

GLPI vous envoie un email quand un ticket que vous suivez change, si votre administrateur a
configuré l'email pour le cluster. L'expéditeur est l'adresse choisie par votre
administrateur, par exemple `noreply@glpi.example.org`.

## Quand vous partez

Quand votre compte est retiré du domaine, vous ne pouvez plus vous connecter. Avec la
synchronisation quotidienne, GLPI désactive aussi votre compte GLPI dans la journée. Vos
tickets restent. Si votre compte revient, GLPI le réactive.

Pour l'utilisation de GLPI lui-même, tickets, parc et base de connaissances, consultez la
[documentation de GLPI](https://glpi-user-documentation.readthedocs.io/).
