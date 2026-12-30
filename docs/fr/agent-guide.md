# Guide des agents

[English](../agent-guide.md) · **Français** · [Español](../es/agent-guide.md) · [Italiano](../it/agent-guide.md) · [Deutsch](../de/agent-guide.md)

Ce guide s'adresse aux personnes qui relient les ordinateurs à GLPI et y installent des
logiciels. Les paramètres du module sont dans le [guide de l'administrateur](admin-guide.md).

GLPI remplit sa liste de matériel à partir de [GLPI Agent](https://github.com/glpi-project/glpi-agent),
installé sur chaque ordinateur. L'agent envoie de lui-même à GLPI le matériel et les logiciels
de l'ordinateur, environ une fois par jour. Quand le déploiement de paquets est activé, il
demande aussi à GLPI les logiciels à installer ou à supprimer.

```mermaid
flowchart LR
    A["GLPI Agent<br/>on a computer"] -- "HTTPS https://host/<br/>OAuth token" --> T["Traefik :443"]
    T --> G["GLPI<br/>native inventory"]
    T --> P["GLPI Inventory plugin<br/>deploy jobs"]
    G --> C[("Computers,<br/>software, devices")]
    G -. "request an inventory<br/>port 62354, optional" .-> A
```

L'agent se connecte à GLPI sur le port 443, par la même route que les pages web. GLPI ne
contacte l'agent que lorsque quelqu'un clique sur **Demander un inventaire** dans GLPI, voir la
dernière section.

## 1. Paramètres dans NethServer

Ouvrez la page **Paramètres** de l'instance, carte **Agents**.

- **Inventaire** : **Activé** permet à GLPI d'accepter les inventaires. **Géré dans GLPI**
  laisse les réglages d'inventaire de GLPI tels quels. Les instances installées avant
  l'existence de cette page démarrent dans cet état. Un inventaire configuré à la main continue
  donc de fonctionner.
- **Authentification des agents** : **Clés d'enrôlement** est la méthode recommandée. Chaque
  clé est un client OAuth de GLPI, une par client ou par site, et vous pouvez en supprimer une
  sans toucher aux autres. **Identifiant partagé** donne à tous les agents le même nom
  d'utilisateur et le même mot de passe. **Aucune authentification** permet à toute personne qui
  atteint le nom d'hôte d'envoyer de faux ordinateurs.
- **Déploiement de paquets** : installe et active le plugin GLPI Inventory. Voir la section 5.
  **Activé** ne peut pas être choisi tant que l'inventaire est désactivé ou que les agents ne
  s'authentifient pas : la raison s'affiche sous les options.

Les nouvelles instances démarrent avec l'inventaire activé, les clés d'enrôlement et le
déploiement désactivé.

## 2. Enrôler un ordinateur

Ouvrez la page **Enrôlement** de l'instance.

1. Avec les clés d'enrôlement, cliquez sur **Ajouter une clé d'enrôlement** et donnez-lui un
   nom, par exemple le client ou le site. Les commandes d'installation s'ouvrent. Avec un
   identifiant partagé ou sans authentification, cliquez sur
   **Afficher les commandes d'installation**.
2. Définissez le **Tag de l'agent**. Sa valeur par défaut est le nom de la clé. Les règles de
   GLPI peuvent l'utiliser pour placer l'ordinateur dans la bonne entité.
3. Copiez la commande du système d'exploitation et lancez-la sur l'ordinateur :
   - **Windows** : dans PowerShell en administrateur.
   - **Linux** : en root, par exemple après `sudo -i`.
   - **macOS** : dans le Terminal. `sudo` demande le mot de passe administrateur.

Chaque commande tient sur une ligne. Elle télécharge depuis GitHub le script d'enrôlement de
cette version du module, [`scripts/enroll.sh`](../../scripts/enroll.sh) ou
[`scripts/enroll.ps1`](../../scripts/enroll.ps1). Le script installe Perl quand il manque, comme
sur un Rocky Linux minimal, installe GLPI Agent depuis ses releases GitHub, écrit ses réglages
dans un fichier que seul root peut lire, et envoie un premier inventaire. Il se termine par
`GLPI Agent 1.21 is linked to ...`, ou par la raison de l'échec : identifiants refusés,
certificat changé, inventaire désactivé. Quelques secondes plus tard, l'ordinateur apparaît sur
la page **Agents**, et dans **Parc > Ordinateurs** de GLPI.

Le script vérifie le SHA-256 de l'installateur avant de l'exécuter. Pour la version de l'agent
du module, les sommes de contrôle sont écrites dans le script lui-même, et la sortie indique
`verified with this script`. Une autre version, donnée avec `--version` ou `-Version`, utilise
la liste `glpi-agent-<version>.sha256` publiée avec sa release, et la sortie indique
`verified with the list published with the release`. Cette seconde vérification est plus
faible : la liste vient du même endroit que l'installateur. Elle détecte donc un
téléchargement abîmé, pas une release remplacée. Une mauvaise somme de contrôle, ou l'absence
de somme de contrôle, arrête le script avant l'installation de l'agent.

Relancez la même commande pour changer les réglages d'un ordinateur, par exemple après la
régénération d'un secret : un agent déjà installé est seulement reconfiguré. L'ordinateur doit
pouvoir atteindre `raw.githubusercontent.com` et `github.com`. Sur un réseau fermé, téléchargez
d'abord le script et l'installateur de l'agent. Les scripts ne lisent pas d'installateur ni de
liste en local : vérifiez l'installateur à la main avec `glpi-agent-<version>.sha256` de sa
release, avec `sha256sum <file>` sur Linux, `shasum -a 256 <file>` sur macOS, ou
`Get-FileHash -Algorithm SHA256 <file>` dans PowerShell.

Les commandes contiennent le secret de la clé. Toute personne qui le possède peut envoyer des
ordinateurs à GLPI. Ne les donnez qu'aux personnes qui installent les agents.

NethServer n'affiche le secret qu'une fois, à la création de la clé. Copiez alors les
commandes. Plus tard, un clic sur le nom de la clé propose **Régénérer le secret** : de
nouvelles commandes sont données, et chaque ordinateur installé avec l'ancien secret s'arrête
tant qu'il ne les a pas exécutées. L'identifiant partagé de l'authentification basique
fonctionne de la même façon. Un Super-Admin de GLPI peut toujours lire le secret dans
**Configuration > Clients OAuth**.

Pour couper les ordinateurs d'une clé, utilisez **Supprimer la clé d'enrôlement** dans son
menu. Leur prochain inventaire est refusé. Les ordinateurs déjà dans GLPI restent.

Si l'agent signale une erreur, lancez `glpi-agent --force --debug` sur l'ordinateur :

- `403 Inventory is disabled` : l'inventaire est désactivé dans les paramètres.
- `401` : la clé a été supprimée, ou le secret est faux.
- `certificate verify failed` : le certificat de GLPI a changé depuis l'installation. Relancez
  les commandes, ou activez Let's Encrypt dans les paramètres.

## 3. Gérer vous-même l'inventaire dans GLPI

Avec **Géré dans GLPI**, NethServer ne change rien. Activez l'inventaire dans GLPI, dans
**Administration > Inventaire**, et choisissez l'**Authentification des agents**. Pour OAuth,
créez un client dans **Configuration > Clients OAuth** avec le grant **Client credentials** et
le scope **inventory**.

La page **Agents** liste toujours les agents. Avec l'authentification basique définie dans GLPI,
la régénération sur la page **Enrôlement** remplace votre mot de passe par un nouveau. Avec
OAuth configuré à la main, utilisez vos propres ID client et secret dans les commandes.

### Nom d'hôte et certificat

Les agents conservent le nom d'hôte. Dès que GLPI connaît un agent, la page **Paramètres** le
verrouille. **Changer le nom d'hôte** demande une confirmation, puis le déverrouille pour un
vrai déménagement. Chaque ordinateur a alors besoin de la nouvelle commande d'installation.

Let's Encrypt peut être activé ou désactivé à tout moment. Les agents vérifient le certificat
comme d'habitude, et font aussi confiance à l'empreinte du certificat auto-signé du nœud,
épinglée à l'installation. Un certificat Let's Encrypt passe la vérification habituelle, et ses
renouvellements ne changent rien. Au retour sur le certificat auto-signé, l'empreinte épinglée
correspond. Ce certificat appartient au nœud et dure 10 ans. Une restauration sur un autre
nœud, ou un nouveau Traefik, en donne un nouveau : les ordinateurs installés sans Let's Encrypt
ont alors à nouveau besoin de la commande d'installation.

## 4. Mettre à jour les agents

Les commandes d'installation donnent la version de l'agent du module. Quand une nouvelle
version du module l'augmente, la liste **Agents** marque les agents plus anciens
**Obsolète**, et la page État les compte. Un agent ne se met jamais à jour de lui-même :
l'installateur installe des paquets locaux, en dehors de tout dépôt.

La liste a deux autres marques. **Silencieux** désigne un agent sans contact depuis 7 jours.
**Aucun inventaire** désigne un agent qui a contacté GLPI mais n'a jamais envoyé d'inventaire
complet : GLPI crée l'agent à son premier contact et l'ordinateur seulement avec un inventaire.
Cet agent n'a donc aucun ordinateur dans **Parc > Ordinateurs**. Supprimez-le dans GLPI, dans
**Administration > Inventaire > Agents**, s'il s'agit d'un reste.

Cliquez sur **Mettre à jour les agents** sur la page **Agents**. Quand des agents sont
obsolètes, le bouton affiche **Mettre à jour 1 agent** ou **Mettre à jour N agents**. La fenêtre
donne deux jeux de commandes, l'un à lancer à la main et l'autre pour le déploiement GLPI. Ils
ne demandent aucun secret : l'ordinateur garde sa clé, son tag et ses réglages.

![Fenêtre de mise à jour des agents](../images/deploy/win-agent-update-modal.png)

### À la main, sur un ordinateur

Lancez la commande de la partie **Un ordinateur** comme pour l'installation : dans PowerShell en
administrateur sur Windows, en root sur Linux, dans le Terminal sur macOS. Elle se termine par
`GLPI Agent updated from 1.21 to 1.23`. Sur un ordinateur déjà à jour, elle affiche
`GLPI Agent 1.21 is already installed` et s'arrête.

Une mise à jour vérifie l'installateur de la même façon qu'une installation, avant de
l'exécuter. Voir [Enrôler un ordinateur](#2-enrôler-un-ordinateur).

### Avec le déploiement GLPI, sur tous les ordinateurs

Cela nécessite le déploiement de paquets, voir la section suivante.

1. Créez un paquet par système, par exemple **GLPI Agent update (Windows)**, avec une action
   **Commande** : la ligne de commande de la partie **Tous les ordinateurs** pour ce système, et la
   vérification **Le code de retour est égal à** `0`. Une commande Windows échoue sur Linux. Ne
   mélangez donc pas les systèmes dans un même paquet.
2. Envoyez chaque paquet avec une tâche aux ordinateurs de son système. Un
   **Groupe dynamique** sur le nom du système d'exploitation garde la liste à jour au fil des
   arrivées et des départs d'ordinateurs.

L'agent se remplace lui-même. La commande ne fait donc que programmer la mise à jour 30
secondes plus tard : une tâche planifiée nommée **GLPI Agent update** sur Windows,
`systemd-run` sur Linux, un shell en arrière-plan sur macOS. Le job se termine aussitôt avec
succès, puis l'agent affiche sa nouvelle version à son contact suivant. Sur un ordinateur déjà
à jour, la commande ne fait rien et le job se termine aussi avec succès.

Sur Windows 11, un ordinateur déjà à la version du module a exécuté le paquet avec succès et a
gardé son agent. Une mise à jour depuis une version plus ancienne n'a pas été essayée sur
Windows pour ce guide.

### Garder les agents à jour

Laissez la tâche active, avec
**Permet la re-préparation de la tâche après son exécution** cochée. Un ordinateur qui était
éteint reçoit la mise à jour à son retour, et les autres ne font rien. Quand une nouvelle
version du module augmente la version de l'agent, la commande change : ouvrez à nouveau
**Mettre à jour les agents** et collez la nouvelle commande dans chaque paquet. GLPI refuse de
modifier un paquet tant qu'une tâche active l'utilise, avec **Modification refusée** :
décochez **Activé** sur la tâche, modifiez le paquet, puis cochez à nouveau la case.

Sur Debian et Ubuntu, l'installateur refuse d'installer une version plus ancienne par-dessus
une plus récente.

## 5. Déployer une application

Le déploiement de paquets permet à GLPI d'installer, de mettre à jour ou de supprimer des
logiciels sur les ordinateurs. Il exécute des commandes en tant que root ou SYSTEM sur tous les
agents. Ne donnez donc les droits de déploiement de GLPI qu'à des utilisateurs de confiance.

### L'activer

1. Dans **Paramètres**, réglez **Déploiement de paquets** sur **Activé** et enregistrez. Le
   module installe le plugin GLPI Inventory livré avec lui. Aucun accès à Internet n'est
   nécessaire.
2. Enrôlez à nouveau les ordinateurs avec les commandes de la page **Enrôlement**. Quand le
   déploiement est activé, les commandes ajoutent les tâches deploy et collect à l'agent, et le
   dirigent vers `https://host/plugins/glpiinventory/`. GLPI 12 ne donne les tâches de
   déploiement qu'à cette adresse. Les ordinateurs enrôlés auparavant continuent d'envoyer des
   inventaires, mais ne reçoivent aucune tâche tant qu'ils n'utilisent pas les nouvelles
   commandes.

La colonne **Tâches** de la page **Agents** affiche **Deploy** sur les ordinateurs qui peuvent
recevoir des tâches.

### Créer un paquet

L'exemple installe `htop` sur Debian, Ubuntu et Rocky Linux. Les captures d'écran viennent
d'une vraie exécution sur une instance de test.

1. Dans GLPI, ouvrez **Administration > GLPI Inventory**, puis
   **Déployer > Gestion de paquets**.

   ![Menu de déploiement de GLPI Inventory](../images/deploy/01-deploy-menu.png)

2. Cliquez sur **Ajouter**, donnez un nom au paquet, puis **Ajouter**.

   ![Nouveau paquet](../images/deploy/02-new-package.png)

3. Ouvrez l'onglet **Actions sur le paquet**. Il a quatre parties, chacune avec un **+** pour
   ajouter un élément :
   - Les **Audits** s'exécutent en premier et peuvent ignorer le paquet, par exemple
     **Le fichier existe**, **La clef de registre existe** ou
     **La valeur de la clef est égale à**. Utilisez-les pour ne rien faire quand le logiciel
     est déjà là.
   - Les **Fichiers** sont envoyés à l'ordinateur avant les actions. Téléversez ici un MSI ou un
     EXE, ou sélectionnez un fichier déjà présent dans le dossier du serveur GLPI. Uniquement
     de petits installateurs : chaque agent les télécharge depuis GLPI.
   - Les **Actions** s'exécutent dans l'ordre. Une action **Commande** exécute une ligne de
     commande. Les autres actions copient, déplacent, suppriment ou créent des fichiers et des
     dossiers.
   - Les **Interactions utilisateurs** affichent un message à la personne devant l'ordinateur,
     sur Windows.

4. Cliquez sur le **+** des **Actions**, choisissez le type **Commande**, remplissez
   **Libellé de l'action** et **exec**. Cliquez sur le **+** de **Exécution des contrôles**, et
   choisissez **Le code de retour est égal à** `0`, pour qu'une commande en échec s'affiche
   comme une erreur. Puis **Ajouter**.

   ![Action Commande](../images/deploy/03-command-action.png)

   ![Paquet prêt](../images/deploy/04-package-ready.png)

Exemples de commandes pour Linux :

| Système | Installer | Supprimer |
|---|---|---|
| Debian, Ubuntu | `DEBIAN_FRONTEND=noninteractive apt-get -y install htop` | `DEBIAN_FRONTEND=noninteractive apt-get -y remove htop` |
| Rocky, RHEL | `dnf -y install htop` | `dnf -y remove htop` |

Une seule commande peut couvrir Debian et Rocky, comme dans les captures d'écran :

```sh
if command -v dnf >/dev/null; then dnf -y install htop; else DEBIAN_FRONTEND=noninteractive apt-get -y install htop; fi
```

### Logiciels pour Windows

Les commandes ci-dessous ont été essayées sur Windows 11 avec GLPI Agent 1.21. Une action de
déploiement exécute sa commande en tant que **SYSTEM**, sans personne devant l'écran. Chaque
installateur doit donc s'exécuter en mode silencieux. La commande démarre dans un dossier de
travail de l'agent, sous `C:\Program Files\GLPI-Agent\var\`, où les fichiers du paquet sont
téléchargés. GLPI ne garde que les 10 dernières lignes de la sortie de chaque commande.

Il y a trois façons de faire, de la plus prévisible à la moins prévisible.

**1. Le fichier de l'installateur dans le paquet.** Dans la partie **Fichiers** du paquet,
choisissez le type **Télécharger depuis votre ordinateur** et le MSI ou l'EXE, jusqu'à 20 MiB.
L'agent le télécharge depuis GLPI, puis l'action l'exécute. Aucun accès à Internet et aucun
dépôt externe ne sont nécessaires, et la version est celle que vous avez testée. Les gros
fichiers chargent GLPI : les **Serveurs miroirs** du menu Déployer permettent aux ordinateurs
d'un site de les télécharger localement.

![Fichier d'un paquet](../images/deploy/win-01-msi-file.png)

L'action donne le nom du fichier seul, car la commande s'exécute dans le dossier du fichier :

![Action d'installation d'un MSI](../images/deploy/win-02-msi-action.png)

| Installateur | Installer | Supprimer |
|---|---|---|
| MSI | `msiexec /i "7z2601-x64.msi" /quiet /norestart` | `msiexec /x {23170F69-40C1-2702-2601-000001000000} /quiet /norestart` |
| EXE | l'option silencieuse de l'éditeur, souvent `/S`, `/silent` ou `/quiet` | le désinstallateur de l'éditeur, avec la même option |

Un MSI plus récent du même logiciel remplace le plus souvent l'ancien : 7-Zip 26.01 envoyé
par-dessus 7-Zip 25.01 a laissé un seul 7-Zip. La commande de suppression a besoin du code
produit du MSI. Pour le lire, envoyez un paquet avec cette commande, puis ouvrez son journal
dans **Exécutions des jobs** :

```bat
powershell -NoProfile -Command "Get-CimInstance Win32_Product | Where-Object Name -like '*7-Zip*' | Select-Object Name, IdentifyingNumber"
```

**2. winget.** Il est fourni avec Windows 11 et a un grand catalogue, mais c'est une
application propre à chaque utilisateur : le compte SYSTEM ne trouve pas `winget` dans son
chemin, et un simple `winget install` échoue dans une tâche de déploiement. Appelez-le par son
chemin complet, et ajoutez `--scope machine` pour que le logiciel soit installé pour tous les
utilisateurs :

```bat
powershell -NoProfile -Command "$w = Resolve-Path 'C:\Program Files\WindowsApps\Microsoft.DesktopAppInstaller_*_x64__8wekyb3d8bbwe\winget.exe' | Select-Object -Last 1; & $w install --id Notepad++.Notepad++ -e --silent --scope machine --accept-package-agreements --accept-source-agreements"
```

Ajoutez `--version 8.9.8` pour installer une version donnée. Pour supprimer le logiciel, la
même commande sert avec `uninstall --id Notepad++.Notepad++ -e --silent`. Les installateurs du
catalogue viennent des éditeurs. Quelques-uns ignorent l'option silencieuse : essayez-les
d'abord.

![Journal d'installation de winget](../images/deploy/win-08-winget-log.png)

Pour mettre à jour, utilisez `upgrade` à la place de `install`. Quand il n'y a rien à mettre à
jour, winget renvoie `0x8A15002B` et le job affiche une erreur :

![Mise à jour winget sans rien à mettre à jour](../images/deploy/win-09-winget-no-update-error.png)

Une vérification n'accepte qu'un seul code de retour, et deux vérifications ne s'additionnent
pas : l'agent s'arrête à la première qui échoue. La commande transforme donc elle-même ce code
en 0 :

```bat
powershell -NoProfile -Command "$w = Resolve-Path 'C:\Program Files\WindowsApps\Microsoft.DesktopAppInstaller_*_x64__8wekyb3d8bbwe\winget.exe' | Select-Object -Last 1; & $w upgrade --id Notepad++.Notepad++ -e --silent --scope machine --accept-package-agreements --accept-source-agreements; $c = $LASTEXITCODE; if ($c -eq -1978335189) { exit 0 }; exit $c"
```

![Action de mise à jour winget](../images/deploy/win-03-winget-action.png)

**3. Chocolatey.** Il est conçu pour s'exécuter sans surveillance en tant que SYSTEM, et
renvoie 0 quand il n'y a rien à faire. Il doit d'abord être installé, avec son propre paquet :

```bat
powershell -NoProfile -ExecutionPolicy Bypass -Command "[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor 3072; iex ((New-Object Net.WebClient).DownloadString('https://community.chocolatey.org/install.ps1'))"
```

Ensuite, chaque logiciel se gère avec une commande. Utilisez le chemin complet, car l'agent ne
lit un nouveau chemin qu'après son redémarrage :

| Tâche | Commande |
|---|---|
| Installer | `C:\ProgramData\chocolatey\bin\choco.exe install putty -y --no-progress` |
| Mettre à jour un logiciel | `C:\ProgramData\chocolatey\bin\choco.exe upgrade putty -y --no-progress` |
| Mettre à jour tout ce qu'il a installé | `C:\ProgramData\chocolatey\bin\choco.exe upgrade all -y --no-progress` |
| Supprimer | `C:\ProgramData\chocolatey\bin\choco.exe uninstall putty -y` |

Le dépôt public de Chocolatey limite les téléchargements, et ses paquets sont maintenus par des
bénévoles : pour de nombreux ordinateurs, un dépôt interne ou l'édition payante est plus sûr.

En bref : le fichier de l'installateur pour les logiciels importants, winget pour le reste sur
Windows 11, et Chocolatey quand il est déjà utilisé.

### Supprimer un logiciel

Créez un second paquet avec la commande de suppression des tableaux ci-dessus, et envoyez-le de
la même façon.

### L'envoyer aux ordinateurs

1. Ouvrez **Administration > GLPI Inventory**, puis **Tâches > Gestion des tâches**, et cliquez
   sur **Ajouter**. Nommez la tâche, cliquez sur **Ajouter**, puis cochez **Activé** et cliquez sur **Sauvegarder**.
   Une tâche qui n'est pas active ne s'exécute jamais.

   ![Tâche](../images/deploy/05-task.png)

2. Ouvrez l'onglet **Configuration du job**. Nommez le job, réglez **Méthode du module** sur
   **Déploiement de package**, puis **Ajouter**.
3. Cliquez sur **Cibles**, choisissez le type **Paquet** et le paquet, puis
   **Add Target Item** (ajouter la cible).

   ![Cible du job](../images/deploy/06-job-target.png)

4. Cliquez sur **Acteurs**, choisissez **Ordinateurs** et un ordinateur, puis
   **Add Actor Item** (ajouter l'acteur). Répétez pour chaque ordinateur, ou choisissez plutôt
   un groupe. Un **Groupe statique** est une liste fixe. Un **Groupe dynamique** est une
   recherche GLPI, par exemple tous les ordinateurs avec le tag `acme`, ou tous les
   ordinateurs sans Firefox parmi leurs logiciels. Cliquez sur **Modifier**.

   ![Cible et acteur du job](../images/deploy/07-job-actor.png)

   Un job peut envoyer plusieurs paquets : ils s'exécutent l'un après l'autre.

   ![Job avec plusieurs paquets](../images/deploy/win-05-job.png)

5. GLPI prépare le job en moins d'une minute. Chaque agent le récupère à son contact suivant.
   Pour l'exécuter maintenant, cliquez sur **Demander un inventaire** sur la page de
   l'ordinateur dans GLPI (voir la dernière section), ou lancez `glpi-agent --force` sur
   l'ordinateur. Sur Windows, dans PowerShell en administrateur :
   `& "C:\Program Files\GLPI-Agent\glpi-agent.bat" --force`.

L'onglet **Exécutions des jobs** de la tâche montre combien d'ordinateurs sont préparés, en
cours, en succès ou en erreur. Cliquez sur un état pour voir les ordinateurs et la sortie des
commandes : une commande en échec affiche son code de retour et ses dernières lignes.

![Exécutions des jobs](../images/deploy/08-job-executions.png)

![Exécutions des jobs sur Windows](../images/deploy/win-07-job-executions.png)

Un job en erreur est préparé à nouveau chaque minute, et s'exécute à nouveau à chaque contact de
l'agent jusqu'à ce qu'il réussisse. Corrigez le paquet, ou décochez **Activé** sur la tâche,
pour l'arrêter.

### Mettre à jour les logiciels selon une planification

Une tâche peut garder les logiciels à jour. Son paquet exécute une commande de mise à jour,
comme `choco upgrade all` ou la commande `upgrade` de winget ci-dessus. Cochez
**Permet la re-préparation de la tâche après son exécution** sur la tâche : après une exécution
réussie, GLPI prépare à nouveau le job. Il s'exécute donc à chaque contact de l'agent.
**Créneau horaire de préparation** et **Créneau horaire d'exécution** limitent les exécutions
aux heures que vous choisissez, par exemple la nuit. Cette option n'a pas été exécutée pour ce
guide : essayez-la d'abord sur un ordinateur.

![Formulaire de la tâche](../images/deploy/win-04-task-recurring.png)

### Laisser les utilisateurs installer eux-mêmes des logiciels

Dans le formulaire principal du paquet, choisissez un groupe dans
**Activer le déploiement à la demande pour le groupe suivant**. Les utilisateurs de ce groupe
trouvent alors le paquet dans l'interface simplifiée de GLPI, et l'installent sur leur propre
ordinateur.

## 6. Demander un inventaire depuis GLPI

GLPI peut demander un inventaire à un agent immédiatement, avec le bouton
**Demander un inventaire** d'un ordinateur, dans la partie **Informations d'inventaire** de sa
page. L'agent exécute alors aussi ses tâches de déploiement en attente. **Statut de l'agent**
indique si GLPI atteint l'agent.

![Demander un inventaire](../images/deploy/win-06-request-inventory.png)

Les commandes d'installation l'autorisent depuis l'adresse définie dans la fenêtre
d'installation, par défaut le nom du serveur GLPI. L'agent résout à nouveau un nom chaque
minute. Derrière un routeur ou dans un cloud, GLPI atteint l'ordinateur depuis son adresse
publique : donnez un nom qui pointe vers elle, une adresse IP, ou un réseau comme 10.0.0.0/24.
Ouvrez le port 62354/tcp sur l'ordinateur pour cette adresse.
