# ns8-glpi

[English](README.md) · **Français** · [Español](README.es.md) · [Italiano](README.it.md) · [Deutsch](README.de.md)

La gestion des services informatiques [GLPI](https://glpi-project.org/) pour
[NethServer 8](https://github.com/NethServer/ns8-core).
Suivez votre parc, ouvrez et suivez des tickets, et permettez aux utilisateurs d'un domaine
utilisateur NS8 de se connecter avec leur propre compte. GLPI envoie ses notifications par le
smarthost du cluster.

```mermaid
flowchart LR
    B[Browser]
    subgraph NS8["NS8 node"]
        T["Traefik :443<br/>HTTP redirected to HTTPS"] --> G
        subgraph Pod["rootless pod glpi"]
            G["glpi-app<br/>Apache, PHP"]
            M[("mariadb-app<br/>database")]
            G --- M
        end
        G --- V[("glpi-data<br/>config, documents, plugins")]
        G -- "LDAP login" --> L["NS8 user domain<br/>OpenLDAP or AD"]
        G -- "notifications" --> S["cluster smarthost"]
    end
    B -- "https://host/" --> T
```

Le module exécute l'image officielle `glpi/glpi` avec une base de données MariaDB dans le même
pod rootless. Traefik le publie sur son propre nom d'hôte.

Le compte local `glpi` a le profil Super-Admin. Son mot de passe est défini depuis NS8, et le
mot de passe par défaut `glpi` ne reste jamais actif. Les comptes de démonstration `tech`,
`normal` et `post-only` sont désactivés. Les utilisateurs d'un domaine utilisateur NS8 peuvent
aussi se connecter. GLPI crée leur compte à la première connexion, avec le profil Self-Service.
Les membres d'un groupe du domaine, facultatif, reçoivent le profil Super-Admin.

## Documentation

- [Guide de l'administrateur](docs/fr/admin-guide.md) : pour l'administrateur NS8. Installation,
  paramètres, domaine utilisateur, email, sauvegarde et restauration, mise à niveau, dépannage.
- [Guide de l'utilisateur](docs/fr/user-guide.md) : pour les personnes qui utilisent GLPI.
  Connexion, profils, notifications.
- [Guide des agents](docs/fr/agent-guide.md) : pour la personne qui relie les ordinateurs. Clés
  d'enrôlement, commandes d'installation pour Windows, Linux et macOS, mise à jour des agents.
- [Guide de déploiement](docs/fr/deploy-guide.md) : pour la personne qui installe des logiciels sur
  les ordinateurs avec GLPI.
- [Architecture](docs/fr/architecture.md) : conteneurs, ce que le module écrit dans GLPI,
  sauvegarde, événements et actions.

## Démarrage rapide

```sh
add-module ghcr.io/stephdl/glpi:latest 1
```

La commande renvoie le nom de l'instance, par exemple `glpi1`. Remplissez ensuite la page
Paramètres, ou exécutez :

```sh
api-cli run module/glpi1/configure-module --data '{"host": "glpi.example.org", "lets_encrypt": false, "language": "en_GB", "user_domain": "", "admin_group": "", "ldap_sync": false, "mail_from": "", "admin_password": "Choose,a-strong1"}'
```

Let's Encrypt exige pour `host` un nom de domaine public valide, qui pointe vers le nœud. Ne
mettez `lets_encrypt` à `true` que dans ce cas, sinon la demande de certificat échoue.

Le premier démarrage installe la base de données GLPI. Cela prend environ une minute. Ouvrez
`https://glpi.example.org/` et connectez-vous en tant que `glpi` avec le mot de passe que vous
avez choisi.

## Limites connues

- Un seul domaine utilisateur par instance.
- Les utilisateurs du domaine reçoivent le profil Self-Service, ou Super-Admin par le groupe.
  Les autres profils et les entités se règlent à la main dans GLPI.
- Pas d'email sans le smarthost du cluster. GLPI n'envoie alors rien.
- L'annuaire LDAP `ns8-<domain>` et la règle `NS8 administrators group` sont réécrits à chaque
  configuration. Une modification faite sur eux dans GLPI est perdue.
- Les agents enrôlés avant l'activation du déploiement de paquets doivent être enrôlés à
  nouveau pour recevoir les tâches de déploiement : GLPI 12 ne les donne que sur l'URL du
  plugin.
- Les commandes d'installation utilisent GLPI Agent 1.21. Il manque au RPM 1.22 ses
  dépendances Perl
  ([glpi-agent#1286](https://github.com/glpi-project/glpi-agent/issues/1286)).
- Un clone garde le nom d'hôte de sa source, et les deux le partagent tant qu'ils
  fonctionnent. Donnez à l'un des deux un nouveau nom d'hôte dans les Paramètres.

## Tests

Les tests Robot Framework de [tests/](tests/) s'exécutent sur un nœud NS8, selon l'un de ces
deux scénarios :

- `install` installe l'image à tester sur un nœud vierge.
- `update` installe la version publiée par la forge stephdl, puis la fait passer à l'image à
  tester avec `update-module`.

Les deux enregistrent un ordinateur, un ticket lié à celui-ci avec un suivi, et un fichier dans
le volume de données, puis les relisent. Le scénario de mise à jour les enregistre avant la
mise à jour. Il vérifie que les paramètres, les données et le fichier sont conservés, et que le
schéma de la base de données correspond à la nouvelle version de GLPI. Il échoue quand la
version de la forge contient un GLPI plus récent que l'image à tester.

Ensuite, les deux vérifient les règles de mot de passe, que le mot de passe par défaut `glpi`
ne permet plus de se connecter, que l'administrateur se connecte, et qu'une reconfiguration
sans mot de passe est acceptée. La CI exécute les deux scénarios.

La suite de tests du fuseau horaire vérifie que GLPI suit le fuseau du nœud après un
redémarrage, et qu'un fuseau défini dans GLPI reste prioritaire. Sur un nœud en UTC, elle règle
le nœud sur `Asia/Kolkata` et remet UTC à la fin. Sur un nœud dans un autre fuseau, elle ne
change rien et ignore le cas du repli sur UTC.

```sh
./test-module.sh <leader address> ghcr.io/stephdl/glpi:latest [install|update]
```

### Tests unitaires

Les tests unitaires de [tests/unit/](tests/unit/) n'ont pas besoin d'un nœud NS8. Lancez-les
depuis la racine du dépôt :

```sh
python3 -B -m unittest discover -s tests/unit
node --test 'tests/unit/*.test.mjs'
```

La première commande teste les étapes Python des actions avec un faux module `agent`. La
seconde teste le code de l'interface. La CI exécute les deux sur chaque pull request.

## Traductions

L'interface est traduite en anglais, français, italien, allemand, espagnol, portugais et
basque, dans `ui/public/i18n/<lang>/translation.json`. Ce README et les pages de `docs/` sont
traduits en français, espagnol, italien et allemand, dans `README.<lang>.md` et `docs/<lang>/`.
