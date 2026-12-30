# Architecture

**English** · [Français](fr/architecture.md) · [Español](es/architecture.md) · [Italiano](it/architecture.md) · [Deutsch](de/architecture.md)

How ns8-glpi works inside. For the daily use of the module, see the
[admin guide](admin-guide.md).

## Network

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

The core gives one TCP port. The pod publishes Apache on `127.0.0.1` of the node with it, behind
Traefik. Nothing else is open.

The pod uses slirp4netns with `allow_host_loopback`: the node loopback is `10.0.2.2` inside the
pod. The name `accountprovider` points to it, so GLPI reaches the LDAP proxy of the node. A
smarthost on `127.0.0.1` or `localhost` of the node is reached on `10.0.2.2` too.

GLPI trusts the `X-Forwarded-*` headers, since only Traefik reaches the pod. The session cookie is
always secure, as Traefik forces HTTPS.

## Components

| Container | Image | Role |
| --- | --- | --- |
| `glpi-app` | `docker.io/glpi/glpi` | GLPI, Apache and PHP |
| `mariadb-app` | `docker.io/mariadb`, 12.3 branch | database `glpi`, `utf8mb4` |

### Systemd units

`glpi.service` creates the pod, with the GLPI host name as host name. It starts
`mariadb-app.service`, which waits for the database to answer, then `glpi-app.service`. The GLPI
entrypoint installs the database at the first start, and updates its schema when the image
changes. MariaDB updates its own tables with `MARIADB_AUTO_UPGRADE`. Before each start of
`glpi-app`, `expand-timezone` writes the time zone of the node into `state/php-timezone.ini`.
GLPI then sets the same zone on its database session.

`glpi-ldap-sync.timer` runs `glpi-ldap-sync.service` daily, with a random delay up to one hour.
It runs `ldap:synchronize_users` in `glpi-app`, only while it runs. `configure-module` turns the
timer on or off with `ldap_sync`.

### Volumes and files

| Volume or file | Holds |
| --- | --- |
| `glpi-data` | GLPI configuration with `config_db.php` and `glpicrypt.key`, documents, marketplace plugins |
| `mysql-data` | MariaDB data |
| `state/secrets/mariadb.env`, `state/secrets/glpi.env` | database passwords, random at `create-module` |
| `glpi/local_define.php` | trusted proxy and forwarded headers |
| `glpi/php-ns8.ini` | secure session cookie |
| `state/php-timezone.ini` | `date.timezone` of PHP, written at each start, not in the backup |

## glpi-apply-config

`glpi-apply-config` pushes the module settings into GLPI. It runs at the end of
`configure-module`, after an update, and on the smarthost and user domain
events. It does nothing while `glpi-app` is stopped. It waits up to 10 minutes for Apache to
answer, since the first start installs the database.

It writes the settings to a private env file, never on the command line, then runs
`glpi/apply-config.php` in `glpi-app`. The PHP script runs as the GLPI system user. Each run
converges to the same state:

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

The local accounts come before LDAP: an LDAP failure must not leave the default `glpi` password
or the demo accounts open.

### Admin password

`configure-module` writes a new password to `secrets/admin_password`. It never goes through the
module environment. `glpi-apply-config` passes it to GLPI, then deletes the file and sets
`ADMIN_PASSWORD_SET` once GLPI confirms. If GLPI is not running yet, the file waits for the next
run. A first configuration without password is refused, so the default `glpi` password never
stays.

### LDAP directory

The directory is named `ns8-<domain>`, the default one, bound with the credentials of the LDAP
proxy, without TLS inside the node.

| | Active Directory | OpenLDAP |
| --- | --- | --- |
| Login | `sAMAccountName` | `uid` |
| Users | people, disabled accounts left out | `posixAccount` |
| Sync field | `objectGUID` | none |
| Groups | `group`, `member` | `posixGroup` |

Both use the users filter of the NS8 LDAP proxy. Group membership is read from the group entries.
GLPI disables the users removed from the directory, and enables them again when they come back.

### Admin rule

The rule `NS8 administrators group`, with the UUID `ns8-ldap-admin-group`, matches the
`ns8-<domain>` directory and the GLPI group linked to the DN of `admin_group`. It gives
Super-Admin on the root entity, recursive, as default profile. The group is resolved before the
rule changes: a bind failure keeps the current rule.

### Inventory and deploy

`INVENTORY`, `INVENTORY_AUTH` and `DEPLOY` hold the settings. A missing value means unmanaged,
except on an instance with no host yet, a new install, which gets inventory enabled, enrollment
keys and deploy disabled. Updated, restored and cloned instances therefore keep the inventory
set by hand in GLPI.

The inventory step writes only `enabled_inventory`, `auth_required` and, for basic
authentication, a generated login and password, through `Config::setConfigurationValues`. GLPI's
own `Conf::saveConf` is not used: it resets every inventory setting it is not given.

The GLPI Inventory plugin archive is in the module image. `glpi-apply-config` extracts it to
`/var/glpi/marketplace/glpiinventory` with a `.ns8-version` marker, and replaces it only when that
marker shows another version. A plugin without the marker was installed by hand and is never
touched. Disabling deploy deactivates the plugin, it never uninstalls it.

## Backup and restore

Before the backup, `module-dump-state` dumps the `glpi` database to `state/glpi.sql`.
`module-cleanup-state` deletes it after. The backup holds the dump, both secrets files and the
`glpi-data` volume. `mysql-data` is not backed up as is.

`state-exclude.conf` leaves four folders of `glpi-data` out of the backup: `files/_cache`,
`files/_sessions`, `files/_tmp` and `logs`. They hold caches, sessions, temporary files and logs
that GLPI does not need to run. The GLPI container creates them again at each start, owned by
`www-data`, so the restore has nothing to do. The other GLPI folders stay in the backup, because
they may hold user data.

The host name tells a configured instance from a new one. Without `TRAEFIK_HOST` the instance was
never configured, so there is nothing to dump. Restic only warns about the missing `glpi.sql` and
the backup succeeds.

`module-dump-state` first removes any `glpi.sql` left by an older run. With a host name, it fails
when `mariadb-app` is not active. It dumps to `glpi.sql.tmp` and renames it only when the dump
succeeds. The core skips `module-cleanup-state` after a failure, so the script removes the
temporary file itself. A failed dump fails the backup before Restic runs: no snapshot is made and
the older ones stay.

`restore-module` copies the settings back, then loads the dump in a temporary MariaDB container
with no network, through the `docker-entrypoint-initdb.d` of the image. Then it runs
`configure-module` with the settings of the source.

A backup without a host name restores nothing: the steps stop early, so the instance keeps the
defaults of a new install and starts no service. A backup with a host name but no `glpi.sql`
stops the restore before MariaDB starts.

`clone-module` does the same, for a clone and for a move: both are identical copies. The request
comes from `glpi_copy.py`, shared with the restore.

`configure-module` accepts the host and the user domain already saved in the instance settings,
without a check. A copy has no route yet, while its source keeps its own. So two routes may exist
for the same host, until the core removes a replaced source or the admin renames one of them. A
new host used elsewhere, or a new domain that is not in the cluster, is refused. A copy always sends
`lets_encrypt` false: the DNS may not point to the node yet, and a refused certificate would fail
the task.

## User domain that goes away and comes back

The core refuses to bind a domain that is not in the cluster, so `configure-module` skips the bind
and logs a warning. `USER_DOMAIN`, `ADMIN_GROUP` and `LDAP_SYNC` stay in the environment.

`glpi-domain-changed` handles `user-domain-changed` and `service-ldap-changed`. An internal domain
that comes back sends only the second one. The script binds the domain, waits for the LDAP proxy to
give it a port, then runs `glpi-apply-config`. It binds only when needed: a bind makes the account
providers send `service-ldap-changed` again.

## Update

`update-module.d/20restart` restarts the pod on the new images, then runs `glpi-apply-config`.

## Actions

| Action | Does |
| --- | --- |
| `create-module` | random database passwords |
| `configure-module` | validates, sets the route, the environment, the password, binds the user domain, starts the services, applies the settings |
| `get-configuration` | reads the settings, with the user domains, the smarthost state and the number of agents, never the password |
| `get-enrollment` | server URL, certificate fingerprint, inventory and deploy state, enrollment keys without their secret |
| `regenerate-agent-credentials` | new secret for one enrollment key, or new password for the shared login, and revokes the tokens of the old one. Secrets are shown only here and at key creation, never read back. Named outside `get-*`, `list-*`, `show-*`, `read-*`, which the NS8 reader role may run |
| `add-enrollment-key`, `remove-enrollment-key` | create or delete a GLPI OAuth client named `ns8-<name>`, with the inventory scope. Removing it revokes its tokens |
| `get-health` | counters for the Status page: agents seen today or silent for 7 days, inventory and deploy state, emails waiting or failing, last run and failures of the GLPI automatic actions |
| `list-agents` | the agents GLPI knows, with tag, version, address, last contact and tasks |
| `clone-module`, `restore-module` | copy and restore |
| `destroy-module` | releases the user domain |
