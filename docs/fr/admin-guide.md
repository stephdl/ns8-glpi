# Guide de l'administrateur

[English](../admin-guide.md) · **Français** · [Español](../es/admin-guide.md) · [Italiano](../it/admin-guide.md) · [Deutsch](../de/admin-guide.md)

Ce guide s'adresse à l'administrateur NS8 qui exploite le module. Les personnes qui utilisent
GLPI ont leur propre [guide de l'utilisateur](user-guide.md). Le fonctionnement interne du
module est décrit dans [architecture](architecture.md).

Les exemples utilisent l'instance `glpi1`.

## Installation

```sh
add-module ghcr.io/stephdl/glpi:latest 1
```

La commande renvoie le nom de l'instance, par exemple `glpi1`.

Le volume `glpi-data` peut être placé sur un disque supplémentaire à l'installation. Il
contient la configuration de GLPI, la clé de chiffrement, les documents et les plugins du
marketplace. Plusieurs instances peuvent fonctionner sur un même nœud, chacune avec son propre
nom d'hôte.

## Pages du module

**État** affiche les services, les images et les volumes, avec un bouton pour ouvrir GLPI et un
autre pour redémarrer l'application. Ses cartes **Santé de GLPI** sont décrites plus bas.

**Agents** liste les agents GLPI et donne les commandes de mise à jour.

**Enrôlement** crée les clés d'enrôlement et donne les commandes d'installation.

**Paramètres** a une carte par sujet : **Accès web** (nom d'hôte, Let's Encrypt), **Général**
(langue par défaut, expéditeur des emails), **Administrateur local** (mot de passe du compte
`glpi`), **Utilisateurs du domaine** (domaine utilisateur, groupe des administrateurs,
synchronisation quotidienne) et **Agents** (inventaire, authentification des agents,
déploiement de paquets). Un seul bouton **Enregistrer les paramètres** les enregistre tous.

**À propos** affiche la version de GLPI à côté de la version du module.

## Paramètres

Remplissez la page Paramètres, ou lancez `configure-module` :

```sh
api-cli run module/glpi1/configure-module --data - <<EOF
{
  "host": "glpi.example.org",
  "lets_encrypt": false,
  "language": "en_GB",
  "user_domain": "ad.example.org",
  "admin_group": "Domain Admins",
  "ldap_sync": true,
  "mail_from": "",
  "admin_password": "Choose,a-strong1"
}
EOF
```

Lisez les paramètres avec `api-cli run module/glpi1/get-configuration`. La commande ne renvoie
jamais le mot de passe. Elle indique seulement si un mot de passe est défini.

### Champs

Tous les champs sont obligatoires, sauf `admin_password`, `inventory`, `inventory_auth` et
`deploy`.

- `host` : nom d'hôte de GLPI, avec au moins un point. Il ne doit pas être utilisé par une
  autre route de Traefik. HTTP est toujours redirigé vers HTTPS.
- `lets_encrypt` : demander un certificat Let's Encrypt (true/false). Nécessite un nom public
  qui pointe vers le nœud.
- `language` : langue par défaut de GLPI : `en_GB`, `en_US`, `fr_FR`, `it_IT`, `es_ES`,
  `de_DE`, `pt_PT`, `pt_BR` ou `nl_NL`. Chaque utilisateur peut la changer dans ses
  préférences.
- `user_domain` : domaine utilisateur NS8 pour la connexion LDAP, OpenLDAP ou Active
  Directory. Il doit exister dans le cluster. Vide pour les comptes locaux uniquement.
- `admin_group` : groupe du domaine utilisateur dont les membres reçoivent le profil
  Super-Admin. Vide pour aucun. Ignoré sans domaine utilisateur.
- `ldap_sync` : synchroniser les utilisateurs du domaine tous les jours (true/false). Toujours
  désactivé sans domaine utilisateur.
- `mail_from` : expéditeur des notifications de GLPI. Vide signifie `noreply@<host>`.
- `admin_password` : mot de passe du compte local `glpi`. Au moins 8 caractères, avec une
  lettre minuscule, une lettre majuscule, un chiffre et un symbole. Obligatoire à la première
  configuration. Omettez-le ensuite pour garder le mot de passe actuel.
- `inventory` : inventaire GLPI depuis GLPI Agent : `enabled`, `disabled` ou `unmanaged`.
  `unmanaged` laisse les réglages de GLPI tels quels. Omettez-le pour garder la valeur
  actuelle.
- `inventory_auth` : mode d'authentification des agents : `client_credentials` (clés
  d'enrôlement), `basic_auth` (un identifiant partagé) ou `none`. Omettez-le pour garder la
  valeur actuelle.
- `deploy` : déploiement de paquets avec le plugin GLPI Inventory : `enabled`, `disabled` ou
  `unmanaged`. `enabled` est refusé quand l'inventaire est désactivé ou que les agents ne
  s'authentifient pas. Omettez-le pour garder la valeur actuelle.

L'enregistrement des paramètres ne redémarre rien, sauf si le nom d'hôte a changé. Dans ce cas,
le pod redémarre pour que le serveur de messagerie voie le nouveau nom.

### Ce que le module écrit dans GLPI

À chaque configuration, mise à jour du module, changement de smarthost et changement de domaine
utilisateur, le module écrit ses paramètres dans GLPI :

- l'URL `https://<host>`, la langue par défaut et l'expéditeur,
- le mot de passe de `glpi`, quand un nouveau a été donné,
- les comptes de démonstration `tech`, `normal` et `post-only`, désactivés à nouveau,
- les réglages de messagerie du smarthost du cluster,
- l'annuaire LDAP `ns8-<domain>` et la règle `NS8 administrators group`.

Une modification de ces éléments depuis l'interface de GLPI est écrasée. Tout le reste vous
appartient : profils, entités, règles, plugins, modèles de notification.

Le compte interne `glpi-system` est conservé. GLPI l'utilise pour les actions automatiques, et
personne ne peut se connecter avec lui.

Pour écrire à nouveau les paramètres à la main :

```sh
runagent -m glpi1 glpi-apply-config
```

## Utilisateurs et groupes

Les utilisateurs du domaine se connectent avec leur compte du domaine : le `sAMAccountName` sur
Active Directory, le `uid` sur OpenLDAP. Les comptes Active Directory désactivés ne peuvent pas
se connecter. GLPI crée le compte à la première connexion avec le profil Self-Service, et met à
jour les données de l'utilisateur à chaque connexion.

Les membres de `admin_group` reçoivent le profil Super-Admin sur l'entité racine et ses
sous-entités. Leur session s'ouvre avec ce profil. Si le groupe n'existe plus dans le domaine,
la règle est supprimée et ils se connectent en Self-Service.

Avec `ldap_sync`, la minuterie `glpi-ldap-sync.timer` s'exécute une fois par jour, à un moment
aléatoire dans la première heure. Elle met à jour les noms et les emails, désactive les
utilisateurs retirés du domaine, et les réactive s'ils reviennent.

Le compte local `glpi` fonctionne toujours, même quand le domaine est indisponible.

### Quand le domaine utilisateur disparaît

Si le domaine utilisateur est injoignable, l'annuaire LDAP et la règle des administrateurs sont
conservés tels quels.

Si le domaine utilisateur est retiré du cluster, l'annuaire LDAP est désactivé mais pas
supprimé. Les comptes locaux fonctionnent toujours. La page Paramètres garde le domaine, le
groupe des administrateurs et la synchronisation, et affiche un avertissement. Quand le domaine
revient, ses utilisateurs peuvent se reconnecter sans rien faire. Il en va de même après une
restauration, un clonage ou un déplacement sur un cluster sans ce domaine.

## Email

GLPI envoie ses notifications par le smarthost du cluster. Les notifications ne sont activées
que lorsque le smarthost est configuré. Sans lui, GLPI n'envoie rien. Un changement de
smarthost est pris en compte par GLPI immédiatement.

Le nom d'hôte du pod est le nom d'hôte de GLPI. L'EHLO SMTP utilise donc le FQDN.

## Inventaire avec GLPI Agent

GLPI remplit sa liste de matériel à partir de GLPI Agent, installé sur chaque ordinateur. La
carte **Agents** des paramètres active l'inventaire, choisit le mode d'authentification des
agents, et active le déploiement de paquets. **Géré dans GLPI** ne touche pas aux réglages de
GLPI : les instances installées avant l'existence de ces paramètres démarrent dans cet état. La
page **Enrôlement** crée les clés d'enrôlement et donne les commandes d'installation. La page
**Agents** liste les agents et donne les commandes de mise à jour. Les détails sont dans le
[guide des agents](agent-guide.md).

Le déploiement de paquets installe le plugin GLPI Inventory livré avec le module. Si vous le
désactivez, le plugin est désactivé mais ses paquets et ses tâches sont conservés. Un plugin
installé à la main depuis le marketplace n'est jamais remplacé. Son utilisation est décrite dans le
[guide de déploiement](deploy-guide.md).

## Santé de GLPI sur la page État

Les cartes **Santé de GLPI** de la page État affichent les agents vus aujourd'hui et ceux qui
sont silencieux depuis 7 jours, l'authentification des agents et le plugin de déploiement, les
emails en attente ou en échec, et la dernière exécution des actions automatiques de GLPI. Un
avertissement apparaît quand les agents ne s'authentifient pas, quand l'inventaire n'a aucune
méthode d'authentification, quand des emails échouent, ou quand les actions automatiques ne se
sont pas exécutées depuis 15 minutes. Le conteneur les lance chaque minute : un silence plus
long signifie qu'elles se sont arrêtées, et les emails et les tâches de déploiement attendent.
Redémarrez alors l'application.

## Fuseau horaire

GLPI utilise le fuseau horaire du nœud, pour PHP et pour la base de données. Le module le lit à
chaque démarrage de l'application. Après un changement du fuseau horaire du nœud, redémarrez
l'application depuis la page **État**.

Un fuseau horaire défini dans GLPI est prioritaire : le fuseau global dans
**Configuration > Générale > Valeurs par défaut**, et celui qu'un utilisateur définit dans ses
préférences. Quand le module ne peut pas lire le fuseau horaire du nœud, GLPI fonctionne en UTC
et le module écrit un avertissement dans le journal.

Les anciennes versions faisaient fonctionner GLPI en UTC. Lors de la mise à jour, deux sortes
d'horaires se comportent différemment.

Une date avec une heure garde son instant, et GLPI l'affiche en heure locale. Cela vaut pour
les tickets, et pour une heure saisie à la main, comme une tâche planifiée. L'heure affichée
change : une tâche planifiée à 14:00 en UTC s'affiche à 15:00 à Paris en hiver.

Une heure sans date garde sa valeur, et désigne maintenant l'heure locale. Cela vaut pour les
heures des calendriers, les heures de support des contrats, et la plage d'exécution des actions
automatiques. Un calendrier de 08:00 à 20:00 était en UTC et est maintenant en heure locale.
Les nouvelles échéances des SLA et les exécutions des actions automatiques le suivent. Si vous
aviez décalé ces heures pour compenser UTC, remettez-les.

Après la mise à jour, vérifiez les tâches planifiées, les calendriers, les heures des contrats
et les plages d'exécution des actions automatiques.

Dans un fuseau avec heure d'été, la page **État** peut signaler pendant une heure au maximum
chaque automne, lors de l'heure répétée, que les actions automatiques sont arrêtées.

GLPI ne convertit les dates que lorsque `use_timezones` vaut true dans `config_db.php`, dans le
volume `glpi-data`. C'est le cas après une installation. Si quelqu'un l'a désactivé, PHP et la
base de données ne sont plus d'accord et les nouvelles dates sont fausses. Réactivez-le, puis
redémarrez l'application :

```sh
runagent -m glpi1 podman exec -ti glpi-app php /var/www/glpi/bin/console database:enable_timezones
```

## Sauvegarde, restauration, clonage et déplacement

La sauvegarde contient un export de la base de données, les mots de passe de la base de données
et le volume `glpi-data`. Les mots de passe doivent correspondre à `config_db.php`, enregistré
dans le volume. Ils sont donc sauvegardés ensemble. Les caches, les sessions, les fichiers
temporaires et les journaux de GLPI ne sont pas dans la sauvegarde. Les utilisateurs doivent
donc se reconnecter après une restauration.

La sauvegarde d'une instance configurée nécessite que MariaDB fonctionne, car l'export est fait
à partir de lui. Si MariaDB ne fonctionne pas, ou si l'export échoue, la sauvegarde échoue avec
un message dans le journal. Les anciennes sauvegardes restent. Démarrez GLPI et relancez la
sauvegarde.

Une instance qui n'a jamais été configurée n'a pas de base de données. Elle peut être
sauvegardée et restaurée, et elle reste non configurée après la restauration, avec les valeurs
par défaut d'une nouvelle installation.

Une restauration, un clonage et un déplacement donnent une copie identique : même nom d'hôte,
mêmes paramètres, mêmes données et même mot de passe `glpi`. Si le domaine utilisateur n'est
pas dans le cluster, seuls les comptes locaux peuvent se connecter tant qu'il n'est pas revenu.

Une restauration sur place remplace l'instance. L'ancienne instance est supprimée à la fin de
la restauration, et le nom d'hôte peut ne pas répondre pendant quelques secondes à ce moment.

Un clonage, ou une restauration à côté d'une source en fonctionnement, donne une copie avec le
même nom d'hôte. L'une ou l'autre des instances peut répondre sur ce nom. Donnez donc à l'une
d'elles un nouveau nom d'hôte dans les Paramètres. Si GLPI connaît déjà des agents, utilisez
d'abord **Changer le nom d'hôte**.

Let's Encrypt est désactivé après une restauration, un clonage ou un déplacement, car le DNS
peut ne pas encore pointer vers le nœud. Réactivez-le dans les Paramètres quand le DNS pointe
vers le nœud.

Un email encore dans la file d'attente de GLPI au moment de la sauvegarde peut être envoyé deux
fois.

Une sauvegarde faite avec la version 1.1.0 ou antérieure ne peut pas être restaurée tant que sa
source est installée, même sur place. La restauration installe la version qui a fait la
sauvegarde, et cette version refuse le nom d'hôte de la source. Quand une telle restauration
réussit, elle garde le réglage Let's Encrypt de la sauvegarde.

## Mise à niveau

L'image GLPI met à jour le schéma de la base de données au démarrage quand sa version change.
MariaDB met aussi à jour ses propres tables. Après une mise à jour, le module écrit à nouveau
ses paramètres dans GLPI.

Sauvegardez l'instance avant une mise à niveau vers une nouvelle version majeure de GLPI, et
vérifiez que vos plugins la prennent en charge. Renovate ouvre les pull requests de mise à jour
des images. Il reste sur la branche MariaDB 12.3, et ne fusionne jamais de lui-même une version
majeure de GLPI.

## Désinstallation

```sh
remove-module --no-preserve glpi1
```

Le module libère le domaine utilisateur. Le core supprime la route Traefik.

## Dépannage

Lisez les journaux du module dans l'interface NS8, ou sur le nœud :

```sh
journalctl _UID=$(id -u glpi1) -f
```

Affichez l'environnement du module :

```sh
runagent -m glpi1 env
```

Lancez la console de GLPI :

```sh
runagent -m glpi1 podman exec -ti glpi-app php /var/www/glpi/bin/console list
```

Lancez maintenant la synchronisation des utilisateurs :

```sh
runagent -m glpi1 systemctl --user start glpi-ldap-sync.service
```

Le premier démarrage prend environ une minute : GLPI installe sa base de données. Les
paramètres sont transmis à GLPI dès qu'il répond, dans un délai de 10 minutes.

Les utilisateurs du domaine ne peuvent pas se connecter : vérifiez que le domaine est
joignable, puis lancez `glpi-apply-config` et lisez sa sortie. Elle indique l'étape qui a
échoué.

Pas d'email : vérifiez le smarthost dans les paramètres du cluster, puis lancez à nouveau
`glpi-apply-config`.
