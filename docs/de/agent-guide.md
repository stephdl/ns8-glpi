# Agentenhandbuch

[English](../agent-guide.md) · [Français](../fr/agent-guide.md) · [Español](../es/agent-guide.md) · [Italiano](../it/agent-guide.md) · **Deutsch**

Dieses Handbuch richtet sich an die Personen, die die Computer an GLPI anbinden und Software
auf ihnen installieren. Die Moduleinstellungen stehen im
[Administrationshandbuch](admin-guide.md).

GLPI füllt seine Asset-Liste über [GLPI Agent](https://github.com/glpi-project/glpi-agent), der
auf jedem Computer installiert ist. Der Agent sendet Hardware und Software des Computers von
selbst an GLPI, etwa einmal täglich. Mit eingeschalteter Paketverteilung fragt er bei GLPI
auch nach Software, die installiert oder entfernt werden soll.

```mermaid
flowchart LR
    A["GLPI Agent<br/>on a computer"] -- "HTTPS https://host/<br/>OAuth token" --> T["Traefik :443"]
    T --> G["GLPI<br/>native inventory"]
    T --> P["GLPI Inventory plugin<br/>deploy jobs"]
    G --> C[("Computers,<br/>software, devices")]
    G -. "request an inventory<br/>port 62354, optional" .-> A
```

Der Agent verbindet sich mit GLPI auf Port 443, über dieselbe Route wie die Webseiten. GLPI
kontaktiert den Agenten nur, wenn jemand in GLPI auf **Inventarisierung anfordern** klickt,
siehe den letzten Abschnitt.

## 1. Einstellungen in NethServer

Öffnen Sie die Seite **Einstellungen** der Instanz, Karte **Agenten**.

- **Inventarisierung**: Mit **Aktiviert** nimmt GLPI Inventare an. **In GLPI verwaltet**
  lässt die Inventarisierungseinstellungen von GLPI unverändert. Instanzen, die installiert
  wurden, bevor es diese Seite gab, beginnen in diesem Zustand, sodass eine von Hand
  eingerichtete Inventarisierung weiter funktioniert.
- **Authentifizierung der Agenten**: **Registrierungsschlüssel** ist die empfohlene Methode.
  Jeder Schlüssel ist ein GLPI-OAuth-Client, einer pro Kunde oder Standort, und Sie können
  einen entfernen, ohne die anderen anzutasten. **Gemeinsame Anmeldung** gibt allen Agenten
  denselben Benutzernamen und dasselbe Passwort. **Keine Authentifizierung** erlaubt jedem,
  der den Hostnamen erreicht, gefälschte Computer zu senden.
- **Paketverteilung**: installiert und aktiviert das Plugin GLPI Inventory. Siehe Abschnitt 5.
  **Aktiviert** kann nicht gewählt werden, solange die Inventarisierung deaktiviert ist oder
  sich die Agenten nicht authentifizieren: Der Grund steht unter den Optionen.

Neue Instanzen starten mit aktivierter Inventarisierung, Registrierungsschlüsseln und
deaktivierter Verteilung.

## 2. Einen Computer registrieren

Öffnen Sie die Seite **Registrierung** der Instanz.

1. Mit Registrierungsschlüsseln klicken Sie auf **Registrierungsschlüssel hinzufügen** und
   geben ihm einen Namen, zum Beispiel den Kunden oder den Standort. Die Installationsbefehle
   öffnen sich. Bei gemeinsamer Anmeldung oder ohne Authentifizierung klicken Sie auf
   **Installationsbefehle anzeigen**.
2. Legen Sie das **Tag des Agenten** fest. Vorgegeben ist der Name des Schlüssels.
   GLPI-Regeln können es nutzen, um den Computer der richtigen Einheit zuzuordnen.
3. Kopieren Sie den Befehl für das Betriebssystem und führen Sie ihn auf dem Computer aus:
   - **Windows**: in PowerShell als Administrator.
   - **Linux**: als root, zum Beispiel nach `sudo -i`.
   - **macOS**: im Terminal. `sudo` fragt nach dem Administratorpasswort.

Jeder Befehl ist eine Zeile. Er lädt das Registrierungsskript dieser Modulversion,
[`scripts/enroll.sh`](../../scripts/enroll.sh) oder [`scripts/enroll.ps1`](../../scripts/enroll.ps1),
von GitHub herunter. Das Skript installiert Perl, wenn es fehlt, wie bei einem minimalen Rocky
Linux, installiert GLPI Agent aus seinen GitHub-Releases, schreibt dessen Einstellungen in eine
Datei, die nur root lesen kann, und sendet ein erstes Inventar. Es endet mit
`GLPI Agent 1.21 is linked to ...` oder mit dem Grund des Fehlschlags: abgelehnte Zugangsdaten,
geändertes Zertifikat, Inventarisierung deaktiviert. Einige Sekunden später erscheint der
Computer auf der Seite **Agenten** und in GLPI unter **Assets > Computer**.

Das Skript prüft die SHA-256-Summe des Installationsprogramms, bevor es dieses ausführt. Für
die Agentenversion des Moduls stehen die Prüfsummen im Skript selbst, und die Ausgabe lautet
`verified with this script`. Eine andere Version, angegeben mit `--version` oder `-Version`,
verwendet die mit ihrem Release veröffentlichte Liste `glpi-agent-<version>.sha256`, und die
Ausgabe lautet `verified with the list published with the release`. Diese zweite Prüfung ist
schwächer: Die Liste stammt von derselben Stelle wie das Installationsprogramm, sie erkennt
also einen beschädigten Download, aber kein ausgetauschtes Release. Eine falsche Prüfsumme
oder eine nicht gefundene Prüfsumme stoppt das Skript, bevor der Agent installiert wird.

Führen Sie denselben Befehl erneut aus, um die Einstellungen eines Computers zu ändern, zum
Beispiel nach einer Neuerzeugung des Geheimnisses: Ein bereits installierter Agent wird nur
neu konfiguriert. Der Computer muss `raw.githubusercontent.com` und `github.com` erreichen.
Laden Sie in einem abgeschotteten Netz zuerst das Skript und das Installationsprogramm des
Agenten herunter. Die Skripte lesen weder ein lokales Installationsprogramm noch eine lokale
Liste: Prüfen Sie das Installationsprogramm von Hand gegen `glpi-agent-<version>.sha256` seines
Releases, mit `sha256sum <file>` unter Linux, `shasum -a 256 <file>` unter macOS oder
`Get-FileHash -Algorithm SHA256 <file>` in PowerShell.

Die Befehle enthalten das Geheimnis des Schlüssels. Wer es hat, kann Computer an GLPI senden.
Geben Sie sie nur an die Personen weiter, die die Agenten installieren.

NethServer zeigt das Geheimnis nur einmal, beim Erstellen des Schlüssels. Kopieren Sie die
Befehle dann. Später bietet ein Klick auf den Schlüsselnamen **Geheimnis neu erzeugen** an:
Das liefert neue Befehle, und jeder mit dem alten Geheimnis installierte Computer
funktioniert nicht mehr, bis darauf die neuen Befehle ausgeführt werden. Die gemeinsame Anmeldung der Basic-Authentifizierung
funktioniert genauso. Ein GLPI-Super-Admin kann das Geheimnis weiterhin unter
**Konfiguration > OAuth Client** lesen.

Um die Computer eines Schlüssels abzuschneiden, verwenden Sie in seinem Menü
**Registrierungsschlüssel entfernen**. Ihr nächstes Inventar wird abgelehnt. Die Computer, die
bereits in GLPI sind, bleiben.

Meldet der Agent einen Fehler, führen Sie auf dem Computer `glpi-agent --force --debug` aus:

- `403 Inventory is disabled`: Die Inventarisierung ist in den Einstellungen ausgeschaltet.
- `401`: Der Schlüssel wurde entfernt, oder das Geheimnis ist falsch.
- `certificate verify failed`: Das Zertifikat von GLPI hat sich seit der Installation
  geändert. Führen Sie die Befehle erneut aus, oder schalten Sie Let's Encrypt in den
  Einstellungen ein.

## 3. Die Inventarisierung selbst in GLPI verwalten

Mit **In GLPI verwaltet** ändert NethServer nichts. Schalten Sie die Inventarisierung in GLPI
ein, unter **Administration > Inventarisierung**, und wählen Sie den **Authorization-Header**.
Für OAuth erstellen Sie unter **Konfiguration > OAuth Client** einen Client mit dem Grant
**Client Anmeldeinformationen** und dem Scope **inventory**.

Die Seite **Agenten** listet die Agenten weiterhin auf. Ist in GLPI die Basic-Authentifizierung
eingerichtet, ersetzt die Neuerzeugung auf der Seite **Registrierung** Ihr Passwort durch ein
neues. Bei von Hand eingerichtetem OAuth verwenden Sie in den Befehlen Ihre eigene Client-ID
und Ihr eigenes Geheimnis.

### Hostname und Zertifikat

Die Agenten behalten den Hostnamen. Sobald GLPI einen Agenten kennt, sperrt die Seite
**Einstellungen** den Hostnamen. **Hostnamen ändern** fragt nach einer Bestätigung und entsperrt ihn dann für
einen echten Wechsel. Jeder Computer benötigt dann den neuen Installationsbefehl.

Let's Encrypt kann jederzeit ein- oder ausgeschaltet werden. Die Agenten prüfen das Zertifikat
wie üblich und vertrauen außerdem dem Fingerabdruck des selbstsignierten Zertifikats des
Knotens, der bei der Installation angeheftet wurde. Ein Let's-Encrypt-Zertifikat besteht die
übliche Prüfung, und seine Erneuerungen ändern nichts. Zurück beim selbstsignierten Zertifikat
passt der angeheftete Fingerabdruck. Dieses Zertifikat gehört zum Knoten und gilt 10 Jahre.
Eine Wiederherstellung auf einem anderen Knoten oder ein neues Traefik ergibt ein neues: Die
ohne Let's Encrypt installierten Computer benötigen dann den Installationsbefehl erneut.

## 4. Die Agenten aktualisieren

Die Installationsbefehle liefern die Agentenversion des Moduls. Wenn ein neues Modul-Release
sie anhebt, markiert die Liste **Agenten** die älteren Agenten als **Veraltet**, und die
Statusseite zählt sie. Ein Agent aktualisiert sich nie selbst: Das Installationsprogramm
richtet lokale Pakete ein, außerhalb jedes Repositorys.

Die Liste hat zwei weitere Markierungen. **Still** kennzeichnet einen Agenten ohne Kontakt seit
7 Tagen. **Kein Inventar** kennzeichnet einen Agenten, der GLPI kontaktiert, aber nie ein
vollständiges Inventar gesendet hat: GLPI legt den Agenten beim ersten Kontakt an und den
Computer erst mit einem Inventar, daher hat dieser Agent keinen Computer unter
**Assets > Computer**. Löschen Sie ihn in GLPI unter
**Administration > Inventarisierung > Agenten**, wenn er ein Überbleibsel ist.

Klicken Sie auf der Seite **Agenten** auf **Agenten aktualisieren**. Bei veralteten Agenten
lautet die Schaltfläche **1 Agenten aktualisieren** oder **N Agenten aktualisieren**. Das
Fenster gibt zwei Sätze von Befehlen aus, einen zur Ausführung von Hand und einen für die
GLPI-Verteilung. Sie benötigen kein Geheimnis: Der Computer behält Schlüssel, Tag und
Einstellungen.

![Fenster Agenten aktualisieren](../images/deploy/win-agent-update-modal.png)

### Von Hand, auf einem Computer

Führen Sie den Befehl von **Ein Computer** wie bei der Installation aus: in PowerShell als
Administrator unter Windows, als root unter Linux, im Terminal unter macOS. Er endet mit
`GLPI Agent updated from 1.21 to 1.23`. Auf einem bereits aktuellen Computer gibt er
`GLPI Agent 1.21 is already installed` aus und endet.

Ein Update prüft das Installationsprogramm auf dieselbe Weise wie eine Installation, bevor es
ausgeführt wird. Siehe [Einen Computer registrieren](#2-einen-computer-registrieren).

### Mit der GLPI-Verteilung, auf allen Computern

Dafür ist die Paketverteilung erforderlich, siehe den nächsten Abschnitt.

1. Erstellen Sie ein Paket pro System, zum Beispiel **GLPI Agent-Update (Windows)**, mit einer
   Aktion **Befehl**: der Befehlszeile von **Alle Computer, mit der GLPI-Verteilung** für
   dieses System und der Prüfung **Rückgabewert ist gleich** `0`. Ein Windows-Befehl schlägt
   unter Linux fehl, mischen Sie die Systeme also nicht in einem Paket.
2. Senden Sie jedes Paket mit einer Aufgabe an die Computer seines Systems. Eine
   **Dynamische Gruppe** über den Namen des Betriebssystems hält die Liste aktuell, wenn
   Computer hinzukommen und wegfallen.

Der Agent ersetzt sich selbst, daher plant der Befehl das Update nur für 30 Sekunden später
ein: eine geplante Aufgabe namens **GLPI Agent update** unter Windows, `systemd-run` unter
Linux, eine Shell im Hintergrund unter macOS. Der Auftrag endet sofort mit Erfolg, dann zeigt
der Agent seine neue Version beim nächsten Kontakt. Auf einem bereits aktuellen Computer tut
der Befehl nichts, und der Auftrag endet ebenfalls mit Erfolg.

Unter Windows 11 hat ein Computer, der bereits die Version des Moduls hatte, das Paket mit
Erfolg ausgeführt und seinen Agenten behalten. Ein Update von einer älteren Version wurde für
dieses Handbuch unter Windows nicht erprobt.

### Die Agenten aktuell halten

Lassen Sie die Aufgabe aktiv, mit angehaktem
**Erneutes Vorbereiten der Aufgabe nach Ausführung zulassen**. Ein Computer, der
ausgeschaltet war, erhält das Update, wenn er zurückkommt, und die anderen tun nichts. Wenn ein
neues Modul-Release die Agentenversion anhebt, ändert sich der Befehl: Öffnen Sie erneut
**Agenten aktualisieren** und fügen Sie den neuen Befehl in jedes Paket ein. GLPI verweigert
die Änderung eines Pakets, solange eine aktive Aufgabe es verwendet, mit
**Änderung verweigert**: Entfernen Sie bei der Aufgabe den Haken bei **Aktiv**, ändern Sie das
Paket und setzen Sie den Haken wieder.

Unter Debian und Ubuntu weigert sich das Installationsprogramm, eine ältere Version über eine
neuere zu installieren.

## 5. Eine Anwendung verteilen

Mit der Paketverteilung kann GLPI Software auf den Computern installieren, aktualisieren oder
entfernen. Sie führt auf jedem Agenten Befehle als root oder SYSTEM aus, vergeben Sie die
GLPI-Verteilungsrechte daher nur an vertrauenswürdige Benutzer.

### Einschalten

1. Setzen Sie in den **Einstellungen** die **Paketverteilung** auf **Aktiviert** und speichern
   Sie. Das Modul installiert das mit ihm ausgelieferte Plugin GLPI Inventory. Ein
   Internetzugang ist nicht erforderlich.
2. Registrieren Sie die Computer erneut mit den Befehlen der Seite **Registrierung**. Mit
   eingeschalteter Verteilung fügen die Befehle dem Agenten die Aufgaben deploy und collect
   hinzu und richten ihn auf `https://host/plugins/glpiinventory/` aus. GLPI 12 vergibt
   Verteilungsaufträge nur auf dieser Adresse. Zuvor registrierte Computer senden weiterhin
   Inventare, erhalten aber keinen Auftrag, bis sie die neuen Befehle verwenden.

Die Spalte **Aufgaben** der Seite **Agenten** zeigt **Deploy** bei den Computern, die Aufträge
empfangen können.

### Ein Paket erstellen

Das Beispiel installiert `htop` unter Debian, Ubuntu und Rocky Linux. Die Screenshots stammen
aus einem echten Lauf auf einer Testinstanz.

1. Öffnen Sie in GLPI **Administration > GLPI Inventory**, dann
   **Bereitstellen > Paketverwaltung**.

   ![Menü Bereitstellen von GLPI Inventory](../images/deploy/01-deploy-menu.png)

2. Klicken Sie auf **Hinzufügen**, geben Sie dem Paket einen Namen, dann **Hinzufügen**.

   ![Neues Paket](../images/deploy/02-new-package.png)

3. Öffnen Sie den Reiter **Paket-Aktion**. Er hat vier Teile, jeder mit einem **+**, um ein
   Element hinzuzufügen:
   - **Revidiert** (Audits) werden zuerst ausgeführt und können das Paket überspringen, zum Beispiel
     **Datei existiert**, **Registry-Key ist vorhanden** oder **Registry-Wert ist gleich zu**.
     Nutzen Sie das, um nichts zu tun, wenn die Software bereits vorhanden ist.
   - **Dateien** werden vor den Aktionen an den Computer gesendet. Laden Sie hier ein MSI oder
     eine EXE hoch, oder wählen Sie eine Datei, die bereits im Ordner des GLPI-Servers liegt.
     Nur kleine Installationsprogramme: Jeder Agent lädt sie von GLPI herunter.
   - **Aktionen** laufen der Reihe nach. Eine Aktion **Befehl** führt eine Befehlszeile aus.
     Die anderen Aktionen kopieren, verschieben, löschen oder erstellen Dateien und Ordner.
   - **Benutzer-Interaktionen** zeigen der Person vor dem Computer eine Meldung, unter
     Windows.

4. Klicken Sie auf das **+** von **Aktionen**, wählen Sie den Typ **Befehl**, füllen Sie
   **Aktion Beschriftung** und **Ausführen** aus. Klicken Sie auf das **+** von
   **Ausführungsprüfung** und wählen Sie **Rückgabewert ist gleich** `0`, damit ein
   fehlgeschlagener Befehl als Fehler erscheint. Dann **Hinzufügen**.

   ![Aktion Befehl](../images/deploy/03-command-action.png)

   ![Fertiges Paket](../images/deploy/04-package-ready.png)

Beispiele für Befehle unter Linux:

| System | Installieren | Entfernen |
|---|---|---|
| Debian, Ubuntu | `DEBIAN_FRONTEND=noninteractive apt-get -y install htop` | `DEBIAN_FRONTEND=noninteractive apt-get -y remove htop` |
| Rocky, RHEL | `dnf -y install htop` | `dnf -y remove htop` |

Ein Befehl kann Debian und Rocky abdecken, wie in den Screenshots:

```sh
if command -v dnf >/dev/null; then dnf -y install htop; else DEBIAN_FRONTEND=noninteractive apt-get -y install htop; fi
```

### Software für Windows

Die folgenden Befehle wurden unter Windows 11 mit GLPI Agent 1.21 erprobt. Eine
Verteilungsaktion führt ihren Befehl als **SYSTEM** aus, ohne jemanden vor dem Bildschirm,
daher muss jedes Installationsprogramm still laufen. Der Befehl startet in einem
Arbeitsordner des Agenten unter `C:\Program Files\GLPI-Agent\var\`, in den die Dateien des
Pakets heruntergeladen werden. GLPI behält nur die letzten 10 Zeilen der Ausgabe jedes
Befehls.

Es gibt drei Wege, vom berechenbarsten zum am wenigsten berechenbaren.

**1. Die Installationsdatei im Paket.** Wählen Sie im Teil **Dateien** des Pakets den Typ
**Von Computer heraufladen** und das MSI oder die EXE, bis 20 MiB. Der Agent lädt die Datei
von GLPI herunter, dann führt die Aktion sie aus. Weder ein Internetzugang noch ein externes
Repository ist erforderlich, und die Version ist die von Ihnen getestete. Große Dateien
belasten GLPI: Mit den **Spiegelserver**-Einträgen des Menüs Bereitstellen können die Computer
eines Standorts sie lokal herunterladen.

![Datei eines Pakets](../images/deploy/win-01-msi-file.png)

Die Aktion gibt nur den Dateinamen an, da der Befehl im Ordner der Datei läuft:

![Aktion zur MSI-Installation](../images/deploy/win-02-msi-action.png)

| Installationsprogramm | Installieren | Entfernen |
|---|---|---|
| MSI | `msiexec /i "7z2601-x64.msi" /quiet /norestart` | `msiexec /x {23170F69-40C1-2702-2601-000001000000} /quiet /norestart` |
| EXE | der Schalter des Herstellers für stille Installation, oft `/S`, `/silent` oder `/quiet` | das Deinstallationsprogramm des Herstellers, mit demselben Schalter |

Ein neueres MSI derselben Software ersetzt meistens das alte: 7-Zip 26.01, über 7-Zip 25.01
gesendet, hinterließ ein einziges 7-Zip. Der Befehl zum Entfernen benötigt den Produktcode des
MSI. Um ihn zu lesen, senden Sie ein Paket mit diesem Befehl und öffnen dann sein Protokoll
unter **ausgeführte Aufgaben**:

```bat
powershell -NoProfile -Command "Get-CimInstance Win32_Product | Where-Object Name -like '*7-Zip*' | Select-Object Name, IdentifyingNumber"
```

**2. winget.** Es ist bei Windows 11 dabei und hat einen großen Katalog, ist aber eine App
jedes einzelnen Benutzers: Das Konto SYSTEM findet `winget` nicht in seinem Pfad, und ein
einfaches `winget install` schlägt in einem Verteilungsauftrag fehl. Rufen Sie es mit seinem
vollständigen Pfad auf und fügen Sie `--scope machine` hinzu, damit die Software für alle
Benutzer installiert wird:

```bat
powershell -NoProfile -Command "$w = Resolve-Path 'C:\Program Files\WindowsApps\Microsoft.DesktopAppInstaller_*_x64__8wekyb3d8bbwe\winget.exe' | Select-Object -Last 1; & $w install --id Notepad++.Notepad++ -e --silent --scope machine --accept-package-agreements --accept-source-agreements"
```

Fügen Sie `--version 8.9.8` hinzu, um eine bestimmte Version zu installieren. Um die Software
zu entfernen, verwenden Sie denselben Befehl mit
`uninstall --id Notepad++.Notepad++ -e --silent`. Die Installationsprogramme des Katalogs
stammen von den Herstellern: Einige ignorieren den Schalter für stille Installation, probieren
Sie sie zuerst aus.

![Protokoll einer winget-Installation](../images/deploy/win-08-winget-log.png)

Zum Aktualisieren verwenden Sie `upgrade` anstelle von `install`. Gibt es nichts zu
aktualisieren, gibt winget `0x8A15002B` zurück, und der Auftrag zeigt einen Fehler:

![winget upgrade ohne verfügbares Update](../images/deploy/win-09-winget-no-update-error.png)

Eine Prüfung akzeptiert nur einen Rückgabecode, und zwei Prüfungen addieren sich nicht: Der
Agent bricht bei der ersten fehlschlagenden ab. Daher wandelt der Befehl diesen Code selbst in
0 um:

```bat
powershell -NoProfile -Command "$w = Resolve-Path 'C:\Program Files\WindowsApps\Microsoft.DesktopAppInstaller_*_x64__8wekyb3d8bbwe\winget.exe' | Select-Object -Last 1; & $w upgrade --id Notepad++.Notepad++ -e --silent --scope machine --accept-package-agreements --accept-source-agreements; $c = $LASTEXITCODE; if ($c -eq -1978335189) { exit 0 }; exit $c"
```

![Aktion winget upgrade](../images/deploy/win-03-winget-action.png)

**3. Chocolatey.** Es ist für den unbeaufsichtigten Betrieb als SYSTEM gemacht und gibt 0
zurück, wenn es nichts zu tun gibt. Es muss zuerst installiert werden, mit einem eigenen
Paket:

```bat
powershell -NoProfile -ExecutionPolicy Bypass -Command "[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor 3072; iex ((New-Object Net.WebClient).DownloadString('https://community.chocolatey.org/install.ps1'))"
```

Danach ist jede Software ein Befehl. Verwenden Sie den vollständigen Pfad, da der Agent einen
neuen Pfad erst nach seinem Neustart liest:

| Aufgabe | Befehl |
|---|---|
| Installieren | `C:\ProgramData\chocolatey\bin\choco.exe install putty -y --no-progress` |
| Eine Software aktualisieren | `C:\ProgramData\chocolatey\bin\choco.exe upgrade putty -y --no-progress` |
| Alles damit Installierte aktualisieren | `C:\ProgramData\chocolatey\bin\choco.exe upgrade all -y --no-progress` |
| Entfernen | `C:\ProgramData\chocolatey\bin\choco.exe uninstall putty -y` |

Das öffentliche Chocolatey-Repository begrenzt die Downloads, und seine Pakete werden von
Freiwilligen gepflegt: Für viele Computer ist ein internes Repository oder die kostenpflichtige
Edition sicherer.

Kurz gesagt: die Installationsdatei für die wichtige Software, winget für den Rest unter
Windows 11 und Chocolatey, wenn es bereits im Einsatz ist.

### Eine Software entfernen

Erstellen Sie ein zweites Paket mit dem Befehl zum Entfernen aus den Tabellen oben und senden
Sie es auf dieselbe Weise.

### An die Computer senden

1. Öffnen Sie **Administration > GLPI Inventory**, dann
   **Aufgaben > Aufgabenverwaltung**, und klicken Sie auf **Hinzufügen**. Benennen Sie die
   Aufgabe und klicken Sie auf **Hinzufügen**. Haken Sie dann **Aktiv** an und klicken Sie auf
   **Speichern**. Eine nicht aktive Aufgabe läuft nie.

   ![Aufgabe](../images/deploy/05-task.png)

2. Öffnen Sie den Reiter **Aufgabenkonfiguration**. Benennen Sie den Auftrag, setzen Sie
   **Modul-Methode** auf **Paket Bereitstellung**, dann **Hinzufügen**.
3. Klicken Sie auf **Ziele**, wählen Sie den Typ **Paket** und das Paket, dann
   **Add Target Item** (Ziel hinzufügen).

   ![Ziel des Auftrags](../images/deploy/06-job-target.png)

4. Klicken Sie auf **Beteiligte**, wählen Sie **Computer** und einen Computer, dann
   **Add Actor Item** (Beteiligten hinzufügen). Wiederholen Sie das für jeden Computer, oder
   wählen Sie stattdessen eine Gruppe. Eine **Statische Gruppe** ist eine feste Liste. Eine
   **Dynamische Gruppe** ist eine GLPI-Suche, zum Beispiel alle Computer mit dem Tag `acme`
   oder alle Computer ohne Firefox in ihrer Software. Klicken Sie auf **Aktualisieren**.

   ![Ziel und Beteiligter des Auftrags](../images/deploy/07-job-actor.png)

   Ein Auftrag kann mehrere Pakete senden: Sie laufen nacheinander.

   ![Auftrag mit mehreren Paketen](../images/deploy/win-05-job.png)

5. GLPI bereitet den Auftrag innerhalb einer Minute vor. Jeder Agent holt ihn beim nächsten
   Kontakt ab. Um ihn jetzt auszuführen, klicken Sie auf der Seite des Computers in GLPI auf
   **Inventarisierung anfordern** (siehe den letzten Abschnitt), oder führen Sie auf dem
   Computer `glpi-agent --force` aus. Unter Windows, in PowerShell als Administrator:
   `& "C:\Program Files\GLPI-Agent\glpi-agent.bat" --force`.

Der Reiter **ausgeführte Aufgaben** der Aufgabe zeigt, wie viele Computer vorbereitet sind,
laufen, erfolgreich waren oder einen Fehler haben. Klicken Sie auf einen Zustand, um die
Computer und die Ausgabe der Befehle zu sehen: Ein fehlgeschlagener Befehl zeigt seinen
Rückgabecode und seine letzten Zeilen.

![Ausgeführte Aufgaben](../images/deploy/08-job-executions.png)

![Ausgeführte Aufgaben unter Windows](../images/deploy/win-07-job-executions.png)

Ein Auftrag mit Fehler wird jede Minute erneut vorbereitet und läuft bei jedem Kontakt des
Agenten erneut, bis er gelingt. Korrigieren Sie das Paket, oder entfernen Sie bei der Aufgabe
den Haken bei **Aktiv**, um ihn zu stoppen.

### Die Software nach Zeitplan aktualisieren

Eine Aufgabe kann die Software aktuell halten. Ihr Paket führt einen Update-Befehl aus, etwa
`choco upgrade all` oder den obigen winget-Befehl `upgrade`. Haken Sie bei der Aufgabe
**Erneutes Vorbereiten der Aufgabe nach Ausführung zulassen** an: Nach einem erfolgreichen Lauf
bereitet GLPI den Auftrag erneut vor, sodass er bei jedem Kontakt des Agenten läuft.
**Zeitfenster für Vorbereitung** und **Zeitfenster zur Ausführung** beschränken die Läufe auf
die von Ihnen gewählten Stunden, zum Beispiel nachts. Diese Option wurde für dieses Handbuch
nicht ausgeführt: Probieren Sie sie zuerst auf einem Computer aus.

![Formular der Aufgabe](../images/deploy/win-04-task-recurring.png)

### Benutzer Software selbst installieren lassen

Wählen Sie im Hauptformular des Pakets eine Gruppe unter
**Aktiviere die Verteilung über eine Aufgabe für die folgende Gruppe**. Die Benutzer dieser
Gruppe finden das Paket dann in der vereinfachten Oberfläche von GLPI und installieren es auf
ihrem eigenen Computer.

## 6. Ein Inventar von GLPI aus anfordern

GLPI kann einen Agenten sofort um ein Inventar bitten, über die Schaltfläche
**Inventarisierung anfordern** eines Computers, im Teil **Inventarinformation** seiner Seite.
Der Agent führt dann auch seine ausstehenden Verteilungsaufträge aus. **Agentenstatus** zeigt,
ob GLPI den Agenten erreicht.

![Inventarisierung anfordern](../images/deploy/win-06-request-inventory.png)

Die Installationsbefehle erlauben dies von der Adresse aus, die im Installationsfenster
festgelegt wurde, standardmäßig dem Namen des GLPI-Servers. Der Agent löst einen Namen jede
Minute neu auf. Hinter einem Router oder in einer Cloud erreicht GLPI den Computer von seiner
öffentlichen Adresse aus: Geben Sie einen Namen an, der auf sie auflöst, eine IP-Adresse oder
ein Netz wie 10.0.0.0/24. Öffnen Sie auf dem Computer den Port 62354/tcp für diese Adresse.
