# Administrationshandbuch

[English](../admin-guide.md) · [Français](../fr/admin-guide.md) · [Español](../es/admin-guide.md) · [Italiano](../it/admin-guide.md) · **Deutsch**

Dieses Handbuch richtet sich an den NS8-Administrator, der das Modul betreibt. Die Personen,
die GLPI nutzen, haben ein eigenes [Benutzerhandbuch](user-guide.md). Wie das Modul intern
funktioniert, steht in [Architektur](architecture.md).

Die Beispiele verwenden die Instanz `glpi1`.

## Installation

```sh
add-module ghcr.io/stephdl/glpi:latest 1
```

Die Ausgabe des Befehls liefert den Namen der Instanz, zum Beispiel `glpi1`.

Das Volume `glpi-data` kann bei der Installation auf eine zusätzliche Festplatte gelegt
werden. Es enthält die GLPI-Konfiguration, den Verschlüsselungsschlüssel, die Dokumente und
die Plugins aus dem Marketplace. Mehrere Instanzen können auf einem Knoten laufen, jede mit
eigenem Hostnamen.

## Seiten des Moduls

**Status** zeigt die Dienste, die Images und die Volumes, mit einer Schaltfläche zum Öffnen
von GLPI und einer zum Neustart der Anwendung. Die Karten **GLPI-Zustand** dieser Seite werden
weiter unten beschrieben.

**Agenten** listet die GLPI-Agenten auf und gibt die Befehle zur Aktualisierung aus.

**Registrierung** erstellt die Registrierungsschlüssel und gibt die Installationsbefehle aus.

**Einstellungen** hat eine Karte pro Thema: **Webzugriff** (Hostname, Let's Encrypt),
**Allgemein** (Standardsprache, Absender der E-Mails), **Lokaler Administrator** (Passwort des
Kontos `glpi`), **Domänenbenutzer** (Benutzerdomain, Administratorgruppe, tägliche
Synchronisierung) und **Agenten** (Inventarisierung, Authentifizierung der Agenten,
Paketverteilung). Eine einzige Schaltfläche **Einstellungen speichern** speichert alles.

**Über** zeigt die GLPI-Version neben der Modulversion.

## Einstellungen

Füllen Sie die Seite Einstellungen aus, oder führen Sie `configure-module` aus:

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

Lesen Sie die Einstellungen mit `api-cli run module/glpi1/get-configuration`. Der Befehl gibt
nie das Passwort zurück, nur ob eines festgelegt ist.

### Felder

Alle Felder sind erforderlich, außer `admin_password`, `inventory`, `inventory_auth` und
`deploy`.

- `host`: Hostname von GLPI, mit mindestens einem Punkt. Er darf von keiner anderen Route in
  Traefik verwendet werden. HTTP wird immer auf HTTPS umgeleitet.
- `lets_encrypt`: ein Let's-Encrypt-Zertifikat anfordern (true/false). Benötigt einen
  öffentlichen Namen, der auf den Knoten zeigt.
- `language`: Standardsprache von GLPI: `en_GB`, `en_US`, `fr_FR`, `it_IT`, `es_ES`, `de_DE`,
  `pt_PT`, `pt_BR` oder `nl_NL`. Jeder Benutzer kann sie in seinen Einstellungen ändern.
- `user_domain`: NS8-Benutzerdomain für die LDAP-Anmeldung, OpenLDAP oder Active Directory.
  Sie muss im Cluster vorhanden sein. Leer für nur lokale Konten.
- `admin_group`: Gruppe der Benutzerdomain, deren Mitglieder das Profil Super-Admin erhalten.
  Leer für keine. Wird ohne Benutzerdomain ignoriert.
- `ldap_sync`: die Domainbenutzer jeden Tag synchronisieren (true/false). Ohne Benutzerdomain
  immer deaktiviert.
- `mail_from`: Absender der GLPI-Benachrichtigungen. Leer bedeutet `noreply@<host>`.
- `admin_password`: Passwort des lokalen Kontos `glpi`. Mindestens 8 Zeichen, mit einem
  Kleinbuchstaben, einem Großbuchstaben, einer Ziffer und einem Sonderzeichen. Bei der ersten
  Konfiguration erforderlich. Später weglassen, um das aktuelle zu behalten.
- `inventory`: GLPI-Inventarisierung durch GLPI Agent: `enabled`, `disabled` oder `unmanaged`.
  `unmanaged` lässt die Einstellungen von GLPI unverändert. Weglassen, um den aktuellen Wert
  zu behalten.
- `inventory_auth`: wie sich die Agenten authentifizieren: `client_credentials`
  (Registrierungsschlüssel), `basic_auth` (eine gemeinsame Anmeldung) oder `none`. Weglassen,
  um den aktuellen Wert zu behalten.
- `deploy`: Paketverteilung mit dem Plugin GLPI Inventory: `enabled`, `disabled` oder
  `unmanaged`. `enabled` wird abgelehnt, wenn die Inventarisierung deaktiviert ist oder sich
  die Agenten nicht authentifizieren. Weglassen, um den aktuellen Wert zu behalten.

Das Speichern der Einstellungen startet nichts neu, außer wenn sich der Hostname geändert hat:
Dann startet der Pod neu, damit der Mailserver den neuen Namen sieht.

### Was das Modul in GLPI schreibt

Bei jeder Konfiguration, jedem Modul-Update, jeder Änderung des Smarthosts und jeder Änderung
der Benutzerdomain schreibt das Modul seine Einstellungen nach GLPI:

- die URL `https://<host>`, die Standardsprache und den Absender,
- das Passwort von `glpi`, wenn ein neues angegeben wurde,
- die Demokonten `tech`, `normal` und `post-only`, erneut deaktiviert,
- die E-Mail-Einstellungen des Smarthosts des Clusters,
- das LDAP-Verzeichnis `ns8-<domain>` und die Regel `NS8 administrators group`.

Eine Änderung daran in der GLPI-Oberfläche wird überschrieben. Alles andere bleibt Ihnen
überlassen: Profile, Einheiten, Regeln, Plugins, Benachrichtigungsvorlagen.

Das interne Konto `glpi-system` bleibt bestehen. GLPI verwendet es für automatische Aktionen,
und niemand kann sich damit anmelden.

So schreiben Sie die Einstellungen von Hand erneut:

```sh
runagent -m glpi1 glpi-apply-config
```

## Benutzer und Gruppen

Domainbenutzer melden sich mit ihrem Domainkonto an: mit dem `sAMAccountName` bei Active
Directory, mit der `uid` bei OpenLDAP. Deaktivierte Active-Directory-Konten können sich nicht
anmelden. GLPI legt das Konto bei der ersten Anmeldung mit dem Profil Self-Service an und
aktualisiert die Benutzerdaten bei jeder Anmeldung.

Mitglieder von `admin_group` erhalten das Profil Super-Admin auf der Wurzeleinheit und ihren
Untereinheiten. Ihre Sitzung startet damit. Wenn die Gruppe in der Domain nicht mehr existiert,
wird die Regel entfernt, und sie melden sich als Self-Service an.

Mit `ldap_sync` läuft der Timer `glpi-ldap-sync.timer` einmal täglich, zu einem zufälligen
Zeitpunkt innerhalb der ersten Stunde. Er aktualisiert die Namen und E-Mail-Adressen,
deaktiviert die aus der Domain entfernten Benutzer und aktiviert sie wieder, wenn sie
zurückkehren.

Das lokale Konto `glpi` funktioniert immer, auch wenn die Domain nicht erreichbar ist.

### Wenn die Benutzerdomain verschwindet

Ist die Benutzerdomain nicht erreichbar, bleiben das LDAP-Verzeichnis und die
Administratorregel unverändert erhalten.

Wird die Benutzerdomain aus dem Cluster entfernt, wird das LDAP-Verzeichnis deaktiviert, aber
nicht gelöscht. Lokale Konten funktionieren weiterhin. Die Seite Einstellungen behält die
Domain, die Administratorgruppe und die Synchronisierung bei und zeigt eine Warnung an. Wenn die Domain
zurückkommt, können sich ihre Benutzer wieder anmelden, ohne dass etwas zu tun ist. Dasselbe
geschieht nach einer Wiederherstellung, einem Klon oder einer Verschiebung auf einem Cluster
ohne diese Domain.

## E-Mail

GLPI sendet seine Benachrichtigungen über den Smarthost des Clusters. Benachrichtigungen sind
nur aktiv, wenn der Smarthost eingerichtet ist. Ohne ihn sendet GLPI nichts. Eine Änderung des
Smarthosts erreicht GLPI sofort.

Der Hostname des Pods ist der Hostname von GLPI, sodass das SMTP-EHLO den FQDN verwendet.

## Inventarisierung mit GLPI Agent

GLPI füllt seine Asset-Liste über GLPI Agent, der auf jedem Computer installiert ist. Die Karte
**Agenten** der Einstellungen schaltet die Inventarisierung ein, legt fest, wie sich die
Agenten authentifizieren, und schaltet die Paketverteilung ein. **In GLPI verwaltet** lässt
die Einstellungen von GLPI unberührt: Instanzen, die vor diesen Einstellungen installiert
wurden, beginnen in diesem Zustand. Die Seite **Registrierung** erstellt die
Registrierungsschlüssel und gibt die Installationsbefehle aus. Die Seite **Agenten** listet
die Agenten auf und gibt die Befehle zur Aktualisierung aus. Die Einzelheiten stehen im
[Agentenhandbuch](agent-guide.md).

Die Paketverteilung installiert das mit dem Modul ausgelieferte Plugin GLPI Inventory. Beim
Abschalten wird das Plugin deaktiviert, seine Pakete und Aufgaben bleiben aber erhalten. Ein
von Hand aus dem Marketplace installiertes Plugin wird nie ersetzt. Die Verwendung steht im
[Verteilungshandbuch](deploy-guide.md).

## GLPI-Zustand auf der Statusseite

Die Karten **GLPI-Zustand** der Statusseite zeigen die heute gesehenen Agenten und die seit 7
Tagen stillen, die Authentifizierung der Agenten und das Verteilungs-Plugin, die wartenden
oder fehlgeschlagenen E-Mails und den letzten Lauf der automatischen Aktionen von GLPI. Eine
Warnung erscheint, wenn sich die Agenten nicht authentifizieren, wenn die Inventarisierung
keine Authentifizierungsmethode hat, wenn E-Mails fehlschlagen oder wenn die automatischen
Aktionen seit 15 Minuten nicht gelaufen sind. Der Container führt sie jede Minute aus: Eine
längere Pause bedeutet, dass sie stehen geblieben sind, und E-Mails und Verteilungsaufträge
warten. Starten Sie dann die Anwendung neu.

## Zeitzone

GLPI verwendet die Zeitzone des Knotens, für PHP und für die Datenbank. Das Modul liest sie
bei jedem Start der Anwendung. Starten Sie nach einer Änderung der Zeitzone des Knotens die
Anwendung auf der Seite **Status** neu.

Eine in GLPI festgelegte Zeitzone hat Vorrang: die globale unter
**Konfiguration > Allgemein > Standardwerte** und die, die ein Benutzer in seinen
Einstellungen festlegt. Kann das Modul die Zeitzone des Knotens nicht lesen, läuft GLPI in
UTC, und das Modul protokolliert eine Warnung.

Ältere Releases haben GLPI in UTC betrieben. Beim Update verhalten sich zwei Arten von
Zeitangaben unterschiedlich.

Ein Datum mit Uhrzeit behält seinen Zeitpunkt, und GLPI zeigt es in Ortszeit an. Das gilt für
Tickets und für eine von Hand eingegebene Uhrzeit, etwa bei einer geplanten Aufgabe. Die
angezeigte Stunde verschiebt sich: Eine unter UTC auf 14:00 geplante Aufgabe wird im Winter in
Paris um 15:00 angezeigt.

Eine Uhrzeit ohne Datum behält ihre Zahl und bedeutet nun Ortszeit. Das gilt für die Zeiten
der Kalender, die Supportzeiten der Verträge und das Ausführungsfenster der automatischen
Aktionen. Ein Kalender von 08:00 bis 20:00 war in UTC und ist nun in Ortszeit. Neue
SLA-Fälligkeiten und die Läufe der automatischen Aktionen folgen ihm. Wenn Sie diese Zeiten
verschoben hatten, um UTC auszugleichen, setzen Sie sie zurück.

Prüfen Sie nach dem Update die geplanten Aufgaben, die Kalender, die Vertragszeiten und die
Ausführungsfenster der automatischen Aktionen.

In einer Zeitzone mit Sommerzeit kann die Seite **Status** jeden Herbst in der doppelten
Stunde bis zu eine Stunde lang warnen, dass die automatischen Aktionen stehen geblieben sind.

GLPI rechnet die Datumsangaben nur um, wenn `use_timezones` in `config_db.php` im Volume `glpi-data`
auf true steht. Nach einer Installation steht es auf true. Wenn jemand es ausgeschaltet hat,
sind PHP und die Datenbank uneinig, und neue Datumsangaben sind falsch. Schalten Sie es wieder ein und
starten Sie dann die Anwendung neu:

```sh
runagent -m glpi1 podman exec -ti glpi-app php /var/www/glpi/bin/console database:enable_timezones
```

## Backup, Wiederherstellung, Klonen und Verschieben

Das Backup enthält einen Dump der Datenbank, die Datenbankpasswörter und das Volume
`glpi-data`. Die Passwörter müssen zu `config_db.php` passen, das im Volume liegt, daher
gehören sie zusammen. Die Caches, Sitzungen, temporären Dateien und Protokolle von GLPI sind
nicht im Backup, sodass sich die Benutzer nach einer Wiederherstellung neu anmelden.

Das Backup einer konfigurierten Instanz benötigt ein laufendes MariaDB, weil der Dump daraus
erzeugt wird. Läuft MariaDB nicht oder schlägt der Dump fehl, schlägt das Backup mit einer
Meldung im Protokoll fehl. Die älteren Backups bleiben erhalten. Starten Sie GLPI und führen
Sie das Backup erneut aus.

Eine nie konfigurierte Instanz hat keine Datenbank. Sie kann gesichert und wiederhergestellt
werden und bleibt nach der Wiederherstellung unkonfiguriert, mit den Standardwerten einer
Neuinstallation.

Eine Wiederherstellung, ein Klon und eine Verschiebung ergeben eine identische Kopie: gleicher
Hostname, gleiche Einstellungen, Daten und gleiches `glpi`-Passwort. Ist die Benutzerdomain
nicht im Cluster, können sich bis zu ihrer Rückkehr nur die lokalen Konten anmelden.

Eine Wiederherstellung an Ort und Stelle ersetzt die Instanz. Die alte Instanz wird am Ende
der Wiederherstellung entfernt, und der Hostname antwortet dabei möglicherweise einige
Sekunden lang nicht.

Ein Klon oder eine Wiederherstellung neben einer laufenden Quelle ergibt eine Kopie mit
demselben Hostnamen. Unter diesem Namen kann jede der beiden Instanzen antworten, geben Sie
daher einer von ihnen in den Einstellungen einen neuen Hostnamen. Wenn GLPI bereits Agenten
kennt, verwenden Sie zuerst **Hostnamen ändern**.

Let's Encrypt ist nach einer Wiederherstellung, einem Klon oder einer Verschiebung
ausgeschaltet, weil das DNS möglicherweise noch nicht auf den Knoten zeigt. Schalten Sie es in
den Einstellungen wieder ein, sobald das DNS auf den Knoten zeigt.

Eine E-Mail, die beim Erstellen des Backups noch in der Warteschlange von GLPI stand, wird
möglicherweise zweimal versendet.

Ein mit Release 1.1.0 oder älter erstelltes Backup kann nicht wiederhergestellt werden,
solange seine Quelle installiert ist, auch nicht an Ort und Stelle. Die Wiederherstellung
installiert das Release, das das Backup erstellt hat, und dieses Release lehnt den Hostnamen
der Quelle ab. Wenn eine solche Wiederherstellung gelingt, behält sie die
Let's-Encrypt-Einstellung des Backups.

## Upgrade

Das GLPI-Image aktualisiert das Datenbankschema beim Start, wenn sich seine Version ändert.
MariaDB aktualisiert auch seine eigenen Tabellen. Nach einem Update schreibt das Modul seine
Einstellungen erneut nach GLPI.

Sichern Sie die Instanz vor einem Upgrade auf eine neue Hauptversion von GLPI und prüfen Sie,
dass Ihre Plugins diese unterstützen. Renovate öffnet die Pull Requests für die
Image-Updates. Es bleibt auf dem MariaDB-Zweig 12.3 und mergt nie von selbst eine neue
Hauptversion von GLPI.

## Deinstallation

```sh
remove-module --no-preserve glpi1
```

Das Modul gibt die Benutzerdomain frei. Der Core entfernt die Traefik-Route.

## Fehlerbehebung

Lesen Sie die Protokolle des Moduls in der NS8-Oberfläche oder auf dem Knoten:

```sh
journalctl _UID=$(id -u glpi1) -f
```

Zeigen Sie die Umgebung des Moduls an:

```sh
runagent -m glpi1 env
```

Führen Sie die GLPI-Konsole aus:

```sh
runagent -m glpi1 podman exec -ti glpi-app php /var/www/glpi/bin/console list
```

Führen Sie die Benutzersynchronisierung jetzt aus:

```sh
runagent -m glpi1 systemctl --user start glpi-ldap-sync.service
```

Der erste Start dauert etwa eine Minute: GLPI installiert seine Datenbank. Die Einstellungen
erreichen GLPI, sobald es antwortet, innerhalb von 10 Minuten.

Domainbenutzer können sich nicht anmelden: Prüfen Sie, dass die Domain erreichbar ist, führen
Sie dann `glpi-apply-config` aus und lesen Sie die Ausgabe. Sie nennt den fehlgeschlagenen
Schritt.

Keine E-Mail: Prüfen Sie den Smarthost in den Cluster-Einstellungen und führen Sie dann
erneut `glpi-apply-config` aus.
