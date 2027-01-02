# Verteilungshandbuch

[English](../deploy-guide.md) · [Français](../fr/deploy-guide.md) · [Español](../es/deploy-guide.md) · [Italiano](../it/deploy-guide.md) · **Deutsch**

Dieses Handbuch richtet sich an die Personen, die mit GLPI Software auf den Computern installieren,
aktualisieren oder entfernen. Die Computer müssen zuerst an GLPI angebunden sein, siehe das
[Agentenhandbuch](agent-guide.md).

**Kurz gesagt:** Schalten Sie die Verteilung ein, erstellen Sie ein **Paket** mit dem auszuführenden Befehl
und dann eine **Aufgabe**, die es an die Computer sendet.

> **Nur für vertrauenswürdige Benutzer.** Die Paketverteilung führt auf jedem Agenten Befehle als root oder
> SYSTEM aus. Vergeben Sie die GLPI-Verteilungsrechte mit Bedacht.

| Ich möchte | Siehe |
|---|---|
| Von vorn beginnen | [Die Verteilung einschalten](#die-verteilung-einschalten), [Ein Paket erstellen](#ein-paket-erstellen), [Das Paket an die Computer senden](#das-paket-an-die-computer-senden) |
| Sehen, warum ein Auftrag fehlgeschlagen ist | [Das Ergebnis verfolgen](#das-ergebnis-verfolgen) |
| Den richtigen Befehl finden | [Befehle für Linux](#befehle-für-linux), [Befehle für Windows](#befehle-für-windows) |
| Eine Software entfernen | [Eine Software entfernen](#eine-software-entfernen) |
| Software aktuell halten | [Die Software nach Zeitplan aktualisieren](#die-software-nach-zeitplan-aktualisieren) |
| Den Benutzern die Wahl lassen | [Benutzer Software selbst installieren lassen](#benutzer-software-selbst-installieren-lassen) |

## Die Verteilung einschalten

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

## Ein Paket erstellen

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

Die Befehle für das Feld **Ausführen** stehen unter [Befehle für Linux](#befehle-für-linux) und
[Befehle für Windows](#befehle-für-windows).

## Das Paket an die Computer senden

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
   **Inventarisierung anfordern** (siehe das
   [Agentenhandbuch](agent-guide.md#ein-inventar-von-glpi-aus-anfordern)), oder führen Sie auf dem
   Computer `glpi-agent --force` aus. Unter Windows, in PowerShell als Administrator:
   `& "C:\Program Files\GLPI-Agent\glpi-agent.bat" --force`.

## Das Ergebnis verfolgen

Der Reiter **ausgeführte Aufgaben** der Aufgabe zeigt, wie viele Computer vorbereitet sind,
laufen, erfolgreich waren oder einen Fehler haben. Klicken Sie auf einen Zustand, um die
Computer und die Ausgabe der Befehle zu sehen: Ein fehlgeschlagener Befehl zeigt seinen
Rückgabecode und seine letzten Zeilen.

![Ausgeführte Aufgaben](../images/deploy/08-job-executions.png)

![Ausgeführte Aufgaben unter Windows](../images/deploy/win-07-job-executions.png)

Ein Auftrag mit Fehler wird jede Minute erneut vorbereitet und läuft bei jedem Kontakt des
Agenten erneut, bis er gelingt. Korrigieren Sie das Paket, oder entfernen Sie bei der Aufgabe
den Haken bei **Aktiv**, um ihn zu stoppen.

## Befehle für Linux

| System | Installieren | Entfernen |
|---|---|---|
| Debian, Ubuntu | `DEBIAN_FRONTEND=noninteractive apt-get -y install htop` | `DEBIAN_FRONTEND=noninteractive apt-get -y remove htop` |
| Rocky, RHEL | `dnf -y install htop` | `dnf -y remove htop` |

Ein Befehl kann Debian und Rocky abdecken, wie in den Screenshots:

```sh
if command -v dnf >/dev/null; then dnf -y install htop; else DEBIAN_FRONTEND=noninteractive apt-get -y install htop; fi
```

## Befehle für Windows

Es gibt drei Wege, vom berechenbarsten zum am wenigsten berechenbaren:

| Weg | Geeignet für |
|---|---|
| [Installationsdatei](#installationsdatei) | die wichtige Software |
| [winget](#winget) | den Rest, unter Windows 11 |
| [Chocolatey](#chocolatey) | wenn es bereits im Einsatz ist |

Die folgenden Befehle wurden unter Windows 11 mit GLPI Agent 1.21 erprobt. Eine
Verteilungsaktion führt ihren Befehl als **SYSTEM** aus, ohne jemanden vor dem Bildschirm,
daher muss jedes Installationsprogramm still laufen. Der Befehl startet in einem
Arbeitsordner des Agenten unter `C:\Program Files\GLPI-Agent\var\`, in den die Dateien des
Pakets heruntergeladen werden. GLPI behält nur die letzten 10 Zeilen der Ausgabe jedes
Befehls.

### Installationsdatei

Wählen Sie im Teil **Dateien** des Pakets den Typ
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

### winget

winget ist bei Windows 11 dabei und hat einen großen Katalog, ist aber eine App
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

### Chocolatey

Chocolatey ist für den unbeaufsichtigten Betrieb als SYSTEM gemacht und gibt 0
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

## Eine Software entfernen

Erstellen Sie ein zweites Paket mit dem Befehl zum Entfernen für das System, aus
[Befehle für Linux](#befehle-für-linux) oder
[Befehle für Windows](#befehle-für-windows), und senden Sie es auf dieselbe Weise.

## Die Software nach Zeitplan aktualisieren

Eine Aufgabe kann die Software aktuell halten. Ihr Paket führt einen Update-Befehl aus, etwa
`choco upgrade all` oder den obigen winget-Befehl `upgrade`. Haken Sie bei der Aufgabe
**Erneutes Vorbereiten der Aufgabe nach Ausführung zulassen** an: Nach einem erfolgreichen Lauf
bereitet GLPI den Auftrag erneut vor, sodass er bei jedem Kontakt des Agenten läuft.
**Zeitfenster für Vorbereitung** und **Zeitfenster zur Ausführung** beschränken die Läufe auf
die von Ihnen gewählten Stunden, zum Beispiel nachts. Diese Option wurde für dieses Handbuch
nicht ausgeführt: Probieren Sie sie zuerst auf einem Computer aus.

![Formular der Aufgabe](../images/deploy/win-04-task-recurring.png)

## Benutzer Software selbst installieren lassen

Wählen Sie im Hauptformular des Pakets eine Gruppe unter
**Aktiviere die Verteilung über eine Aufgabe für die folgende Gruppe**. Die Benutzer dieser
Gruppe finden das Paket dann in der vereinfachten Oberfläche von GLPI und installieren es auf
ihrem eigenen Computer.
