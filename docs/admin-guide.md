# Admin guide

**English** · [Français](fr/admin-guide.md) · [Español](es/admin-guide.md) · [Italiano](it/admin-guide.md) · [Deutsch](de/admin-guide.md)

This guide is for the NS8 administrator who runs the module. The people who use GLPI have their
own [user guide](user-guide.md). How the module works inside is in
[architecture](architecture.md).

The examples use the instance `glpi1`.

## Install

```sh
add-module ghcr.io/stephdl/glpi:latest 1
```

The output of the command returns the instance name, for example `glpi1`.

The `glpi-data` volume can go on an additional disk at install. It holds the GLPI configuration,
the encryption key, the documents and the marketplace plugins. Several instances can run on one
node, each with its own host name.

## Pages of the module

**Status** shows the services, the images and the volumes, with a button to open GLPI and one to
restart the application. Its **GLPI health** cards are described below.

**Agents** lists the GLPI agents and gives the update commands.

**Enrollment** creates the enrollment keys and gives the install commands.

**Settings** has one card per topic: **Web access** (host name, Let's Encrypt), **General**
(default language, email sender), **Local administrator** (password of the `glpi` account),
**Domain users** (user domain, administrators group, daily synchronization) and **Agents**
(inventory, agent authentication, package deployment). One **Save settings** button saves them
all.

**About** shows the GLPI version next to the module version.

## Settings

Fill in the Settings page, or run `configure-module`:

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

Read the settings with `api-cli run module/glpi1/get-configuration`. It never returns the
password, only whether one is set.

### Fields

Every field is required, except `admin_password`, `inventory`, `inventory_auth` and `deploy`.

- `host`: host name of GLPI, with at least one dot. It must not be used by another route of
  Traefik. HTTP is always redirected to HTTPS.
- `lets_encrypt`: request a Let's Encrypt certificate (true/false). Needs a public name pointing
  to the node.
- `language`: default GLPI language: `en_GB`, `en_US`, `fr_FR`, `it_IT`, `es_ES`, `de_DE`,
  `pt_PT`, `pt_BR` or `nl_NL`. Each user can change it in their preferences.
- `user_domain`: NS8 user domain for LDAP login, OpenLDAP or Active Directory. It must exist in
  the cluster. Empty for local accounts only.
- `admin_group`: group of the user domain whose members get the Super-Admin profile. Empty for
  none. Ignored without a user domain.
- `ldap_sync`: synchronize the domain users every day (true/false). Always off without a user
  domain.
- `mail_from`: sender of the GLPI notifications. Empty means `noreply@<host>`.
- `admin_password`: password of the local `glpi` account. At least 8 characters, with a
  lowercase letter, an uppercase letter, a digit and a symbol. Required at the first
  configuration. Leave it out later to keep the current one.
- `inventory`: GLPI inventory from GLPI Agent: `enabled`, `disabled` or `unmanaged`. `unmanaged`
  leaves the GLPI settings as they are. Leave it out to keep the current value.
- `inventory_auth`: how agents authenticate: `client_credentials` (enrollment keys),
  `basic_auth` (one shared login) or `none`. Leave it out to keep the current value.
- `deploy`: package deployment with the GLPI Inventory plugin: `enabled`, `disabled` or
  `unmanaged`. `enabled` is refused when the inventory is off or agents do not authenticate.
  Leave it out to keep the current value.

Saving the settings restarts nothing, unless the host name changed: the pod then restarts, so the
mail server sees the new name.

### What the module writes into GLPI

At every configuration, module update, smarthost change and user domain change, the module
writes its settings into GLPI:

- the URL `https://<host>`, the default language and the sender,
- the password of `glpi`, when a new one was given,
- the demo accounts `tech`, `normal` and `post-only`, disabled again,
- the mail settings of the cluster smarthost,
- the LDAP directory `ns8-<domain>` and the rule `NS8 administrators group`.

A change made to these from the GLPI interface is overwritten. Everything else stays yours:
profiles, entities, rules, plugins, notification templates.

The internal `glpi-system` account is kept. GLPI uses it for automatic actions, and nobody can
log in with it.

To write the settings again by hand:

```sh
runagent -m glpi1 glpi-apply-config
```

## Users and groups

Domain users log in with their domain account: the `sAMAccountName` on Active Directory, the
`uid` on OpenLDAP. Disabled Active Directory accounts cannot log in. GLPI creates the account at
the first login with the Self-Service profile, and updates the user data at each login.

Members of `admin_group` get the Super-Admin profile on the root entity and its children. Their
session opens with it. If the group no longer exists in the domain, the rule is removed and they
log in as Self-Service.

With `ldap_sync`, the timer `glpi-ldap-sync.timer` runs once a day, at a random time in the first
hour. It updates the names and emails, disables the users removed from the domain, and enables
them again if they come back.

The local `glpi` account always works, even when the domain is down.

### When the user domain goes away

If the user domain is unreachable, the LDAP directory and the admin rule are kept as they are.

If the user domain is removed from the cluster, the LDAP directory is disabled but not deleted.
Local accounts still work. Settings keeps the domain, the admin group and the synchronization, and
shows a warning. When the domain comes back, its users can log in again with nothing to do. The
same happens after a restore, a clone or a move on a cluster without that domain.

## Email

GLPI sends its notifications through the cluster smarthost. Notifications are on only when the
smarthost is set. Without it, GLPI sends nothing. A change of smarthost reaches GLPI at once.

The host name of the pod is the GLPI host name, so the SMTP EHLO uses the FQDN.

## Inventory with GLPI Agent

GLPI fills its asset list from GLPI Agent, installed on each computer. The **Agents**
card of the settings turns the inventory on, picks how agents authenticate, and
turns package deployment on. **Managed in GLPI** leaves the GLPI settings untouched: instances
installed before these settings start there. The **Enrollment** page creates the enrollment
keys and gives the install commands. The **Agents** page lists the agents and gives the update
commands. The details are in the
[agent guide](agent-guide.md).

Package deployment installs the GLPI Inventory plugin shipped with the module. Turning it off
deactivates the plugin but keeps its packages and tasks. A plugin installed by hand from the
marketplace is never replaced. How to use it is in the [deploy guide](deploy-guide.md).

## GLPI health on the Status page

The **GLPI health** cards of the Status page show the agents seen today and those silent for 7
days, the agent authentication and the deploy plugin, the emails waiting or failed, and the last
run of the GLPI automatic actions. A warning shows when the agents do not authenticate, when the
inventory has no authentication method, when emails fail, or when the automatic actions did not
run for 15 minutes. The container runs them every minute: a longer silence means they stopped,
and emails and deploy jobs wait. Restart the application then.

## Time zone

GLPI uses the time zone of the node, for PHP and for the database. The module reads it at each
start of the application. After a change of the node time zone, restart the application from the
**Status** page.

A time zone set in GLPI wins: the global one in **Setup > General > Default values**, and the one
a user sets in the preferences. When the module cannot read the node time zone, GLPI runs in UTC
and the module logs a warning.

Older releases ran GLPI in UTC. At the update, two kinds of times behave differently.

A date with a time keeps its moment, and GLPI shows it in local time. This holds for tickets, and
for a time typed by hand, such as a planned task. Its shown hour moves: a task planned at 14:00
under UTC shows at 15:00 in Paris in winter.

An hour with no date keeps its number, and now means local time. This holds for the hours of the
calendars, the support hours of the contracts, and the run window of the automatic actions. A
calendar of 08:00 to 20:00 was in UTC and is now in local time. New SLA due dates and the runs of
the automatic actions follow it. If you had shifted these hours to make up for UTC, put them back.

After the update, check the planned tasks, the calendars, the contract hours and the run windows
of the automatic actions.

In a zone with summer time, the **Status** page may warn for up to one hour each autumn, in the
repeated hour, that the automatic actions stopped.

GLPI converts the dates only when `use_timezones` is true in `config_db.php`, in the `glpi-data`
volume. It is true after an install. If someone turned it off, PHP and the database disagree and
new dates are wrong. Turn it on again, then restart the application:

```sh
runagent -m glpi1 podman exec -ti glpi-app php /var/www/glpi/bin/console database:enable_timezones
```

## Backup, restore, clone and move

The backup holds a dump of the database, the database passwords and the `glpi-data` volume. The
passwords must match `config_db.php`, stored in the volume, so they go together. The caches,
sessions, temporary files and logs of GLPI are not in the backup, so users log in again after a
restore.

A backup of a configured instance needs MariaDB running, because the dump is made from it. If
MariaDB is not running, or the dump fails, the backup fails with a message in the log. The older
backups stay. Start GLPI and run the backup again.

An instance that was never configured has no database. It can be backed up and restored, and it
stays not configured after the restore, with the defaults of a new install.

A restore, a clone and a move give an identical copy: same host name, settings, data and `glpi`
password. If the user domain is not in the cluster, only the local accounts can log in until it
comes back.

A restore in place replaces the instance. The old instance is removed at the end of the restore,
and the host name may not answer for a few seconds while this happens.

A clone, or a restore next to a running source, gives a copy with the same host name. Either
instance may answer on that name, so give one of them a new host name in Settings. If GLPI already knows agents, use
**Change host name** first.

Let's Encrypt is off after a restore, a clone or a move, because the DNS may not point to the node yet. Turn
it on again in Settings when the DNS points to the node.

An email still queued in GLPI when the backup was made may be sent twice.

A backup made with release 1.1.0 or older cannot be restored while its source is installed, also
in place. The restore installs the release that made the backup, and that release refuses the host
name of the source. When such a restore works, it keeps the Let's Encrypt setting of the backup.

## Upgrade

The GLPI image updates the database schema at startup when its version changes. MariaDB updates
its own tables too. After an update, the module writes its settings into GLPI again.

Back up the instance before an upgrade to a new GLPI major version, and check that your plugins
support it. Renovate opens the image update pull requests. It stays on the MariaDB 12.3 branch,
and never merges a GLPI major version by itself.

## Uninstall

```sh
remove-module --no-preserve glpi1
```

The module releases the user domain. The core removes the Traefik route.

## Troubleshooting

Read the logs of the module in the NS8 interface, or on the node:

```sh
journalctl _UID=$(id -u glpi1) -f
```

Show the module environment:

```sh
runagent -m glpi1 env
```

Run the GLPI console:

```sh
runagent -m glpi1 podman exec -ti glpi-app php /var/www/glpi/bin/console list
```

Run the user synchronization now:

```sh
runagent -m glpi1 systemctl --user start glpi-ldap-sync.service
```

The first start takes about one minute: GLPI installs its database. The settings reach GLPI once
it answers, within 10 minutes.

Domain users cannot log in: check that the domain is reachable, then run `glpi-apply-config` and
read its output. It names the step that failed.

No email: check the smarthost in the cluster settings, then run
`glpi-apply-config` again.
