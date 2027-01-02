# Guide de déploiement

[English](../deploy-guide.md) · **Français** · [Español](../es/deploy-guide.md) · [Italiano](../it/deploy-guide.md) · [Deutsch](../de/deploy-guide.md)

Ce guide s'adresse aux personnes qui installent, mettent à jour ou suppriment des logiciels sur les
ordinateurs avec GLPI. Les ordinateurs doivent d'abord être reliés à GLPI, voir le
[guide des agents](agent-guide.md).

**En bref :** activez le déploiement, créez un **paquet** qui contient la commande à exécuter, puis une
**tâche** qui l'envoie aux ordinateurs.

> **Réservé aux utilisateurs de confiance.** Le déploiement de paquets exécute des commandes en tant que
> root ou SYSTEM sur tous les agents. Donnez les droits de déploiement de GLPI avec prudence.

| Je veux | Aller à |
|---|---|
| Partir de zéro | [Activer le déploiement](#activer-le-déploiement), [Créer un paquet](#créer-un-paquet), [Envoyer le paquet aux ordinateurs](#envoyer-le-paquet-aux-ordinateurs) |
| Voir pourquoi un job a échoué | [Suivre le résultat](#suivre-le-résultat) |
| Trouver la bonne commande | [Commandes pour Linux](#commandes-pour-linux), [Commandes pour Windows](#commandes-pour-windows) |
| Supprimer un logiciel | [Supprimer un logiciel](#supprimer-un-logiciel) |
| Garder les logiciels à jour | [Mettre à jour les logiciels selon une planification](#mettre-à-jour-les-logiciels-selon-une-planification) |
| Laisser le choix aux utilisateurs | [Laisser les utilisateurs installer eux-mêmes des logiciels](#laisser-les-utilisateurs-installer-eux-mêmes-des-logiciels) |

## Activer le déploiement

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

## Créer un paquet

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

Les commandes à mettre dans **exec** sont dans [Commandes pour Linux](#commandes-pour-linux) et
[Commandes pour Windows](#commandes-pour-windows).

## Envoyer le paquet aux ordinateurs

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
   l'ordinateur dans GLPI (voir le
   [guide des agents](agent-guide.md#demander-un-inventaire-depuis-glpi)), ou lancez `glpi-agent --force` sur
   l'ordinateur. Sur Windows, dans PowerShell en administrateur :
   `& "C:\Program Files\GLPI-Agent\glpi-agent.bat" --force`.

## Suivre le résultat

L'onglet **Exécutions des jobs** de la tâche montre combien d'ordinateurs sont préparés, en
cours, en succès ou en erreur. Cliquez sur un état pour voir les ordinateurs et la sortie des
commandes : une commande en échec affiche son code de retour et ses dernières lignes.

![Exécutions des jobs](../images/deploy/08-job-executions.png)

![Exécutions des jobs sur Windows](../images/deploy/win-07-job-executions.png)

Un job en erreur est préparé à nouveau chaque minute, et s'exécute à nouveau à chaque contact de
l'agent jusqu'à ce qu'il réussisse. Corrigez le paquet, ou décochez **Activé** sur la tâche,
pour l'arrêter.

## Commandes pour Linux

| Système | Installer | Supprimer |
|---|---|---|
| Debian, Ubuntu | `DEBIAN_FRONTEND=noninteractive apt-get -y install htop` | `DEBIAN_FRONTEND=noninteractive apt-get -y remove htop` |
| Rocky, RHEL | `dnf -y install htop` | `dnf -y remove htop` |

Une seule commande peut couvrir Debian et Rocky, comme dans les captures d'écran :

```sh
if command -v dnf >/dev/null; then dnf -y install htop; else DEBIAN_FRONTEND=noninteractive apt-get -y install htop; fi
```

## Commandes pour Windows

Il y a trois façons de faire, de la plus prévisible à la moins prévisible :

| Méthode | À utiliser pour |
|---|---|
| [Fichier de l'installateur](#fichier-de-linstallateur) | les logiciels importants |
| [winget](#winget) | le reste, sur Windows 11 |
| [Chocolatey](#chocolatey) | quand il est déjà utilisé |

Les commandes ci-dessous ont été essayées sur Windows 11 avec GLPI Agent 1.21. Une action de
déploiement exécute sa commande en tant que **SYSTEM**, sans personne devant l'écran. Chaque
installateur doit donc s'exécuter en mode silencieux. La commande démarre dans un dossier de
travail de l'agent, sous `C:\Program Files\GLPI-Agent\var\`, où les fichiers du paquet sont
téléchargés. GLPI ne garde que les 10 dernières lignes de la sortie de chaque commande.

### Fichier de l'installateur

Dans la partie **Fichiers** du paquet,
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

### winget

winget est fourni avec Windows 11 et a un grand catalogue, mais c'est une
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

### Chocolatey

Chocolatey est conçu pour s'exécuter sans surveillance en tant que SYSTEM, et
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

## Supprimer un logiciel

Créez un second paquet avec la commande de suppression du système, prise dans
[Commandes pour Linux](#commandes-pour-linux) ou
[Commandes pour Windows](#commandes-pour-windows), et envoyez-le de la même façon.

## Mettre à jour les logiciels selon une planification

Une tâche peut garder les logiciels à jour. Son paquet exécute une commande de mise à jour,
comme `choco upgrade all` ou la commande `upgrade` de winget ci-dessus. Cochez
**Permet la re-préparation de la tâche après son exécution** sur la tâche : après une exécution
réussie, GLPI prépare à nouveau le job. Il s'exécute donc à chaque contact de l'agent.
**Créneau horaire de préparation** et **Créneau horaire d'exécution** limitent les exécutions
aux heures que vous choisissez, par exemple la nuit. Cette option n'a pas été exécutée pour ce
guide : essayez-la d'abord sur un ordinateur.

![Formulaire de la tâche](../images/deploy/win-04-task-recurring.png)

## Laisser les utilisateurs installer eux-mêmes des logiciels

Dans le formulaire principal du paquet, choisissez un groupe dans
**Activer le déploiement à la demande pour le groupe suivant**. Les utilisateurs de ce groupe
trouvent alors le paquet dans l'interface simplifiée de GLPI, et l'installent sur leur propre
ordinateur.
