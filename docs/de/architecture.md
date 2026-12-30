# Architektur

[English](../architecture.md) · [Français](../fr/architecture.md) · [Español](../es/architecture.md) · [Italiano](../it/architecture.md) · **Deutsch**

Wie ns8-glpi intern funktioniert. Zur täglichen Nutzung des Moduls siehe das
[Administrationshandbuch](admin-guide.md).

## Netzwerk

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

Der Core vergibt einen TCP-Port. Der Pod veröffentlicht Apache damit auf `127.0.0.1` des
Knotens, hinter Traefik. Nichts anderes ist offen.

Der Pod verwendet slirp4netns mit `allow_host_loopback`: Das Loopback des Knotens ist
innerhalb des Pods `10.0.2.2`. Der Name `accountprovider` zeigt darauf, sodass GLPI den
LDAP-Proxy des Knotens erreicht. Ein Smarthost auf `127.0.0.1` oder `localhost` des Knotens
wird ebenfalls über `10.0.2.2` erreicht.

GLPI vertraut den Headern `X-Forwarded-*`, da nur Traefik den Pod erreicht. Das
Sitzungs-Cookie ist immer secure, da Traefik HTTPS erzwingt.

## Komponenten

| Container | Image | Aufgabe |
| --- | --- | --- |
| `glpi-app` | `docker.io/glpi/glpi` | GLPI, Apache und PHP |
| `mariadb-app` | `docker.io/mariadb`, Zweig 12.3 | Datenbank `glpi`, `utf8mb4` |

### Systemd-Units

`glpi.service` erstellt den Pod, mit dem Hostnamen von GLPI als Hostnamen. Die Unit startet
`mariadb-app.service`, die wartet, bis die Datenbank antwortet, und dann `glpi-app.service`.
Der Entrypoint von GLPI installiert die Datenbank beim ersten Start und aktualisiert ihr
Schema, wenn sich das Image ändert. MariaDB aktualisiert seine eigenen Tabellen mit
`MARIADB_AUTO_UPGRADE`. Vor jedem Start von `glpi-app` schreibt `expand-timezone` die
Zeitzone des Knotens in `state/php-timezone.ini`. GLPI setzt dann dieselbe Zeitzone für seine
Datenbanksitzung.

`glpi-ldap-sync.timer` führt `glpi-ldap-sync.service` täglich aus, mit einer zufälligen
Verzögerung von bis zu einer Stunde. Er führt `ldap:synchronize_users` in `glpi-app` aus, nur
solange der Container läuft. `configure-module` schaltet den Timer mit `ldap_sync` ein oder aus.

### Volumes und Dateien

| Volume oder Datei | Inhalt |
| --- | --- |
| `glpi-data` | GLPI-Konfiguration mit `config_db.php` und `glpicrypt.key`, Dokumente, Plugins aus dem Marketplace |
| `mysql-data` | MariaDB-Daten |
| `state/secrets/mariadb.env`, `state/secrets/glpi.env` | Datenbankpasswörter, zufällig bei `create-module` |
| `glpi/local_define.php` | vertrauenswürdiger Proxy und weitergeleitete Header |
| `glpi/php-ns8.ini` | sicheres Sitzungs-Cookie |
| `state/php-timezone.ini` | `date.timezone` von PHP, bei jedem Start geschrieben, nicht im Backup |

## glpi-apply-config

`glpi-apply-config` überträgt die Moduleinstellungen nach GLPI. Es läuft am Ende von
`configure-module`, nach einem Update und bei den Events zum Smarthost und zur
Benutzerdomain. Es tut nichts, solange `glpi-app` gestoppt ist. Es wartet bis zu 10 Minuten,
bis Apache antwortet, da der erste Start die Datenbank installiert.

Es schreibt die Einstellungen in eine private env-Datei, nie auf die Befehlszeile, und führt
dann `glpi/apply-config.php` in `glpi-app` aus. Das PHP-Skript läuft als Systembenutzer von
GLPI. Jeder Lauf führt zum selben Zustand:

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

Die lokalen Konten kommen vor LDAP: Ein LDAP-Fehler darf weder das Standardpasswort `glpi`
noch die Demokonten offen lassen.

### Administratorpasswort

`configure-module` schreibt ein neues Passwort nach `secrets/admin_password`. Es geht nie durch
die Umgebung des Moduls. `glpi-apply-config` übergibt es an GLPI, löscht dann die Datei und
setzt `ADMIN_PASSWORD_SET`, sobald GLPI bestätigt. Läuft GLPI noch nicht, wartet die Datei auf
den nächsten Lauf. Eine erste Konfiguration ohne Passwort wird abgelehnt, damit das
Standardpasswort `glpi` nie bestehen bleibt.

### LDAP-Verzeichnis

Das Verzeichnis heißt `ns8-<domain>`, ist das Standardverzeichnis und wird mit den
Zugangsdaten des LDAP-Proxys gebunden, ohne TLS innerhalb des Knotens.

| | Active Directory | OpenLDAP |
| --- | --- | --- |
| Anmeldung | `sAMAccountName` | `uid` |
| Benutzer | Personen, ohne deaktivierte Konten | `posixAccount` |
| Synchronisierungsfeld | `objectGUID` | keines |
| Gruppen | `group`, `member` | `posixGroup` |

Beide verwenden den Benutzerfilter des NS8-LDAP-Proxys. Die Gruppenmitgliedschaft wird aus den
Gruppeneinträgen gelesen. GLPI deaktiviert die aus dem Verzeichnis entfernten Benutzer und
aktiviert sie wieder, wenn sie zurückkehren.

### Administratorregel

Die Regel `NS8 administrators group` mit der UUID `ns8-ldap-admin-group` greift für das
Verzeichnis `ns8-<domain>` und die GLPI-Gruppe, die mit dem DN von `admin_group` verknüpft
ist. Sie vergibt Super-Admin auf der Wurzeleinheit, rekursiv, als Standardprofil. Die Gruppe
wird aufgelöst, bevor sich die Regel ändert: Ein Bind-Fehler behält die aktuelle Regel.

### Inventarisierung und Verteilung

`INVENTORY`, `INVENTORY_AUTH` und `DEPLOY` enthalten die Einstellungen. Ein fehlender Wert
bedeutet nicht verwaltet, außer bei einer Instanz, die noch keinen Host hat, also einer
Neuinstallation: Sie erhält aktivierte Inventarisierung, Registrierungsschlüssel und
deaktivierte Verteilung. Aktualisierte, wiederhergestellte und geklonte Instanzen behalten
daher die von Hand in GLPI festgelegte Inventarisierung.

Der Inventarisierungsschritt schreibt nur `enabled_inventory`, `auth_required` und, bei der
Basic-Authentifizierung, einen erzeugten Anmeldenamen mit Passwort, über
`Config::setConfigurationValues`. Das GLPI-eigene `Conf::saveConf` wird nicht verwendet: Es
setzt jede Inventarisierungseinstellung zurück, die ihm nicht übergeben wird.

Das Archiv des Plugins GLPI Inventory liegt im Image des Moduls. `glpi-apply-config` entpackt
es nach `/var/glpi/marketplace/glpiinventory` mit einer Markierung `.ns8-version` und ersetzt
es nur, wenn diese Markierung eine andere Version anzeigt. Ein Plugin ohne die Markierung
wurde von Hand installiert und wird nie angerührt. Das Abschalten der Verteilung deaktiviert
das Plugin, deinstalliert es aber nie.

## Backup und Wiederherstellung

Vor dem Backup schreibt `module-dump-state` einen Dump der Datenbank `glpi` nach
`state/glpi.sql`. `module-cleanup-state` löscht ihn danach. Das Backup enthält den Dump, beide
Secrets-Dateien und das Volume `glpi-data`. `mysql-data` wird nicht unverändert gesichert.

`state-exclude.conf` lässt vier Ordner von `glpi-data` aus dem Backup heraus: `files/_cache`,
`files/_sessions`, `files/_tmp` und `logs`. Sie enthalten Caches, Sitzungen, temporäre Dateien
und Protokolle, die GLPI zum Laufen nicht benötigt. Der GLPI-Container legt sie bei jedem
Start neu an, mit `www-data` als Eigentümer, sodass die Wiederherstellung nichts tun muss. Die
anderen GLPI-Ordner bleiben im Backup, weil sie Benutzerdaten enthalten können.

Der Hostname unterscheidet eine konfigurierte Instanz von einer neuen. Ohne `TRAEFIK_HOST`
wurde die Instanz nie konfiguriert, es gibt also nichts zu dumpen. Restic warnt nur, dass
`glpi.sql` fehlt, und das Backup gelingt.

`module-dump-state` entfernt zuerst jede `glpi.sql`, die von einem früheren Lauf
zurückgeblieben ist. Mit Hostname schlägt es fehl, wenn `mariadb-app` nicht aktiv ist. Es
schreibt den Dump nach `glpi.sql.tmp` und benennt die Datei nur um, wenn der Dump gelingt. Der
Core überspringt `module-cleanup-state` nach einem Fehler, daher entfernt das Skript die
temporäre Datei selbst. Ein fehlgeschlagener Dump lässt das Backup fehlschlagen, bevor Restic
läuft: Es wird kein Snapshot erstellt, und die älteren bleiben erhalten.

`restore-module` kopiert die Einstellungen zurück und lädt dann den Dump in einen temporären
MariaDB-Container ohne Netzwerk, über `docker-entrypoint-initdb.d` des Images. Anschließend
führt es `configure-module` mit den Einstellungen der Quelle aus.

Ein Backup ohne Hostname stellt nichts wieder her: Die Schritte enden frühzeitig, sodass die
Instanz die Standardwerte einer Neuinstallation behält und keinen Dienst startet. Ein Backup
mit Hostname, aber ohne `glpi.sql`, bricht die Wiederherstellung ab, bevor MariaDB startet.

`clone-module` macht dasselbe, für einen Klon und für eine Verschiebung: Beide sind identische
Kopien. Die Anfrage stammt aus `glpi_copy.py`, das mit der Wiederherstellung geteilt wird.

`configure-module` akzeptiert den Host und die Benutzerdomain, die bereits in den
Einstellungen der Instanz gespeichert sind, ohne Prüfung. Eine Kopie hat noch keine Route,
während ihre Quelle ihre eigene behält. Für denselben Host können also zwei Routen
existieren, bis der Core eine ersetzte Quelle entfernt oder der Administrator eine von ihnen
umbenennt. Ein neuer, anderswo verwendeter Host oder eine neue Domain, die nicht im Cluster
ist, wird abgelehnt. Eine Kopie sendet immer `lets_encrypt` false: Das DNS zeigt
möglicherweise noch nicht auf den Knoten, und ein abgelehntes Zertifikat ließe die Aufgabe
fehlschlagen.

## Benutzerdomain, die verschwindet und zurückkehrt

Der Core verweigert das Binden einer Domain, die nicht im Cluster ist, daher überspringt
`configure-module` das Binden und protokolliert eine Warnung. `USER_DOMAIN`, `ADMIN_GROUP` und
`LDAP_SYNC` bleiben in der Umgebung.

`glpi-domain-changed` behandelt `user-domain-changed` und `service-ldap-changed`. Eine interne
Domain, die zurückkehrt, sendet nur das zweite. Das Skript bindet die Domain, wartet, bis der
LDAP-Proxy ihr einen Port gibt, und führt dann `glpi-apply-config` aus. Es bindet nur bei
Bedarf: Ein Bind veranlasst die Account-Provider, `service-ldap-changed` erneut zu senden.

## Update

`update-module.d/20restart` startet den Pod mit den neuen Images neu und führt dann
`glpi-apply-config` aus.

## Actions

| Action | Funktion |
| --- | --- |
| `create-module` | zufällige Datenbankpasswörter |
| `configure-module` | validiert, setzt Route, Umgebung und Passwort, bindet die Benutzerdomain, startet die Dienste, wendet die Einstellungen an |
| `get-configuration` | liest die Einstellungen, mit den Benutzerdomains, dem Zustand des Smarthosts und der Anzahl der Agenten, nie das Passwort |
| `get-enrollment` | Server-URL, Fingerabdruck des Zertifikats, Zustand von Inventarisierung und Verteilung, Registrierungsschlüssel ohne ihr Geheimnis |
| `regenerate-agent-credentials` | neues Geheimnis für einen Registrierungsschlüssel oder neues Passwort für die gemeinsame Anmeldung, und widerruft die Tokens des alten. Geheimnisse werden nur hier und beim Erstellen eines Schlüssels angezeigt, nie wieder ausgelesen. Bewusst außerhalb von `get-*`, `list-*`, `show-*`, `read-*` benannt, die die NS8-Rolle reader ausführen darf |
| `add-enrollment-key`, `remove-enrollment-key` | erstellt oder löscht einen GLPI-OAuth-Client namens `ns8-<name>`, mit dem Scope inventory. Das Entfernen widerruft seine Tokens |
| `get-health` | Zähler für die Statusseite: heute gesehene oder seit 7 Tagen stille Agenten, Zustand von Inventarisierung und Verteilung, wartende oder fehlschlagende E-Mails, letzter Lauf und Fehler der automatischen Aktionen von GLPI |
| `list-agents` | die GLPI bekannten Agenten, mit Tag, Version, Adresse, letztem Kontakt und Aufgaben |
| `clone-module`, `restore-module` | Kopie und Wiederherstellung |
| `destroy-module` | gibt die Benutzerdomain frei |
