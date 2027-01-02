# Guida alla distribuzione

[English](../deploy-guide.md) · [Français](../fr/deploy-guide.md) · [Español](../es/deploy-guide.md) · **Italiano** · [Deutsch](../de/deploy-guide.md)

Questa guida è per chi installa, aggiorna o rimuove software sui computer con GLPI. I computer devono
prima essere collegati a GLPI, vedere la [guida agli agent](agent-guide.md).

**In breve:** attivare la distribuzione, creare un **pacchetto** che contiene il comando da eseguire, poi
un'**attività** che lo invia ai computer.

> **Solo per utenti fidati.** La distribuzione dei pacchetti esegue comandi come root o SYSTEM su ogni
> agent. Concedere con attenzione i diritti di distribuzione di GLPI.

| Voglio | Andare a |
|---|---|
| Partire da zero | [Attivare la distribuzione](#attivare-la-distribuzione), [Creare un pacchetto](#creare-un-pacchetto), [Inviare il pacchetto ai computer](#inviare-il-pacchetto-ai-computer) |
| Vedere perché un job è fallito | [Seguire il risultato](#seguire-il-risultato) |
| Trovare il comando giusto | [Comandi per Linux](#comandi-per-linux), [Comandi per Windows](#comandi-per-windows) |
| Rimuovere un software | [Rimuovere un software](#rimuovere-un-software) |
| Mantenere aggiornato il software | [Aggiornare il software in modo pianificato](#aggiornare-il-software-in-modo-pianificato) |
| Lasciare la scelta agli utenti | [Permettere agli utenti di installare software da soli](#permettere-agli-utenti-di-installare-software-da-soli) |

## Attivare la distribuzione

1. Nelle **Impostazioni**, impostare **Distribuzione dei pacchetti** su **Abilitato** e
   salvare. Il modulo installa il plugin GLPI Inventory fornito con esso. Non è necessario
   alcun accesso a Internet.
2. Registrare di nuovo i computer con i comandi della pagina **Registrazione**. Con la
   distribuzione attivata, i comandi aggiungono all'agent le attività deploy e collect e lo
   indirizzano a `https://host/plugins/glpiinventory/`. GLPI 12 fornisce le attività di
   distribuzione solo su quell'indirizzo. I computer registrati in precedenza continuano a
   inviare gli inventari, ma non ricevono alcuna attività finché non usano i nuovi comandi.

La colonna **Attività** della pagina **Agent** mostra **Deploy** sui computer che possono
ricevere attività.

## Creare un pacchetto

L'esempio installa `htop` su Debian, Ubuntu e Rocky Linux. Le schermate provengono da una sua
esecuzione reale su un'istanza di prova.

1. In GLPI, aprire **Amministrazione > Inventario GLPI**, poi **Distribuzione > Gestione
   pacchetto**.

   ![Menu di distribuzione di GLPI Inventory](../images/deploy/01-deploy-menu.png)

2. Fare clic su **Aggiungi**, assegnare un nome al pacchetto, poi **Aggiungi**.

   ![Nuovo pacchetto](../images/deploy/02-new-package.png)

3. Aprire la scheda **Azioni del pacchetto**. Ha quattro parti, ciascuna con un **+** per
   aggiungere un elemento:
   - I **Controlli** vengono eseguiti per primi e possono saltare il pacchetto, per esempio
     **Il file esiste**, **La chiave di registro esiste** o **Valore chiave di registro uguale
     a**. Usarli per non fare nulla quando il software è già presente.
   - I **File** vengono inviati al computer prima delle azioni. Caricare qui un file MSI o EXE,
     oppure selezionare un file già presente nella cartella del server GLPI. Solo programmi di
     installazione piccoli: ogni agent li scarica da GLPI.
   - Le **Azioni** vengono eseguite in ordine. Un'azione **Comando** esegue una riga di
     comando. Le altre azioni copiano, spostano, eliminano o creano file e cartelle.
   - Le **Interazioni utente** mostrano un messaggio alla persona davanti al computer, su
     Windows.

4. Fare clic sul **+** di **Azioni**, scegliere il tipo **Comando**, compilare **Etichetta
   azione** ed **exec**. Fare clic sul **+** di **Controllo di esecuzione** e scegliere **Il
   codice di ritorno è** `0`, così un comando fallito compare come errore. Poi **Aggiungi**.

   ![Azione di tipo comando](../images/deploy/03-command-action.png)

   ![Pacchetto pronto](../images/deploy/04-package-ready.png)

I comandi da inserire in **exec** sono in [Comandi per Linux](#comandi-per-linux) e
[Comandi per Windows](#comandi-per-windows).

## Inviare il pacchetto ai computer

1. Aprire **Amministrazione > Inventario GLPI**, poi **Attività > Gestione attività**, e fare
   clic su **Aggiungi**. Assegnare un nome all'attività, **Aggiungi**, poi selezionare
   **Attivo** e **Salva**. Un'attività non attiva non viene mai eseguita.

   ![Attività](../images/deploy/05-task.png)

2. Aprire la scheda **Configurazione del job**. Assegnare un nome al job, impostare **Metodo**
   su **Distribuzione pacchetto**, poi **Aggiungi**.
3. Fare clic su **Obiettivi**, scegliere il tipo **Pacchetto** e il pacchetto, poi **Add Target
   Item** (aggiungi obiettivo).

   ![Obiettivo del job](../images/deploy/06-job-target.png)

4. Fare clic su **Attori**, scegliere **Computer** e un computer, poi **Add Actor Item**
   (aggiungi attore). Ripetere per ogni computer, oppure scegliere invece un gruppo. Un
   **Gruppo statico** è un elenco fisso. Un **Gruppo dinamico** è una ricerca di GLPI, per
   esempio tutti i computer con il tag `acme`, o tutti i computer senza Firefox tra i loro
   software. Fare clic su **Aggiorna**.

   ![Obiettivo e attore del job](../images/deploy/07-job-actor.png)

   Un job può inviare più pacchetti: vengono eseguiti uno dopo l'altro.

   ![Job con più pacchetti](../images/deploy/win-05-job.png)

5. GLPI prepara il job entro un minuto. Ogni agent lo preleva al contatto successivo. Per
   eseguirlo subito, fare clic su **Richiedi inventario** nella pagina del computer in GLPI
   (vedere la
   [guida agli agent](agent-guide.md#richiedere-un-inventario-da-glpi)), oppure eseguire `glpi-agent --force` sul computer. Su Windows, in
   PowerShell come amministratore:
   `& "C:\Program Files\GLPI-Agent\glpi-agent.bat" --force`.

## Seguire il risultato

La scheda **Esecuzione compito** dell'attività mostra quanti computer sono preparati, in
esecuzione, riusciti o in errore. Fare clic su uno stato per vedere i computer e l'output dei
comandi: un comando fallito mostra il suo codice di ritorno e le sue ultime righe.

![Esecuzioni del job](../images/deploy/08-job-executions.png)

![Esecuzioni del job su Windows](../images/deploy/win-07-job-executions.png)

Un job in errore viene preparato di nuovo ogni minuto e viene rieseguito a ogni contatto
dell'agent finché non riesce. Correggere il pacchetto, oppure deselezionare **Attivo**
nell'attività, per fermarlo.

## Comandi per Linux

| Sistema | Installazione | Rimozione |
|---|---|---|
| Debian, Ubuntu | `DEBIAN_FRONTEND=noninteractive apt-get -y install htop` | `DEBIAN_FRONTEND=noninteractive apt-get -y remove htop` |
| Rocky, RHEL | `dnf -y install htop` | `dnf -y remove htop` |

Un solo comando può coprire Debian e Rocky, come nelle schermate:

```sh
if command -v dnf >/dev/null; then dnf -y install htop; else DEBIAN_FRONTEND=noninteractive apt-get -y install htop; fi
```

## Comandi per Windows

Ci sono tre modi, dal più al meno prevedibile:

| Modo | Da usare per |
|---|---|
| [File di installazione](#file-di-installazione) | il software importante |
| [winget](#winget) | il resto, su Windows 11 |
| [Chocolatey](#chocolatey) | quando è già in uso |

I comandi seguenti sono stati provati su Windows 11 con GLPI Agent 1.21. Un'azione di
distribuzione esegue il proprio comando come **SYSTEM**, senza nessuno davanti allo schermo,
quindi ogni programma di installazione deve funzionare in modalità silenziosa. Il comando parte
in una cartella di lavoro dell'agent, sotto `C:\Program Files\GLPI-Agent\var\`, dove vengono
scaricati i file del pacchetto. GLPI conserva solo le ultime 10 righe dell'output di ogni
comando.

### File di installazione

Nella parte **File** del pacchetto, scegliere il
tipo **Upload dal computer** e il file MSI o EXE, fino a 20 MiB. L'agent lo scarica da GLPI,
poi l'azione lo esegue. Non servono né l'accesso a Internet né repository esterni, e la
versione è quella che è stata provata. I file grandi caricano GLPI: i **Server mirror** del
menu di distribuzione permettono ai computer di una sede di scaricarli in locale.

![File di un pacchetto](../images/deploy/win-01-msi-file.png)

L'azione indica solo il nome del file, poiché il comando viene eseguito nella cartella del
file:

![Azione di installazione MSI](../images/deploy/win-02-msi-action.png)

| Programma di installazione | Installazione | Rimozione |
|---|---|---|
| MSI | `msiexec /i "7z2601-x64.msi" /quiet /norestart` | `msiexec /x {23170F69-40C1-2702-2601-000001000000} /quiet /norestart` |
| EXE | l'opzione silenziosa del produttore, spesso `/S`, `/silent` o `/quiet` | il programma di disinstallazione del produttore, con la stessa opzione |

Un MSI più recente dello stesso software sostituisce nella maggior parte dei casi quello
vecchio: 7-Zip 26.01 inviato sopra 7-Zip 25.01 ha lasciato un solo 7-Zip. Il comando di
rimozione richiede il codice prodotto del file MSI. Per leggerlo, inviare un pacchetto con
questo comando, poi aprirne il log in **Esecuzione compito**:

```bat
powershell -NoProfile -Command "Get-CimInstance Win32_Product | Where-Object Name -like '*7-Zip*' | Select-Object Name, IdentifyingNumber"
```

### winget

winget è incluso in Windows 11 e ha un ampio catalogo, ma è un'applicazione di ogni
utente: l'account SYSTEM non trova `winget` nel proprio percorso e un semplice
`winget install` fallisce in un'attività di distribuzione. Richiamarlo con il percorso completo
e aggiungere `--scope machine` affinché il software venga installato per tutti gli utenti:

```bat
powershell -NoProfile -Command "$w = Resolve-Path 'C:\Program Files\WindowsApps\Microsoft.DesktopAppInstaller_*_x64__8wekyb3d8bbwe\winget.exe' | Select-Object -Last 1; & $w install --id Notepad++.Notepad++ -e --silent --scope machine --accept-package-agreements --accept-source-agreements"
```

Aggiungere `--version 8.9.8` per installare una versione specifica. Per rimuovere il software,
lo stesso comando con `uninstall --id Notepad++.Notepad++ -e --silent`. I programmi di
installazione del catalogo provengono dai produttori: alcuni ignorano l'opzione silenziosa,
provarli prima.

![Log di installazione di winget](../images/deploy/win-08-winget-log.png)

Per aggiornare, usare `upgrade` al posto di `install`. Quando non c'è nulla da aggiornare,
winget restituisce `0x8A15002B` e l'attività mostra un errore:

![Aggiornamento di winget senza nulla da aggiornare](../images/deploy/win-09-winget-no-update-error.png)

Un controllo accetta un solo codice di ritorno e due controlli non si sommano: l'agent si ferma
al primo che fallisce. Perciò è il comando stesso a trasformare quel codice in 0:

```bat
powershell -NoProfile -Command "$w = Resolve-Path 'C:\Program Files\WindowsApps\Microsoft.DesktopAppInstaller_*_x64__8wekyb3d8bbwe\winget.exe' | Select-Object -Last 1; & $w upgrade --id Notepad++.Notepad++ -e --silent --scope machine --accept-package-agreements --accept-source-agreements; $c = $LASTEXITCODE; if ($c -eq -1978335189) { exit 0 }; exit $c"
```

![Azione di aggiornamento di winget](../images/deploy/win-03-winget-action.png)

### Chocolatey

Chocolatey è fatto per funzionare senza intervento come SYSTEM, e restituisce 0 quando
non c'è nulla da fare. Va installato prima, con un proprio pacchetto:

```bat
powershell -NoProfile -ExecutionPolicy Bypass -Command "[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor 3072; iex ((New-Object Net.WebClient).DownloadString('https://community.chocolatey.org/install.ps1'))"
```

Poi ogni software richiede un solo comando. Usare il percorso completo, poiché l'agent non
legge un nuovo percorso finché non viene riavviato:

| Operazione | Comando |
|---|---|
| Installare | `C:\ProgramData\chocolatey\bin\choco.exe install putty -y --no-progress` |
| Aggiornare un software | `C:\ProgramData\chocolatey\bin\choco.exe upgrade putty -y --no-progress` |
| Aggiornare tutto ciò che ha installato | `C:\ProgramData\chocolatey\bin\choco.exe upgrade all -y --no-progress` |
| Rimuovere | `C:\ProgramData\chocolatey\bin\choco.exe uninstall putty -y` |

Il repository pubblico di Chocolatey limita i download e i suoi pacchetti sono mantenuti da
volontari: per molti computer, è più sicuro un repository interno o l'edizione a pagamento.

## Rimuovere un software

Creare un secondo pacchetto con il comando di rimozione del sistema, da
[Comandi per Linux](#comandi-per-linux) o
[Comandi per Windows](#comandi-per-windows), e inviarlo nello stesso modo.

## Aggiornare il software in modo pianificato

Un'attività può mantenere aggiornato il software. Il suo pacchetto esegue un comando di
aggiornamento, per esempio `choco upgrade all` o il comando `upgrade` di winget riportato
sopra. Selezionare **Permetti di ripreparare l'attività dopo l'esecuzione** nell'attività: dopo
un'esecuzione riuscita, GLPI prepara di nuovo il job, che viene così eseguito a ogni contatto
dell'agent. **Orario di preparazione dell'attività** e **Orario di esecuzione dell'attività**
limitano le esecuzioni alle ore scelte, per esempio di notte. Questa opzione non è stata
provata per questa guida: provarla prima su un solo computer.

![Scheda di configurazione dell'attività](../images/deploy/win-04-task-recurring.png)

## Permettere agli utenti di installare software da soli

Nella maschera principale del pacchetto, scegliere un gruppo in **Attiva la distribuzione su
richiesta per il seguente gruppo**. Gli utenti di quel gruppo trovano quindi il pacchetto
nell'interfaccia semplificata di GLPI e lo installano sul proprio computer.
