# Guide des agents

[English](../agent-guide.md) · **Français** · [Español](../es/agent-guide.md) · [Italiano](../it/agent-guide.md) · [Deutsch](../de/agent-guide.md)

Ce guide s'adresse aux personnes qui relient les ordinateurs à GLPI. Pour y installer des logiciels,
voir le [guide de déploiement](deploy-guide.md). Les paramètres du module sont dans le
[guide de l'administrateur](admin-guide.md).

**En bref :** ouvrez la page **Enrôlement**, ajoutez une clé, copiez la commande, lancez-la sur
l'ordinateur. L'ordinateur apparaît ensuite sur la page **Agents**.

| Je veux | Aller à |
|---|---|
| Choisir comment les agents se connectent | [Paramètres dans NethServer](#paramètres-dans-nethserver) |
| Relier un ordinateur | [Enrôler un ordinateur](#enrôler-un-ordinateur) |
| Changer ou supprimer une clé | [Gérer les clés d'enrôlement](#gérer-les-clés-denrôlement) |
| Réparer un agent qui signale une erreur | [Dépannage](#dépannage) |
| Mettre à jour les agents | [Mettre à jour les agents](#mettre-à-jour-les-agents) |
| Obtenir un inventaire maintenant | [Demander un inventaire depuis GLPI](#demander-un-inventaire-depuis-glpi) |
| Changer le nom d'hôte ou le certificat | [Nom d'hôte et certificat](#nom-dhôte-et-certificat) |
| Garder mes propres réglages d'inventaire GLPI | [Gérer vous-même l'inventaire dans GLPI](#gérer-vous-même-linventaire-dans-glpi) |

## Fonctionnement

[GLPI Agent](https://github.com/glpi-project/glpi-agent) est installé sur chaque ordinateur. Il envoie
de lui-même à GLPI le matériel et les logiciels de l'ordinateur, environ une fois par jour. Quand le
déploiement de paquets est activé, il demande aussi à GLPI les logiciels à installer ou à supprimer.

```mermaid
flowchart LR
    A["GLPI Agent<br/>on a computer"] -- "HTTPS https://host/<br/>OAuth token" --> T["Traefik :443"]
    T --> G["GLPI<br/>native inventory"]
    T --> P["GLPI Inventory plugin<br/>deploy jobs"]
    G --> C[("Computers,<br/>software, devices")]
    G -. "request an inventory<br/>port 62354, optional" .-> A
```

L'agent se connecte à GLPI sur le port 443, par la même route que les pages web. GLPI ne contacte
l'agent que lorsque quelqu'un clique sur **Demander un inventaire**, voir
[Demander un inventaire depuis GLPI](#demander-un-inventaire-depuis-glpi).

## Paramètres dans NethServer

Ouvrez la page **Paramètres** de l'instance, carte **Agents**. Les nouvelles instances démarrent avec
l'inventaire activé, les clés d'enrôlement et le déploiement désactivé.

| Paramètre | Choix | Effet |
|---|---|---|
| **Inventaire** | **Activé** | GLPI accepte les inventaires. |
| | **Géré dans GLPI** | Les réglages d'inventaire de GLPI restent tels quels. Les instances installées avant l'existence de cette page démarrent dans cet état. Un inventaire configuré à la main continue donc de fonctionner. |
| **Authentification des agents** | **Clés d'enrôlement** | Recommandé. Chaque clé est un client OAuth de GLPI, une par client ou par site. Vous pouvez en supprimer une sans toucher aux autres. |
| | **Identifiant partagé** | Tous les agents utilisent le même nom d'utilisateur et le même mot de passe. |
| | **Aucune authentification** | Toute personne qui atteint le nom d'hôte peut envoyer de faux ordinateurs. |
| **Déploiement de paquets** | **Activé** | Installe et active le plugin GLPI Inventory, voir le [guide de déploiement](deploy-guide.md). Ne peut pas être choisi tant que l'inventaire est désactivé ou que les agents ne s'authentifient pas : la raison s'affiche sous les options. |

## Enrôler un ordinateur

1. Ouvrez la page **Enrôlement** de l'instance. Avec les clés d'enrôlement, cliquez sur
   **Ajouter une clé d'enrôlement** et donnez-lui un nom, par exemple le client ou le site. Les
   commandes d'installation s'ouvrent. Avec un identifiant partagé ou sans authentification, cliquez
   sur **Afficher les commandes d'installation**.
2. Définissez le **Tag de l'agent**. Sa valeur par défaut est le nom de la clé. Les règles de GLPI
   peuvent l'utiliser pour placer l'ordinateur dans la bonne entité.
3. Copiez la commande du système d'exploitation et lancez-la sur l'ordinateur :
   - **Windows** : dans PowerShell en administrateur.
   - **Linux** : en root, par exemple après `sudo -i`.
   - **macOS** : dans le Terminal. `sudo` demande le mot de passe administrateur.

La commande se termine par `GLPI Agent 1.21 is linked to ...`, ou par la raison de l'échec :
identifiants refusés, certificat changé, inventaire désactivé. Quelques secondes plus tard,
l'ordinateur apparaît sur la page **Agents**, et dans **Parc > Ordinateurs** de GLPI.

Pour changer les réglages d'un ordinateur, relancez la commande. Un agent déjà installé est seulement
reconfiguré.

> **Gardez les commandes privées.** Elles contiennent le secret de la clé. Toute personne qui le possède
> peut envoyer des ordinateurs à GLPI. Ne les donnez qu'aux personnes qui installent les agents.

<details>
<summary>Ce que fait la commande</summary>

Elle tient sur une ligne. Elle télécharge depuis GitHub le script d'enrôlement de cette version du
module, [`scripts/enroll.sh`](../../scripts/enroll.sh) ou
[`scripts/enroll.ps1`](../../scripts/enroll.ps1). Ensuite, le script :

1. installe Perl quand il manque, comme sur un Rocky Linux minimal,
2. installe GLPI Agent depuis ses releases GitHub,
3. écrit ses réglages dans un fichier que seul root peut lire,
4. envoie un premier inventaire.

</details>

<details>
<summary>Comment l'installateur est vérifié</summary>

Le script vérifie le SHA-256 de l'installateur avant de l'exécuter. Une mauvaise somme de contrôle, ou
l'absence de somme de contrôle, arrête le script avant l'installation de l'agent.

| Version de l'agent | Origine de la somme de contrôle | La sortie indique |
|---|---|---|
| Celle du module | le script lui-même | `verified with this script` |
| Une autre, donnée avec `--version` ou `-Version` | la liste `glpi-agent-<version>.sha256` publiée avec sa release | `verified with the list published with the release` |

La seconde vérification est plus faible : la liste vient du même endroit que l'installateur. Elle
détecte donc un téléchargement abîmé, pas une release remplacée.

</details>

<details>
<summary>Réseau fermé, sans accès à GitHub</summary>

L'ordinateur doit pouvoir atteindre `raw.githubusercontent.com` et `github.com`. Sur un réseau fermé,
téléchargez d'abord le script et l'installateur de l'agent. Les scripts ne lisent pas d'installateur ni
de liste en local : vérifiez l'installateur à la main avec `glpi-agent-<version>.sha256` de sa release :

| Système | Commande |
|---|---|
| Linux | `sha256sum <file>` |
| macOS | `shasum -a 256 <file>` |
| Windows, dans PowerShell | `Get-FileHash -Algorithm SHA256 <file>` |

</details>

## Gérer les clés d'enrôlement

**Copiez les commandes à la création de la clé.** NethServer n'affiche le secret qu'une fois. Un
Super-Admin de GLPI peut toujours le lire dans **Configuration > Clients OAuth**.

**Secret perdu :** cliquez sur le nom de la clé, puis sur **Régénérer le secret**. De nouvelles commandes
sont données. Chaque ordinateur installé avec l'ancien secret s'arrête tant qu'il ne les a pas
exécutées. L'identifiant partagé fonctionne de la même façon.

**Couper les ordinateurs d'une clé :** utilisez **Supprimer la clé d'enrôlement** dans son menu. Leur
prochain inventaire est refusé. Les ordinateurs déjà dans GLPI restent.

## Dépannage

Lancez `glpi-agent --force --debug` sur l'ordinateur et cherchez l'erreur :

| Erreur | Cause | Solution |
|---|---|---|
| `403 Inventory is disabled` | L'inventaire est désactivé. | Activez-le dans les paramètres. |
| `401` | La clé a été supprimée, ou le secret est faux. | Lancez la commande d'installation d'une clé valide. |
| `certificate verify failed` | Le certificat de GLPI a changé depuis l'installation. | Relancez la commande d'installation, ou activez Let's Encrypt dans les paramètres. |

La page **Agents** marque aussi les agents à surveiller :

| Marque | Signification |
|---|---|
| **Obsolète** | L'agent est plus ancien que la version du module. Voir [Mettre à jour les agents](#mettre-à-jour-les-agents). |
| **Silencieux** | Aucun contact depuis 7 jours. |
| **Aucun inventaire** | L'agent a contacté GLPI mais n'a jamais envoyé d'inventaire complet. GLPI ne crée l'ordinateur qu'avec un inventaire. Il n'est donc pas dans **Parc > Ordinateurs**. S'il s'agit d'un reste, supprimez l'agent dans GLPI, dans **Administration > Inventaire > Agents**. |

## Mettre à jour les agents

Un agent ne se met jamais à jour de lui-même : l'installateur installe des paquets locaux, en dehors de
tout dépôt. Quand une nouvelle version du module augmente la version de l'agent, la liste **Agents**
marque les agents plus anciens **Obsolète** et la page État les compte.

Cliquez sur **Mettre à jour les agents** sur la page **Agents**. Quand des agents sont
obsolètes, le bouton affiche **Mettre à jour 1 agent** ou **Mettre à jour N agents**. La fenêtre
donne deux jeux de commandes, l'un à lancer à la main et l'autre pour le déploiement GLPI. Ils
ne demandent aucun secret : l'ordinateur garde sa clé, son tag et ses réglages.

![Fenêtre de mise à jour des agents](../images/deploy/win-agent-update-modal.png)

Sur Debian et Ubuntu, l'installateur refuse d'installer une version plus ancienne par-dessus
une plus récente.

### À la main, sur un ordinateur

Lancez la commande de la partie **Un ordinateur** comme pour l'installation : dans PowerShell en
administrateur sur Windows, en root sur Linux, dans le Terminal sur macOS. Elle se termine par
`GLPI Agent updated from 1.21 to 1.23`. Sur un ordinateur déjà à jour, elle affiche
`GLPI Agent 1.21 is already installed` et s'arrête.

L'installateur est vérifié de la même façon que pour une installation, voir [Enrôler un ordinateur](#enrôler-un-ordinateur).

### Avec le déploiement GLPI, sur tous les ordinateurs

Cela nécessite le déploiement de paquets, voir le [guide de déploiement](deploy-guide.md).

1. Créez un paquet par système, par exemple **GLPI Agent update (Windows)**. Une commande Windows
   échoue sur Linux. Ne mélangez donc pas les systèmes dans un même paquet.
2. Ajoutez-y une action **Commande** : la ligne de commande de la partie **Tous les ordinateurs** pour
   ce système, et la vérification **Le code de retour est égal à** `0`.
3. Envoyez chaque paquet avec une tâche aux ordinateurs de son système. Un **Groupe dynamique** sur le
   nom du système d'exploitation garde la liste à jour au fil des arrivées et des départs
   d'ordinateurs.
4. Pour garder les agents à jour, laissez la tâche active, avec
   **Permet la re-préparation de la tâche après son exécution** cochée. Un ordinateur qui était éteint
   reçoit la mise à jour à son retour, et les autres ne font rien.

**Quand une nouvelle version du module augmente la version de l'agent**, la commande change. Ouvrez à
nouveau **Mettre à jour les agents** et collez la nouvelle commande dans chaque paquet. GLPI refuse de
modifier un paquet tant qu'une tâche active l'utilise, avec **Modification refusée** : décochez
**Activé** sur la tâche, modifiez le paquet, puis cochez à nouveau la case.

<details>
<summary>Ce qui se passe sur l'ordinateur</summary>

L'agent se remplace lui-même. La commande ne fait donc que programmer la mise à jour 30
secondes plus tard : une tâche planifiée nommée **GLPI Agent update** sur Windows,
`systemd-run` sur Linux, un shell en arrière-plan sur macOS. Le job se termine aussitôt avec
succès, puis l'agent affiche sa nouvelle version à son contact suivant. Sur un ordinateur déjà
à jour, la commande ne fait rien et le job se termine aussi avec succès.

Sur Windows 11, un ordinateur déjà à la version du module a exécuté le paquet avec succès et a
gardé son agent. Une mise à jour depuis une version plus ancienne n'a pas été essayée sur
Windows pour ce guide.

</details>

## Demander un inventaire depuis GLPI

Sur la page d'un ordinateur dans GLPI, dans la partie **Informations d'inventaire**, cliquez sur
**Demander un inventaire**. L'agent envoie son inventaire immédiatement, et exécute aussi ses tâches de
déploiement en attente. **Statut de l'agent** indique si GLPI atteint l'agent.

![Demander un inventaire](../images/deploy/win-06-request-inventory.png)

GLPI doit atteindre l'ordinateur sur le port 62354/tcp. Ouvrez ce port sur l'ordinateur pour l'adresse
de GLPI. Les commandes d'installation autorisent la demande depuis l'adresse définie dans la fenêtre
d'installation, par défaut le nom du serveur GLPI. L'agent résout à nouveau un nom chaque minute.

Derrière un routeur ou dans un cloud, GLPI atteint l'ordinateur depuis son adresse publique : donnez un
nom qui pointe vers elle, une adresse IP, ou un réseau comme 10.0.0.0/24.

## Nom d'hôte et certificat

**Nom d'hôte.** Les agents le conservent. Dès que GLPI connaît un agent, la page **Paramètres** le
verrouille. **Changer le nom d'hôte** demande une confirmation, puis le déverrouille pour un vrai
déménagement. Chaque ordinateur a alors besoin de la nouvelle commande d'installation.

**Certificat.** Let's Encrypt peut être activé ou désactivé à tout moment. Une restauration sur un autre
nœud, ou un nouveau Traefik, donne un nouveau certificat auto-signé : les ordinateurs installés sans
Let's Encrypt ont alors à nouveau besoin de la commande d'installation.

<details>
<summary>Comment les agents vérifient le certificat</summary>

Les agents vérifient le certificat comme d'habitude, et font aussi confiance à l'empreinte du
certificat auto-signé du nœud, épinglée à l'installation. Un certificat Let's Encrypt passe la
vérification habituelle, et ses renouvellements ne changent rien. Au retour sur le certificat
auto-signé, l'empreinte épinglée correspond. Ce certificat appartient au nœud et dure 10 ans.

</details>

## Gérer vous-même l'inventaire dans GLPI

Avec **Géré dans GLPI**, NethServer ne change rien. Faites les réglages dans GLPI :

1. Activez l'inventaire dans **Administration > Inventaire**, et choisissez l'**Authentification des
   agents**.
2. Pour OAuth, créez un client dans **Configuration > Clients OAuth** avec le grant
   **Client credentials** et le scope **inventory**. Utilisez vos propres ID client et secret dans les
   commandes d'installation.

La page **Agents** liste toujours les agents. Avec l'authentification basique définie dans GLPI, la
régénération sur la page **Enrôlement** remplace votre mot de passe par un nouveau.
