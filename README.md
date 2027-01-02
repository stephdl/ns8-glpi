# ns8-glpi

**English** · [Français](README.fr.md) · [Español](README.es.md) · [Italiano](README.it.md) · [Deutsch](README.de.md)

[GLPI](https://glpi-project.org/) IT service management for [NethServer 8](https://github.com/NethServer/ns8-core).
Track your assets, open and follow tickets, and let the users of an NS8 user domain log in with
their own account. GLPI sends its notifications through the cluster smarthost.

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

The module runs the official `glpi/glpi` image with a MariaDB database in the same rootless pod.
Traefik publishes it on its own host name.

The local `glpi` account has the Super-Admin profile. Its password is set from NS8, and the
default `glpi` password never stays open. The demo accounts `tech`, `normal` and `post-only` are
disabled. Users of one NS8 user domain can log in too. GLPI creates their account at the first
login, with the Self-Service profile. Members of an optional domain group get Super-Admin.

## Documentation

- [Admin guide](docs/admin-guide.md): for the NS8 administrator. Install, settings, user domain,
  email, backup and restore, upgrade, troubleshooting.
- [User guide](docs/user-guide.md): for the people who use GLPI. Log in, profiles, notifications.
- [Agent guide](docs/agent-guide.md): for whoever links the computers. Enrollment keys, install
  commands for Windows, Linux and macOS, agent updates.
- [Deploy guide](docs/deploy-guide.md): for whoever installs software on the computers with GLPI.
- [Architecture](docs/architecture.md): containers, what the module writes into GLPI, backup,
  events and actions.

## Quick start

```sh
add-module ghcr.io/stephdl/glpi:latest 1
```

The output of the command returns the instance name, for example `glpi1`. Then fill in the
Settings page, or:

```sh
api-cli run module/glpi1/configure-module --data '{"host": "glpi.example.org", "lets_encrypt": false, "language": "en_GB", "user_domain": "", "admin_group": "", "ldap_sync": false, "mail_from": "", "admin_password": "Choose,a-strong1"}'
```

Let's Encrypt needs a valid public domain name for `host`, pointing to the node. Set
`lets_encrypt` to `true` only then, or the certificate request fails.

The first start installs the GLPI database, it takes about one minute. Open
`https://glpi.example.org/` and log in as `glpi` with the password you chose.

## Known limits

- One user domain per instance.
- Domain users get Self-Service, or Super-Admin through the group. Other profiles and entities
  are set by hand in GLPI.
- No email without the cluster smarthost. GLPI then sends nothing.
- The LDAP directory `ns8-<domain>` and the rule `NS8 administrators group` are rewritten at each
  configuration. A change made to them in GLPI is lost.
- Agents enrolled before package deployment is turned on must be enrolled again to get deploy
  jobs: GLPI 12 gives them only on the plugin URL.
- The install commands use GLPI Agent 1.21. The 1.22 RPM misses its Perl dependencies
  ([glpi-agent#1286](https://github.com/glpi-project/glpi-agent/issues/1286)).
- A clone keeps the host name of its source, and both share it while they run. Give one of them a
  new host name in Settings.

## Testing

The Robot Framework tests in [tests/](tests/) run on an NS8 node, in one of two scenarios:

- `install` installs the image under test on a clean node.
- `update` installs the release of the stephdl forge, then moves it to the image under test with
  `update-module`.

Both save a computer, a ticket linked to it with a followup, and a file in the data volume, and
read them back. The update scenario saves them before the update. It checks that the settings,
the data and the file survive, and that the database schema matches the new GLPI release. It
fails when the forge release ships a newer GLPI than the image under test.

Then both check the password rules, that the default `glpi` password no longer logs in, that the
admin logs in, and that a reconfigure without password is accepted. The CI runs both scenarios.

The time zone suite checks that GLPI follows the zone of the node after a restart, and that a
zone set in GLPI still wins. On a node in UTC it sets the node to `Asia/Kolkata` and puts UTC back
at the end. On a node in any other zone it changes nothing and skips the UTC fallback case.

```sh
./test-module.sh <leader address> ghcr.io/stephdl/glpi:latest [install|update]
```

### Unit tests

The unit tests in [tests/unit/](tests/unit/) need no NS8 node. Run them from the root of the
repository:

```sh
python3 -B -m unittest discover -s tests/unit
node --test 'tests/unit/*.test.mjs'
```

The first command tests the Python action steps with a fake `agent` module. The second tests the
UI code. The CI runs both on every pull request.

## Translations

The UI is translated into English, French, Italian, German, Spanish, Portuguese and Basque, in
`ui/public/i18n/<lang>/translation.json`. This README and the pages of `docs/` are translated
into French, Spanish, Italian and German, in `README.<lang>.md` and `docs/<lang>/`.
