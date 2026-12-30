# Guida agli agent

[English](../agent-guide.md) · [Français](../fr/agent-guide.md) · [Español](../es/agent-guide.md) · **Italiano** · [Deutsch](../de/agent-guide.md)

Questa guida è per chi collega i computer a GLPI e vi installa il software. Le impostazioni del
modulo sono descritte nella [guida per l'amministratore](admin-guide.md).

GLPI compila il proprio elenco dei beni a partire da [GLPI Agent](https://github.com/glpi-project/glpi-agent),
installato su ogni computer. L'agent invia da solo a GLPI l'hardware e il software del
computer, circa una volta al giorno. Con la distribuzione dei pacchetti attivata, chiede anche
a GLPI il software da installare o rimuovere.

```mermaid
flowchart LR
    A["GLPI Agent<br/>on a computer"] -- "HTTPS https://host/<br/>OAuth token" --> T["Traefik :443"]
    T --> G["GLPI<br/>native inventory"]
    T --> P["GLPI Inventory plugin<br/>deploy jobs"]
    G --> C[("Computers,<br/>software, devices")]
    G -. "request an inventory<br/>port 62354, optional" .-> A
```

L'agent si collega a GLPI sulla porta 443, tramite la stessa route delle pagine web. GLPI
contatta l'agent solo quando qualcuno fa clic su **Richiedi inventario** in GLPI, vedere
l'ultima sezione.

## 1. Impostazioni in NethServer

Aprire la pagina **Impostazioni** dell'istanza, scheda **Agent**.

- **Inventario**: **Abilitato** permette a GLPI di accettare gli inventari. **Gestito in GLPI**
  lascia invariate le impostazioni di inventario di GLPI. Le istanze installate prima
  dell'esistenza di questa pagina partono in questo stato, quindi un inventario configurato a
  mano continua a funzionare.
- **Autenticazione degli agent**: **Chiavi di registrazione** è il metodo consigliato. Ogni
  chiave è un client OAuth di GLPI, una per cliente o sede, e se ne può rimuovere una senza
  toccare le altre. **Credenziali condivise** assegna a tutti gli agent lo stesso nome utente
  e la stessa password. **Nessuna autenticazione** permette a chiunque raggiunga il nome host
  di inviare computer falsi.
- **Distribuzione dei pacchetti**: installa e attiva il plugin GLPI Inventory. Vedere la
  sezione 5. **Abilitato** non può essere scelto mentre l'inventario è disabilitato o gli agent
  non si autenticano: il motivo compare sotto le opzioni.

Le nuove istanze partono con l'inventario abilitato, le chiavi di registrazione e la
distribuzione disabilitata.

## 2. Registrare un computer

Aprire la pagina **Registrazione** dell'istanza.

1. Con le chiavi di registrazione, fare clic su **Aggiungi chiave di registrazione** e
   assegnarle un nome, per esempio il cliente o la sede. Si aprono i comandi di installazione.
   Con le credenziali condivise o senza autenticazione, fare clic su **Mostra i comandi di
   installazione**.
2. Impostare il **Tag dell'agent**. Il valore predefinito è il nome della chiave. Le regole di
   GLPI possono usarlo per mettere il computer nell'entità giusta.
3. Copiare il comando del sistema operativo ed eseguirlo sul computer:
   - **Windows**: in PowerShell come amministratore.
   - **Linux**: come root, per esempio dopo `sudo -i`.
   - **macOS**: nel Terminale. `sudo` chiede la password dell'amministratore.

Ogni comando è di una sola riga. Scarica lo script di registrazione di questa versione del
modulo, [`scripts/enroll.sh`](../../scripts/enroll.sh) o
[`scripts/enroll.ps1`](../../scripts/enroll.ps1), da GitHub. Lo script installa Perl quando manca,
come su una Rocky Linux minimale, installa GLPI Agent dalle sue release su GitHub, scrive le
sue impostazioni in un file leggibile solo da root e invia un primo inventario. Termina con
`GLPI Agent 1.21 is linked to ...`, oppure con il motivo dell'errore: credenziali rifiutate,
certificato cambiato, inventario disabilitato. Pochi secondi dopo il computer compare nella
pagina **Agent** e in **Inventario > Computer** di GLPI.

Lo script verifica lo SHA-256 del programma di installazione prima di eseguirlo. Per la
versione dell'agent del modulo, i checksum sono scritti nello script stesso e l'output riporta
`verified with this script`. Un'altra versione, indicata con `--version` o `-Version`, usa
l'elenco `glpi-agent-<version>.sha256` pubblicato con la sua release, e l'output riporta
`verified with the list published with the release`. Questa seconda verifica è più debole:
l'elenco proviene dalla stessa fonte del programma di installazione, quindi rileva un download
corrotto, non una release sostituita. Un checksum errato, o nessun checksum trovato, interrompe
lo script prima che l'agent venga installato.

Eseguire di nuovo lo stesso comando per cambiare le impostazioni di un computer, per esempio
dopo la rigenerazione di un segreto: un agent già installato viene solo riconfigurato. Il
computer deve raggiungere `raw.githubusercontent.com` e `github.com`. Su una rete chiusa,
scaricare prima lo script e il programma di installazione dell'agent. Gli script non leggono un
programma di installazione o un elenco locale: verificare a mano il programma di installazione
rispetto a `glpi-agent-<version>.sha256` della sua release, con `sha256sum <file>` su Linux,
`shasum -a 256 <file>` su macOS oppure `Get-FileHash -Algorithm SHA256 <file>` in PowerShell.

I comandi contengono il segreto della chiave. Chiunque lo possieda può inviare computer a GLPI.
Consegnarli solo a chi installa gli agent.

NethServer mostra il segreto una sola volta, quando la chiave viene creata. Copiare i comandi
in quel momento. In seguito, facendo clic sul nome della chiave si può scegliere **Rigenera il
segreto**: fornisce nuovi comandi, e ogni computer installato con il vecchio segreto si ferma
finché non li esegue. Le credenziali condivise dell'autenticazione basic funzionano allo stesso
modo. Un Super-Admin di GLPI può comunque leggere il segreto in **Configurazione > Client
OAuth**.

Per escludere i computer di una chiave, usare **Rimuovi chiave di registrazione** nel suo menu.
Il loro inventario successivo viene rifiutato. I computer già in GLPI restano.

Se l'agent segnala un errore, eseguire `glpi-agent --force --debug` sul computer:

- `403 Inventory is disabled`: l'inventario è disattivato nelle impostazioni.
- `401`: la chiave è stata rimossa, oppure il segreto è errato.
- `certificate verify failed`: il certificato di GLPI è cambiato dopo l'installazione. Eseguire
  di nuovo i comandi, oppure attivare Let's Encrypt nelle impostazioni.

## 3. Gestire in autonomia l'inventario in GLPI

Con **Gestito in GLPI**, NethServer non cambia nulla. Attivare l'inventario in GLPI, in
**Amministrazione > Inventario**, e scegliere l'**Intestazione dell'autorizzazione**. Per
OAuth, creare un client in **Configurazione > Client OAuth** con l'abilitazione **Credenziali
Client** e l'ambito **inventory**.

La pagina **Agent** continua a elencare gli agent. Con l'autenticazione basic impostata in
GLPI, la rigenerazione dalla pagina **Registrazione** sostituisce la password esistente con una
nuova. Con OAuth configurato a mano, usare nei comandi il proprio ID client e il proprio
segreto.

### Nome host e certificato

Gli agent conservano il nome host. Quando GLPI conosce un agent, la pagina **Impostazioni** lo
blocca. **Cambia nome host** chiede una conferma, poi lo sblocca per un vero spostamento. Ogni
computer richiede quindi il nuovo comando di installazione.

Let's Encrypt può essere attivato o disattivato in qualsiasi momento. Gli agent controllano il
certificato come di consueto e si fidano anche dell'impronta del certificato autofirmato del
nodo, fissata all'installazione. Un certificato Let's Encrypt supera il controllo consueto e i
suoi rinnovi non cambiano nulla. Tornando al certificato autofirmato, l'impronta fissata
corrisponde. Quel certificato appartiene al nodo e dura 10 anni. Un ripristino su un altro
nodo, o un nuovo Traefik, ne fornisce uno nuovo: i computer installati senza Let's Encrypt
richiedono allora di nuovo il comando di installazione.

## 4. Aggiornare gli agent

I comandi di installazione forniscono la versione dell'agent del modulo. Quando una nuova
release del modulo la aumenta, l'elenco **Agent** contrassegna gli agent più vecchi come
**Obsoleto** e la pagina Stato li conta. Un agent non si aggiorna mai da solo: il programma di
installazione installa pacchetti locali, al di fuori di qualsiasi repository.

L'elenco ha altre due etichette. **Silenzioso** indica un agent senza contatti da 7 giorni.
**Nessun inventario** indica un agent che ha contattato GLPI ma non ha mai inviato un
inventario completo: GLPI crea l'agent al primo contatto e il computer solo con un inventario,
quindi questo agent non ha un computer in **Inventario > Computer**. Se è un residuo,
eliminarlo in GLPI, in **Amministrazione > Inventario > Agenti**.

Fare clic su **Aggiorna gli agent** nella pagina **Agent**. In presenza di agent obsoleti il
pulsante riporta **Aggiorna 1 agent** o **Aggiorna N agent**. La finestra fornisce due serie di
comandi, una da eseguire a mano e una per la distribuzione di GLPI. Non richiedono alcun
segreto: il computer mantiene chiave, tag e impostazioni.

![Finestra di aggiornamento degli agent](../images/deploy/win-agent-update-modal.png)

### A mano, su un solo computer

Eseguire il comando di **Un computer** come per l'installazione: in PowerShell come
amministratore su Windows, come root su Linux, nel Terminale su macOS. Termina con
`GLPI Agent updated from 1.21 to 1.23`. Su un computer già aggiornato stampa
`GLPI Agent 1.21 is already installed` e si ferma.

Un aggiornamento verifica il programma di installazione nello stesso modo di un'installazione,
prima di eseguirlo. Vedere [Registrare un computer](#2-registrare-un-computer).

### Con la distribuzione di GLPI, su tutti i computer

Richiede la distribuzione dei pacchetti, vedere la sezione successiva.

1. Creare un pacchetto per ogni sistema, per esempio **GLPI Agent update (Windows)**, con
   un'unica azione **Comando**: la riga di comando di **Tutti i computer** per quel sistema e il
   controllo **Il codice di ritorno è** `0`. Un comando Windows fallisce su Linux, quindi non
   mescolare i sistemi in un solo pacchetto.
2. Inviare ogni pacchetto con un'attività ai computer del suo sistema. Un **Gruppo dinamico**
   basato sul nome del sistema operativo mantiene l'elenco corretto man mano che i computer
   arrivano e se ne vanno.

L'agent sostituisce sé stesso, quindi il comando si limita a pianificare l'aggiornamento 30
secondi più tardi: un'operazione pianificata denominata **GLPI Agent update** su Windows,
`systemd-run` su Linux, una shell in background su macOS. L'attività termina subito con
successo, poi l'agent mostra la nuova versione al contatto successivo. Su un computer già
aggiornato, il comando non fa nulla e anche in questo caso l'attività termina con successo.

Su Windows 11, un computer già alla versione del modulo ha eseguito il pacchetto con successo e
ha mantenuto il proprio agent. Per questa guida non è stato provato su Windows un aggiornamento
da una versione precedente.

### Mantenere aggiornati gli agent

Lasciare attiva l'attività, con **Permetti di ripreparare l'attività dopo l'esecuzione**
selezionato. Un computer che era spento riceve l'aggiornamento quando ritorna, e gli altri non
fanno nulla. Quando una nuova release del modulo aumenta la versione dell'agent, il comando
cambia: aprire di nuovo **Aggiorna gli agent** e incollare il nuovo comando in ogni pacchetto.
GLPI rifiuta di modificare un pacchetto mentre un'attività attiva lo usa, con **Modifica
negata**: deselezionare **Attivo** nell'attività, modificare il pacchetto, poi selezionarlo di
nuovo.

Su Debian e Ubuntu il programma di installazione rifiuta di installare una versione più vecchia
sopra una più recente.

## 5. Distribuire un'applicazione

La distribuzione dei pacchetti permette a GLPI di installare, aggiornare o rimuovere software
sui computer. Esegue comandi come root o SYSTEM su ogni agent, quindi concedere i diritti di
distribuzione di GLPI solo a utenti fidati.

### Attivare la distribuzione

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

### Creare un pacchetto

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

Esempi di comandi per Linux:

| Sistema | Installazione | Rimozione |
|---|---|---|
| Debian, Ubuntu | `DEBIAN_FRONTEND=noninteractive apt-get -y install htop` | `DEBIAN_FRONTEND=noninteractive apt-get -y remove htop` |
| Rocky, RHEL | `dnf -y install htop` | `dnf -y remove htop` |

Un solo comando può coprire Debian e Rocky, come nelle schermate:

```sh
if command -v dnf >/dev/null; then dnf -y install htop; else DEBIAN_FRONTEND=noninteractive apt-get -y install htop; fi
```

### Software per Windows

I comandi seguenti sono stati provati su Windows 11 con GLPI Agent 1.21. Un'azione di
distribuzione esegue il proprio comando come **SYSTEM**, senza nessuno davanti allo schermo,
quindi ogni programma di installazione deve funzionare in modalità silenziosa. Il comando parte
in una cartella di lavoro dell'agent, sotto `C:\Program Files\GLPI-Agent\var\`, dove vengono
scaricati i file del pacchetto. GLPI conserva solo le ultime 10 righe dell'output di ogni
comando.

Ci sono tre modi, dal più al meno prevedibile.

**1. Il file di installazione nel pacchetto.** Nella parte **File** del pacchetto, scegliere il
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

**2. winget.** È incluso in Windows 11 e ha un ampio catalogo, ma è un'applicazione di ogni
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

**3. Chocolatey.** È fatto per funzionare senza intervento come SYSTEM, e restituisce 0 quando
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

In sintesi: il file di installazione per il software importante, winget per il resto su Windows
11, e Chocolatey quando è già in uso.

### Rimuovere un software

Creare un secondo pacchetto con il comando di rimozione delle tabelle precedenti e inviarlo
nello stesso modo.

### Inviare il pacchetto ai computer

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
   (vedere l'ultima sezione), oppure eseguire `glpi-agent --force` sul computer. Su Windows, in
   PowerShell come amministratore:
   `& "C:\Program Files\GLPI-Agent\glpi-agent.bat" --force`.

La scheda **Esecuzione compito** dell'attività mostra quanti computer sono preparati, in
esecuzione, riusciti o in errore. Fare clic su uno stato per vedere i computer e l'output dei
comandi: un comando fallito mostra il suo codice di ritorno e le sue ultime righe.

![Esecuzioni del job](../images/deploy/08-job-executions.png)

![Esecuzioni del job su Windows](../images/deploy/win-07-job-executions.png)

Un job in errore viene preparato di nuovo ogni minuto e viene rieseguito a ogni contatto
dell'agent finché non riesce. Correggere il pacchetto, oppure deselezionare **Attivo**
nell'attività, per fermarlo.

### Aggiornare il software in modo pianificato

Un'attività può mantenere aggiornato il software. Il suo pacchetto esegue un comando di
aggiornamento, per esempio `choco upgrade all` o il comando `upgrade` di winget riportato
sopra. Selezionare **Permetti di ripreparare l'attività dopo l'esecuzione** nell'attività: dopo
un'esecuzione riuscita, GLPI prepara di nuovo il job, che viene così eseguito a ogni contatto
dell'agent. **Orario di preparazione dell'attività** e **Orario di esecuzione dell'attività**
limitano le esecuzioni alle ore scelte, per esempio di notte. Questa opzione non è stata
provata per questa guida: provarla prima su un solo computer.

![Scheda di configurazione dell'attività](../images/deploy/win-04-task-recurring.png)

### Permettere agli utenti di installare software da soli

Nella maschera principale del pacchetto, scegliere un gruppo in **Attiva la distribuzione su
richiesta per il seguente gruppo**. Gli utenti di quel gruppo trovano quindi il pacchetto
nell'interfaccia semplificata di GLPI e lo installano sul proprio computer.

## 6. Richiedere un inventario da GLPI

GLPI può chiedere subito un inventario a un agent, con il pulsante **Richiedi inventario** di un
computer, nella parte **Informazioni sull'inventario** della sua pagina. L'agent esegue allora
anche le sue attività di distribuzione in attesa. **Stato dell'agente** mostra se GLPI
raggiunge l'agent.

![Richiesta di inventario](../images/deploy/win-06-request-inventory.png)

I comandi di installazione lo consentono dall'indirizzo impostato nella finestra di
installazione, per impostazione predefinita il nome del server GLPI. L'agent risolve di nuovo
un nome ogni minuto. Dietro un router o in un cloud, GLPI raggiunge il computer dal proprio
indirizzo pubblico: indicare un nome che si risolva in esso, un indirizzo IP o una rete come
10.0.0.0/24. Aprire sul computer la porta 62354/tcp verso quell'indirizzo.
