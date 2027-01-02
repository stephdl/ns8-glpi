# ns8-glpi

[English](README.md) · [Français](README.fr.md) · [Español](README.es.md) · [Italiano](README.it.md) · **Deutsch**

[GLPI](https://glpi-project.org/) IT-Service-Management für [NethServer 8](https://github.com/NethServer/ns8-core).
Verwalten Sie Ihre Assets, eröffnen und verfolgen Sie Tickets, und lassen Sie die Benutzer
einer NS8-Benutzerdomain sich mit ihrem eigenen Konto anmelden. GLPI sendet seine
Benachrichtigungen über den Smarthost des Clusters.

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

Das Modul führt das offizielle Image `glpi/glpi` mit einer MariaDB-Datenbank im selben
rootless Pod aus. Traefik veröffentlicht es unter einem eigenen Hostnamen.

Das lokale Konto `glpi` hat das Profil Super-Admin. Sein Passwort wird in NS8 festgelegt, und
das Standardpasswort `glpi` bleibt nie gültig. Die Demokonten `tech`, `normal` und `post-only`
sind deaktiviert. Auch die Benutzer einer NS8-Benutzerdomain können sich anmelden. GLPI legt
ihr Konto bei der ersten Anmeldung an, mit dem Profil Self-Service. Die Mitglieder einer
optionalen Domaingruppe erhalten Super-Admin.

## Dokumentation

- [Administrationshandbuch](docs/de/admin-guide.md): für den NS8-Administrator. Installation,
  Einstellungen, Benutzerdomain, E-Mail, Backup und Wiederherstellung, Upgrade,
  Fehlerbehebung.
- [Benutzerhandbuch](docs/de/user-guide.md): für die Personen, die GLPI nutzen. Anmeldung,
  Profile, Benachrichtigungen.
- [Agentenhandbuch](docs/de/agent-guide.md): für alle, die die Computer anbinden.
  Registrierungsschlüssel, Installationsbefehle für Windows, Linux und macOS, Aktualisierung der
  Agenten.
- [Verteilungshandbuch](docs/de/deploy-guide.md): für alle, die mit GLPI Software auf den Computern
  installieren.
- [Architektur](docs/de/architecture.md): Container, was das Modul in GLPI schreibt, Backup,
  Events und Actions.

## Schnellstart

```sh
add-module ghcr.io/stephdl/glpi:latest 1
```

Die Ausgabe des Befehls liefert den Namen der Instanz, zum Beispiel `glpi1`. Füllen Sie dann
die Seite Einstellungen aus, oder:

```sh
api-cli run module/glpi1/configure-module --data '{"host": "glpi.example.org", "lets_encrypt": false, "language": "en_GB", "user_domain": "", "admin_group": "", "ldap_sync": false, "mail_from": "", "admin_password": "Choose,a-strong1"}'
```

Let's Encrypt benötigt für `host` einen gültigen öffentlichen Domainnamen, der auf den Knoten
zeigt. Setzen Sie `lets_encrypt` nur dann auf `true`, sonst schlägt die Zertifikatsanforderung
fehl.

Beim ersten Start wird die GLPI-Datenbank installiert, das dauert etwa eine Minute. Öffnen Sie
`https://glpi.example.org/` und melden Sie sich als `glpi` mit dem gewählten Passwort an.

## Bekannte Einschränkungen

- Eine Benutzerdomain pro Instanz.
- Domainbenutzer erhalten Self-Service, oder Super-Admin über die Gruppe. Andere Profile und
  Einheiten werden von Hand in GLPI festgelegt.
- Keine E-Mail ohne den Smarthost des Clusters. GLPI sendet dann nichts.
- Das LDAP-Verzeichnis `ns8-<domain>` und die Regel `NS8 administrators group` werden bei
  jeder Konfiguration neu geschrieben. Eine Änderung, die in GLPI daran vorgenommen wurde,
  geht verloren.
- Agenten, die vor dem Einschalten der Paketverteilung registriert wurden, müssen erneut
  registriert werden, um Verteilungsaufträge zu erhalten: GLPI 12 vergibt sie nur auf der URL
  des Plugins.
- Die Installationsbefehle verwenden GLPI Agent 1.21. Dem RPM von 1.22 fehlen seine
  Perl-Abhängigkeiten
  ([glpi-agent#1286](https://github.com/glpi-project/glpi-agent/issues/1286)).
- Ein Klon behält den Hostnamen seiner Quelle, und beide teilen ihn, solange sie laufen. Geben
  Sie einem von beiden in den Einstellungen einen neuen Hostnamen.

## Tests

Die Robot-Framework-Tests in [tests/](tests/) laufen auf einem NS8-Knoten, in einem von zwei
Szenarien:

- `install` installiert das zu testende Image auf einem sauberen Knoten.
- `update` installiert das Release aus der Forge von stephdl und aktualisiert es dann mit
  `update-module` auf das zu testende Image.

Beide speichern einen Computer, ein damit verknüpftes Ticket mit einer Antwort und eine Datei
im Daten-Volume und lesen sie wieder aus. Das Update-Szenario speichert sie vor dem Update. Es
prüft, dass die Einstellungen, die Daten und die Datei erhalten bleiben und dass das
Datenbankschema zum neuen GLPI-Release passt. Es schlägt fehl, wenn das Release der Forge ein
neueres GLPI enthält als das zu testende Image.

Danach prüfen beide die Passwortregeln, dass das Standardpasswort `glpi` nicht mehr zur
Anmeldung taugt, dass sich der Administrator anmelden kann und dass eine erneute Konfiguration
ohne Passwort akzeptiert wird. Die CI führt beide Szenarien aus.

Die Zeitzonen-Suite prüft, dass GLPI nach einem Neustart der Zeitzone des Knotens folgt und
dass eine in GLPI festgelegte Zeitzone weiterhin Vorrang hat. Auf einem Knoten in UTC setzt
sie den Knoten auf `Asia/Kolkata` und stellt am Ende wieder UTC ein. Auf einem Knoten in einer
anderen Zeitzone ändert sie nichts und überspringt den Testfall zum Rückfall auf UTC.

```sh
./test-module.sh <leader address> ghcr.io/stephdl/glpi:latest [install|update]
```

### Unit-Tests

Die Unit-Tests in [tests/unit/](tests/unit/) benötigen keinen NS8-Knoten. Führen Sie sie im
Wurzelverzeichnis des Repositorys aus:

```sh
python3 -B -m unittest discover -s tests/unit
node --test 'tests/unit/*.test.mjs'
```

Der erste Befehl testet die Python-Schritte der Actions mit einem nachgebildeten Modul
`agent`. Der zweite testet den Code der Oberfläche. Die CI führt beide bei jedem Pull Request
aus.

## Übersetzungen

Die Oberfläche ist in Englisch, Französisch, Italienisch, Deutsch, Spanisch, Portugiesisch und
Baskisch übersetzt, in `ui/public/i18n/<lang>/translation.json`. Diese README und die Seiten in
`docs/` sind in Französisch, Spanisch, Italienisch und Deutsch übersetzt, in `README.<lang>.md`
und `docs/<lang>/`.
