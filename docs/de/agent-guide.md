# Agentenhandbuch

[English](../agent-guide.md) · [Français](../fr/agent-guide.md) · [Español](../es/agent-guide.md) · [Italiano](../it/agent-guide.md) · **Deutsch**

Dieses Handbuch richtet sich an die Personen, die die Computer an GLPI anbinden. Wie Sie Software auf
ihnen installieren, steht im [Verteilungshandbuch](deploy-guide.md). Die Moduleinstellungen stehen im
[Administrationshandbuch](admin-guide.md).

**Kurz gesagt:** Öffnen Sie die Seite **Registrierung**, fügen Sie einen Schlüssel hinzu, kopieren Sie den
Befehl und führen Sie ihn auf dem Computer aus. Der Computer erscheint dann auf der Seite **Agenten**.

| Ich möchte | Siehe |
|---|---|
| Festlegen, wie sich Agenten verbinden | [Einstellungen in NethServer](#einstellungen-in-nethserver) |
| Einen Computer anbinden | [Einen Computer registrieren](#einen-computer-registrieren) |
| Einen Schlüssel ändern oder entfernen | [Die Registrierungsschlüssel verwalten](#die-registrierungsschlüssel-verwalten) |
| Einen Agenten reparieren, der einen Fehler meldet | [Fehlerbehebung](#fehlerbehebung) |
| Die Agenten aktualisieren | [Die Agenten aktualisieren](#die-agenten-aktualisieren) |
| Jetzt ein Inventar erhalten | [Ein Inventar von GLPI aus anfordern](#ein-inventar-von-glpi-aus-anfordern) |
| Den Hostnamen oder das Zertifikat ändern | [Hostname und Zertifikat](#hostname-und-zertifikat) |
| Meine eigenen GLPI-Inventarisierungseinstellungen behalten | [Die Inventarisierung selbst in GLPI verwalten](#die-inventarisierung-selbst-in-glpi-verwalten) |

## Funktionsweise

[GLPI Agent](https://github.com/glpi-project/glpi-agent) ist auf jedem Computer installiert. Er sendet
Hardware und Software des Computers von selbst an GLPI, etwa einmal täglich. Mit eingeschalteter
Paketverteilung fragt er bei GLPI auch nach Software, die installiert oder entfernt werden soll.

```mermaid
flowchart LR
    A["GLPI Agent<br/>on a computer"] -- "HTTPS https://host/<br/>OAuth token" --> T["Traefik :443"]
    T --> G["GLPI<br/>native inventory"]
    T --> P["GLPI Inventory plugin<br/>deploy jobs"]
    G --> C[("Computers,<br/>software, devices")]
    G -. "request an inventory<br/>port 62354, optional" .-> A
```

Der Agent verbindet sich mit GLPI auf Port 443, über dieselbe Route wie die Webseiten. GLPI kontaktiert
den Agenten nur, wenn jemand auf **Inventarisierung anfordern** klickt, siehe
[Ein Inventar von GLPI aus anfordern](#ein-inventar-von-glpi-aus-anfordern).

## Einstellungen in NethServer

Öffnen Sie die Seite **Einstellungen** der Instanz, Karte **Agenten**. Neue Instanzen starten mit
aktivierter Inventarisierung, Registrierungsschlüsseln und deaktivierter Verteilung.

| Einstellung | Auswahl | Wirkung |
|---|---|---|
| **Inventarisierung** | **Aktiviert** | GLPI nimmt Inventare an. |
| | **In GLPI verwaltet** | Die Inventarisierungseinstellungen von GLPI bleiben unverändert. Instanzen, die installiert wurden, bevor es diese Seite gab, beginnen in diesem Zustand, sodass eine von Hand eingerichtete Inventarisierung weiter funktioniert. |
| **Authentifizierung der Agenten** | **Registrierungsschlüssel** | Empfohlen. Jeder Schlüssel ist ein GLPI-OAuth-Client, einer pro Kunde oder Standort. Sie können einen entfernen, ohne die anderen anzutasten. |
| | **Gemeinsame Anmeldung** | Alle Agenten verwenden denselben Benutzernamen und dasselbe Passwort. |
| | **Keine Authentifizierung** | Jeder, der den Hostnamen erreicht, kann gefälschte Computer senden. |
| **Paketverteilung** | **Aktiviert** | Installiert und aktiviert das Plugin GLPI Inventory, siehe das [Verteilungshandbuch](deploy-guide.md). Kann nicht gewählt werden, solange die Inventarisierung deaktiviert ist oder sich die Agenten nicht authentifizieren: Der Grund steht unter den Optionen. |

## Einen Computer registrieren

1. Öffnen Sie die Seite **Registrierung** der Instanz. Mit Registrierungsschlüsseln klicken Sie auf
   **Registrierungsschlüssel hinzufügen** und geben ihm einen Namen, zum Beispiel den Kunden oder den
   Standort. Die Installationsbefehle öffnen sich. Bei gemeinsamer Anmeldung oder ohne Authentifizierung
   klicken Sie auf **Installationsbefehle anzeigen**.
2. Legen Sie das **Tag des Agenten** fest. Vorgegeben ist der Name des Schlüssels. GLPI-Regeln können es
   nutzen, um den Computer der richtigen Einheit zuzuordnen.
3. Kopieren Sie den Befehl für das Betriebssystem und führen Sie ihn auf dem Computer aus:
   - **Windows**: in PowerShell als Administrator.
   - **Linux**: als root, zum Beispiel nach `sudo -i`.
   - **macOS**: im Terminal. `sudo` fragt nach dem Administratorpasswort.

Der Befehl endet mit `GLPI Agent 1.21 is linked to ...` oder mit dem Grund des Fehlschlags: abgelehnte
Zugangsdaten, geändertes Zertifikat, Inventarisierung deaktiviert. Einige Sekunden später erscheint der
Computer auf der Seite **Agenten** und in GLPI unter **Assets > Computer**.

Um die Einstellungen eines Computers zu ändern, führen Sie den Befehl erneut aus. Ein bereits
installierter Agent wird nur neu konfiguriert.

> **Halten Sie die Befehle geheim.** Sie enthalten das Geheimnis des Schlüssels. Wer es hat, kann Computer
> an GLPI senden. Geben Sie sie nur an die Personen weiter, die die Agenten installieren.

<details>
<summary>Was der Befehl tut</summary>

Er ist eine Zeile. Er lädt das Registrierungsskript dieser Modulversion,
[`scripts/enroll.sh`](../../scripts/enroll.sh) oder [`scripts/enroll.ps1`](../../scripts/enroll.ps1), von
GitHub herunter. Das Skript macht dann Folgendes:

1. Es installiert Perl, wenn es fehlt, wie bei einem minimalen Rocky Linux.
2. Es installiert GLPI Agent aus seinen GitHub-Releases.
3. Es schreibt dessen Einstellungen in eine Datei, die nur root lesen kann.
4. Es sendet ein erstes Inventar.

</details>

<details>
<summary>Wie das Installationsprogramm geprüft wird</summary>

Das Skript prüft die SHA-256-Summe des Installationsprogramms, bevor es dieses ausführt. Eine falsche oder
nicht gefundene Prüfsumme stoppt das Skript, bevor der Agent installiert wird.

| Agentenversion | Herkunft der Prüfsumme | Die Ausgabe lautet |
|---|---|---|
| Die des Moduls | das Skript selbst | `verified with this script` |
| Eine andere, angegeben mit `--version` oder `-Version` | die mit ihrem Release veröffentlichte Liste `glpi-agent-<version>.sha256` | `verified with the list published with the release` |

Die zweite Prüfung ist schwächer: Die Liste stammt von derselben Stelle wie das Installationsprogramm, sie
erkennt also einen beschädigten Download, aber kein ausgetauschtes Release.

</details>

<details>
<summary>Abgeschottetes Netz, ohne Zugriff auf GitHub</summary>

Der Computer muss `raw.githubusercontent.com` und `github.com` erreichen. Laden Sie in einem
abgeschotteten Netz zuerst das Skript und das Installationsprogramm des Agenten herunter. Die Skripte
lesen weder ein lokales Installationsprogramm noch eine lokale Liste: Prüfen Sie das Installationsprogramm
von Hand gegen `glpi-agent-<version>.sha256` seines Releases:

| System | Befehl |
|---|---|
| Linux | `sha256sum <file>` |
| macOS | `shasum -a 256 <file>` |
| Windows, in PowerShell | `Get-FileHash -Algorithm SHA256 <file>` |

</details>

## Die Registrierungsschlüssel verwalten

**Kopieren Sie die Befehle beim Erstellen des Schlüssels.** NethServer zeigt das Geheimnis nur einmal. Ein
GLPI-Super-Admin kann es weiterhin unter **Konfiguration > OAuth Client** lesen.

**Geheimnis verloren:** Klicken Sie auf den Schlüsselnamen, dann auf **Geheimnis neu erzeugen**. Das liefert
neue Befehle. Jeder mit dem alten Geheimnis installierte Computer funktioniert nicht mehr, bis darauf die
neuen Befehle ausgeführt werden. Die gemeinsame Anmeldung funktioniert genauso.

**Die Computer eines Schlüssels abschneiden:** Verwenden Sie in seinem Menü
**Registrierungsschlüssel entfernen**. Ihr nächstes Inventar wird abgelehnt. Die Computer, die bereits in
GLPI sind, bleiben.

## Fehlerbehebung

Führen Sie auf dem Computer `glpi-agent --force --debug` aus und suchen Sie den Fehler:

| Fehler | Ursache | Lösung |
|---|---|---|
| `403 Inventory is disabled` | Die Inventarisierung ist ausgeschaltet. | Schalten Sie sie in den Einstellungen ein. |
| `401` | Der Schlüssel wurde entfernt, oder das Geheimnis ist falsch. | Führen Sie den Installationsbefehl eines gültigen Schlüssels aus. |
| `certificate verify failed` | Das Zertifikat von GLPI hat sich seit der Installation geändert. | Führen Sie den Installationsbefehl erneut aus, oder schalten Sie Let's Encrypt in den Einstellungen ein. |

Die Seite **Agenten** markiert auch die Agenten, die Aufmerksamkeit brauchen:

| Markierung | Bedeutung |
|---|---|
| **Veraltet** | Der Agent ist älter als die Version des Moduls. Siehe [Die Agenten aktualisieren](#die-agenten-aktualisieren). |
| **Still** | Kein Kontakt seit 7 Tagen. |
| **Kein Inventar** | Der Agent hat GLPI kontaktiert, aber nie ein vollständiges Inventar gesendet. GLPI legt den Computer erst mit einem Inventar an, daher steht er nicht unter **Assets > Computer**. Ist er ein Überbleibsel, löschen Sie den Agenten in GLPI unter **Administration > Inventarisierung > Agenten**. |

## Die Agenten aktualisieren

Ein Agent aktualisiert sich nie selbst: Das Installationsprogramm richtet lokale Pakete ein, außerhalb
jedes Repositorys. Wenn ein neues Modul-Release die Agentenversion anhebt, markiert die Liste **Agenten**
die älteren Agenten als **Veraltet**, und die Statusseite zählt sie.

Klicken Sie auf der Seite **Agenten** auf **Agenten aktualisieren**. Bei veralteten Agenten
lautet die Schaltfläche **1 Agenten aktualisieren** oder **N Agenten aktualisieren**. Das
Fenster gibt zwei Sätze von Befehlen aus, einen zur Ausführung von Hand und einen für die
GLPI-Verteilung. Sie benötigen kein Geheimnis: Der Computer behält Schlüssel, Tag und
Einstellungen.

![Fenster Agenten aktualisieren](../images/deploy/win-agent-update-modal.png)

Unter Debian und Ubuntu weigert sich das Installationsprogramm, eine ältere Version über eine
neuere zu installieren.

### Von Hand, auf einem Computer

Führen Sie den Befehl von **Ein Computer** wie bei der Installation aus: in PowerShell als
Administrator unter Windows, als root unter Linux, im Terminal unter macOS. Er endet mit
`GLPI Agent updated from 1.21 to 1.23`. Auf einem bereits aktuellen Computer gibt er
`GLPI Agent 1.21 is already installed` aus und endet.

Das Installationsprogramm wird auf dieselbe Weise geprüft wie bei einer Installation, siehe
[Einen Computer registrieren](#einen-computer-registrieren).

### Mit der GLPI-Verteilung, auf allen Computern

Dafür ist die Paketverteilung erforderlich, siehe das [Verteilungshandbuch](deploy-guide.md).

1. Erstellen Sie ein Paket pro System, zum Beispiel **GLPI Agent-Update (Windows)**. Ein Windows-Befehl
   schlägt unter Linux fehl, mischen Sie die Systeme also nicht in einem Paket.
2. Fügen Sie ihm eine Aktion **Befehl** hinzu: die Befehlszeile von
   **Alle Computer, mit der GLPI-Verteilung** für dieses System und die Prüfung
   **Rückgabewert ist gleich** `0`.
3. Senden Sie jedes Paket mit einer Aufgabe an die Computer seines Systems. Eine **Dynamische Gruppe** über
   den Namen des Betriebssystems hält die Liste aktuell, wenn Computer hinzukommen und wegfallen.
4. Um die Agenten aktuell zu halten, lassen Sie die Aufgabe aktiv, mit angehaktem
   **Erneutes Vorbereiten der Aufgabe nach Ausführung zulassen**. Ein Computer, der ausgeschaltet war,
   erhält das Update, wenn er zurückkommt, und die anderen tun nichts.

**Wenn ein neues Modul-Release die Agentenversion anhebt**, ändert sich der Befehl. Öffnen Sie erneut
**Agenten aktualisieren** und fügen Sie den neuen Befehl in jedes Paket ein. GLPI verweigert die Änderung
eines Pakets, solange eine aktive Aufgabe es verwendet, mit **Änderung verweigert**: Entfernen Sie bei der
Aufgabe den Haken bei **Aktiv**, ändern Sie das Paket und setzen Sie den Haken wieder.

<details>
<summary>Was auf dem Computer geschieht</summary>

Der Agent ersetzt sich selbst, daher plant der Befehl das Update nur für 30 Sekunden später
ein: eine geplante Aufgabe namens **GLPI Agent update** unter Windows, `systemd-run` unter
Linux, eine Shell im Hintergrund unter macOS. Der Auftrag endet sofort mit Erfolg, dann zeigt
der Agent seine neue Version beim nächsten Kontakt. Auf einem bereits aktuellen Computer tut
der Befehl nichts, und der Auftrag endet ebenfalls mit Erfolg.

Unter Windows 11 hat ein Computer, der bereits die Version des Moduls hatte, das Paket mit
Erfolg ausgeführt und seinen Agenten behalten. Ein Update von einer älteren Version wurde für
dieses Handbuch unter Windows nicht erprobt.

</details>

## Ein Inventar von GLPI aus anfordern

Klicken Sie auf der Seite eines Computers in GLPI, im Teil **Inventarinformation**, auf
**Inventarisierung anfordern**. Der Agent sendet sein Inventar sofort und führt auch seine ausstehenden
Verteilungsaufträge aus. **Agentenstatus** zeigt, ob GLPI den Agenten erreicht.

![Inventarisierung anfordern](../images/deploy/win-06-request-inventory.png)

GLPI muss den Computer auf Port 62354/tcp erreichen. Öffnen Sie diesen Port auf dem Computer für die Adresse
von GLPI. Die Installationsbefehle erlauben die Anfrage von der Adresse aus, die im Installationsfenster
festgelegt wurde, standardmäßig dem Namen des GLPI-Servers. Der Agent löst einen Namen jede Minute neu auf.

Hinter einem Router oder in einer Cloud erreicht GLPI den Computer von seiner öffentlichen Adresse aus:
Geben Sie einen Namen an, der auf sie auflöst, eine IP-Adresse oder ein Netz wie 10.0.0.0/24.

## Hostname und Zertifikat

**Hostname.** Die Agenten behalten ihn. Sobald GLPI einen Agenten kennt, sperrt die Seite **Einstellungen**
ihn. **Hostnamen ändern** fragt nach einer Bestätigung und entsperrt ihn dann für einen echten Wechsel. Jeder
Computer benötigt dann den neuen Installationsbefehl.

**Zertifikat.** Let's Encrypt kann jederzeit ein- oder ausgeschaltet werden. Eine Wiederherstellung auf einem
anderen Knoten oder ein neues Traefik ergibt ein neues selbstsigniertes Zertifikat: Die ohne Let's Encrypt
installierten Computer benötigen dann den Installationsbefehl erneut.

<details>
<summary>Wie die Agenten das Zertifikat prüfen</summary>

Die Agenten prüfen das Zertifikat wie üblich und vertrauen außerdem dem Fingerabdruck des selbstsignierten
Zertifikats des Knotens, der bei der Installation angeheftet wurde. Ein Let's-Encrypt-Zertifikat besteht die
übliche Prüfung, und seine Erneuerungen ändern nichts. Zurück beim selbstsignierten Zertifikat passt der
angeheftete Fingerabdruck. Dieses Zertifikat gehört zum Knoten und gilt 10 Jahre.

</details>

## Die Inventarisierung selbst in GLPI verwalten

Mit **In GLPI verwaltet** ändert NethServer nichts. Nehmen Sie die Einrichtung in GLPI vor:

1. Schalten Sie die Inventarisierung unter **Administration > Inventarisierung** ein und wählen Sie den
   **Authorization-Header**.
2. Für OAuth erstellen Sie unter **Konfiguration > OAuth Client** einen Client mit dem Grant
   **Client Anmeldeinformationen** und dem Scope **inventory**. Verwenden Sie in den Installationsbefehlen
   Ihre eigene Client-ID und Ihr eigenes Geheimnis.

Die Seite **Agenten** listet die Agenten weiterhin auf. Ist in GLPI die Basic-Authentifizierung eingerichtet,
ersetzt die Neuerzeugung auf der Seite **Registrierung** Ihr Passwort durch ein neues.
