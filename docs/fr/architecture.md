# Architecture

[English](../architecture.md) · **Français** · [Español](../es/architecture.md) · [Italiano](../it/architecture.md) · [Deutsch](../de/architecture.md)

Le fonctionnement interne de ns8-glpi. Pour l'utilisation quotidienne du module, consultez le
[guide de l'administrateur](admin-guide.md).

## Réseau

```mermaid
flowchart LR
    B[Browser]
    subgraph NS8["NS8 node"]
        T["Traefik :443"]
        LP["LDAP proxy<br/>of the node"]
        SH["smarthost<br/>on the node or remote"]
        subgraph Pod["rootless pod glpi, slirp4netns"]
            G["glpi-app<br/>Apache :80"]
            M["mariadb-app<br/>127.0.0.1:3306"]
        end
    end
    B -- "https://host/" --> T -- "127.0.0.1:TCP_PORT" --> G
    G --> M
    G -- "accountprovider = 10.0.2.2" --> LP
    G -- "SMTP" --> SH
```

Le core attribue un port TCP. Le pod publie Apache sur `127.0.0.1` du nœud avec ce port,
derrière Traefik. Rien d'autre n'est ouvert.

Le pod utilise slirp4netns avec `allow_host_loopback` : la boucle locale du nœud est
`10.0.2.2` à l'intérieur du pod. Le nom `accountprovider` pointe vers cette adresse. GLPI
atteint ainsi le proxy LDAP du nœud. Un smarthost sur `127.0.0.1` ou `localhost` du nœud est
aussi joint sur `10.0.2.2`.

GLPI fait confiance aux en-têtes `X-Forwarded-*`, puisque seul Traefik atteint le pod. Le
cookie de session est toujours sécurisé, car Traefik impose HTTPS.

## Composants

| Conteneur | Image | Rôle |
| --- | --- | --- |
| `glpi-app` | `docker.io/glpi/glpi` | GLPI, Apache et PHP |
| `mariadb-app` | `docker.io/mariadb`, branche 12.3 | base de données `glpi`, `utf8mb4` |

### Unités systemd

`glpi.service` crée le pod, avec le nom d'hôte de GLPI comme nom d'hôte. Il démarre
`mariadb-app.service`, qui attend que la base de données réponde, puis `glpi-app.service`. Le
point d'entrée de GLPI installe la base de données au premier démarrage, et met à jour son
schéma quand l'image change. MariaDB met à jour ses propres tables avec
`MARIADB_AUTO_UPGRADE`. Avant chaque démarrage de `glpi-app`, `expand-timezone` écrit le fuseau
horaire du nœud dans `state/php-timezone.ini`. GLPI définit ensuite le même fuseau sur sa
session de base de données.

`glpi-ldap-sync.timer` lance `glpi-ldap-sync.service` chaque jour, avec un délai aléatoire
d'une heure au maximum. Il exécute `ldap:synchronize_users` dans `glpi-app`, seulement quand
celui-ci fonctionne. `configure-module` active ou désactive la minuterie avec `ldap_sync`.

### Volumes et fichiers

| Volume ou fichier | Contenu |
| --- | --- |
| `glpi-data` | configuration de GLPI avec `config_db.php` et `glpicrypt.key`, documents, plugins du marketplace |
| `mysql-data` | données de MariaDB |
| `state/secrets/mariadb.env`, `state/secrets/glpi.env` | mots de passe de la base de données, aléatoires à `create-module` |
| `glpi/local_define.php` | proxy de confiance et en-têtes transmis |
| `glpi/php-ns8.ini` | cookie de session sécurisé |
| `state/php-timezone.ini` | `date.timezone` de PHP, écrit à chaque démarrage, absent de la sauvegarde |

## glpi-apply-config

`glpi-apply-config` transmet les paramètres du module à GLPI. Il s'exécute à la fin de
`configure-module`, après une mise à jour, et lors des événements de smarthost et de domaine
utilisateur. Il ne fait rien tant que `glpi-app` est arrêté. Il attend jusqu'à 10 minutes
qu'Apache réponde, car le premier démarrage installe la base de données.

Il écrit les paramètres dans un fichier d'environnement privé, jamais sur la ligne de commande,
puis lance `glpi/apply-config.php` dans `glpi-app`. Le script PHP s'exécute avec l'utilisateur
système de GLPI. Chaque exécution converge vers le même état :

```mermaid
flowchart TD
    A["General: URL, language, sender,<br/>auto-add LDAP users, smarthost"] --> B
    B["Local accounts: glpi password,<br/>demo accounts disabled"] --> C{"User domain<br/>in the cluster?"}
    C -- no --> D["Disable the ns8-* directories,<br/>remove the admin rule"]
    C -- yes --> E["Create or update<br/>the ns8-domain directory"]
    E --> F{"Admin group<br/>found?"}
    F -- no --> G["Remove the admin rule"]
    F -- yes --> H["Create the GLPI group,<br/>rule NS8 administrators group"]
    D --> I["Inventory, then deploy plugin,<br/>both skipped when unmanaged"]
    G --> I
    H --> I
```

Les comptes locaux passent avant LDAP : un échec LDAP ne doit pas laisser actifs le mot de
passe par défaut `glpi` ou les comptes de démonstration.

### Mot de passe administrateur

`configure-module` écrit un nouveau mot de passe dans `secrets/admin_password`. Il ne passe
jamais par l'environnement du module. `glpi-apply-config` le transmet à GLPI, puis supprime le
fichier et définit `ADMIN_PASSWORD_SET` une fois que GLPI a confirmé. Si GLPI ne fonctionne pas
encore, le fichier attend l'exécution suivante. Une première configuration sans mot de passe est
refusée. Le mot de passe par défaut `glpi` ne reste donc jamais.

### Annuaire LDAP

L'annuaire s'appelle `ns8-<domain>`. C'est l'annuaire par défaut, avec une liaison faite avec
les identifiants du proxy LDAP, sans TLS à l'intérieur du nœud.

| | Active Directory | OpenLDAP |
| --- | --- | --- |
| Identifiant de connexion | `sAMAccountName` | `uid` |
| Utilisateurs | personnes, comptes désactivés exclus | `posixAccount` |
| Champ de synchronisation | `objectGUID` | aucun |
| Groupes | `group`, `member` | `posixGroup` |

Les deux utilisent le filtre des utilisateurs du proxy LDAP de NS8. L'appartenance aux groupes
est lue dans les entrées des groupes. GLPI désactive les utilisateurs retirés de l'annuaire, et
les réactive quand ils reviennent.

### Règle des administrateurs

La règle `NS8 administrators group`, avec l'UUID `ns8-ldap-admin-group`, correspond à
l'annuaire `ns8-<domain>` et au groupe GLPI lié au DN de `admin_group`. Elle attribue
Super-Admin sur l'entité racine, de manière récursive, comme profil par défaut. Le groupe est
résolu avant la modification de la règle : un échec de liaison conserve la règle actuelle.

### Inventaire et déploiement

`INVENTORY`, `INVENTORY_AUTH` et `DEPLOY` contiennent les paramètres. Une valeur absente
signifie non géré. La seule exception est une instance qui n'a pas encore d'hôte, c'est-à-dire
une nouvelle installation : elle reçoit l'inventaire activé, les clés d'enrôlement et le
déploiement désactivé. Les instances mises à jour, restaurées et clonées gardent donc
l'inventaire réglé à la main dans GLPI.

L'étape d'inventaire n'écrit que `enabled_inventory`, `auth_required` et, pour
l'authentification basique, un identifiant et un mot de passe générés, avec
`Config::setConfigurationValues`. La méthode `Conf::saveConf` de GLPI n'est pas utilisée : elle
réinitialise tous les réglages d'inventaire qu'on ne lui donne pas.

L'archive du plugin GLPI Inventory est dans l'image du module. `glpi-apply-config` l'extrait
dans `/var/glpi/marketplace/glpiinventory` avec un marqueur `.ns8-version`, et ne la remplace
que lorsque ce marqueur indique une autre version. Un plugin sans le marqueur a été installé à
la main et n'est jamais touché. Quand le déploiement est désactivé, le plugin est désactivé,
mais jamais désinstallé.

## Sauvegarde et restauration

Avant la sauvegarde, `module-dump-state` exporte la base de données `glpi` dans
`state/glpi.sql`. `module-cleanup-state` supprime ce fichier après. La sauvegarde contient
l'export, les deux fichiers de secrets et le volume `glpi-data`. `mysql-data` n'est pas
sauvegardé tel quel.

`state-exclude.conf` exclut de la sauvegarde quatre dossiers de `glpi-data` : `files/_cache`,
`files/_sessions`, `files/_tmp` et `logs`. Ils contiennent des caches, des sessions, des
fichiers temporaires et des journaux dont GLPI n'a pas besoin pour fonctionner. Le conteneur
GLPI les recrée à chaque démarrage, avec `www-data` comme propriétaire. La restauration n'a
donc rien à faire. Les autres dossiers de GLPI restent dans la sauvegarde, car ils peuvent
contenir des données d'utilisateurs.

Le nom d'hôte distingue une instance configurée d'une nouvelle. Sans `TRAEFIK_HOST`,
l'instance n'a jamais été configurée. Il n'y a donc rien à exporter. Restic signale seulement
l'absence de `glpi.sql` et la sauvegarde réussit.

`module-dump-state` supprime d'abord tout `glpi.sql` laissé par une exécution précédente. Avec
un nom d'hôte, il échoue quand `mariadb-app` n'est pas actif. Il exporte vers `glpi.sql.tmp` et
ne renomme ce fichier que lorsque l'export réussit. Le core n'exécute pas
`module-cleanup-state` après un échec. Le script supprime donc lui-même le fichier temporaire.
Un export en échec fait échouer la sauvegarde avant l'exécution de Restic : aucun instantané
n'est créé et les anciens restent.

`restore-module` recopie les paramètres, puis charge l'export dans un conteneur MariaDB
temporaire sans réseau, par le `docker-entrypoint-initdb.d` de l'image. Ensuite, il lance
`configure-module` avec les paramètres de la source.

Une sauvegarde sans nom d'hôte ne restaure rien : les étapes s'arrêtent tôt. L'instance garde
donc les valeurs par défaut d'une nouvelle installation et ne démarre aucun service. Une
sauvegarde avec un nom d'hôte mais sans `glpi.sql` arrête la restauration avant le démarrage de
MariaDB.

`clone-module` fait la même chose, pour un clonage et pour un déplacement : les deux sont des
copies identiques. La requête vient de `glpi_copy.py`, partagé avec la restauration.

`configure-module` accepte sans vérification l'hôte et le domaine utilisateur déjà enregistrés
dans les paramètres de l'instance. Une copie n'a pas encore de route, alors que sa source garde
la sienne. Deux routes peuvent donc exister pour le même hôte, jusqu'à ce que le core supprime
une source remplacée ou que l'administrateur renomme l'une d'elles. Un nouvel hôte déjà utilisé
ailleurs, ou un nouveau domaine absent du cluster, est refusé. Une copie envoie toujours
`lets_encrypt` à false : le DNS peut ne pas encore pointer vers le nœud, et un certificat
refusé ferait échouer la tâche.

## Domaine utilisateur qui disparaît puis revient

Le core refuse de lier un domaine qui n'est pas dans le cluster. `configure-module` ignore donc
la liaison et écrit un avertissement dans le journal. `USER_DOMAIN`, `ADMIN_GROUP` et
`LDAP_SYNC` restent dans l'environnement.

`glpi-domain-changed` traite `user-domain-changed` et `service-ldap-changed`. Un domaine interne
qui revient n'envoie que le second. Le script lie le domaine, attend que le proxy LDAP lui
attribue un port, puis lance `glpi-apply-config`. Il ne fait la liaison qu'en cas de besoin :
une liaison fait envoyer à nouveau `service-ldap-changed` par les fournisseurs de comptes.

## Mise à jour

`update-module.d/20restart` redémarre le pod sur les nouvelles images, puis lance
`glpi-apply-config`.

## Actions

| Action | Rôle |
| --- | --- |
| `create-module` | mots de passe aléatoires de la base de données |
| `configure-module` | valide, définit la route, l'environnement, le mot de passe, lie le domaine utilisateur, démarre les services, applique les paramètres |
| `get-configuration` | lit les paramètres, avec les domaines utilisateur, l'état du smarthost et le nombre d'agents, jamais le mot de passe |
| `get-enrollment` | URL du serveur, empreinte du certificat, état de l'inventaire et du déploiement, clés d'enrôlement sans leur secret |
| `regenerate-agent-credentials` | nouveau secret pour une clé d'enrôlement, ou nouveau mot de passe pour l'identifiant partagé, et révoque les jetons de l'ancien. Les secrets ne sont affichés qu'ici et à la création d'une clé, jamais relus. Nommée hors de `get-*`, `list-*`, `show-*`, `read-*`, que le rôle lecteur de NS8 peut exécuter |
| `add-enrollment-key`, `remove-enrollment-key` | crée ou supprime un client OAuth de GLPI nommé `ns8-<name>`, avec le scope inventory. Sa suppression révoque ses jetons |
| `get-health` | compteurs de la page État : agents vus aujourd'hui ou silencieux depuis 7 jours, état de l'inventaire et du déploiement, emails en attente ou en échec, dernière exécution et échecs des actions automatiques de GLPI |
| `list-agents` | les agents que GLPI connaît, avec tag, version, adresse, dernier contact et tâches |
| `clone-module`, `restore-module` | copie et restauration |
| `destroy-module` | libère le domaine utilisateur |
