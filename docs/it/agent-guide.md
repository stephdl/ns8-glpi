# Guida agli agent

[English](../agent-guide.md) · [Français](../fr/agent-guide.md) · [Español](../es/agent-guide.md) · **Italiano** · [Deutsch](../de/agent-guide.md)

Questa guida è per chi collega i computer a GLPI. Per installarvi il software, vedere la
[guida alla distribuzione](deploy-guide.md). Le impostazioni del modulo sono descritte nella
[guida per l'amministratore](admin-guide.md).

**In breve:** aprire la pagina **Registrazione**, aggiungere una chiave, copiare il comando ed eseguirlo
sul computer. Il computer compare poi nella pagina **Agent**.

| Voglio | Andare a |
|---|---|
| Scegliere come si collegano gli agent | [Impostazioni in NethServer](#impostazioni-in-nethserver) |
| Collegare un computer | [Registrare un computer](#registrare-un-computer) |
| Cambiare o rimuovere una chiave | [Gestire le chiavi di registrazione](#gestire-le-chiavi-di-registrazione) |
| Sistemare un agent che segnala un errore | [Risoluzione dei problemi](#risoluzione-dei-problemi) |
| Aggiornare gli agent | [Aggiornare gli agent](#aggiornare-gli-agent) |
| Ottenere subito un inventario | [Richiedere un inventario da GLPI](#richiedere-un-inventario-da-glpi) |
| Cambiare il nome host o il certificato | [Nome host e certificato](#nome-host-e-certificato) |
| Mantenere le proprie impostazioni di inventario di GLPI | [Gestire in autonomia l'inventario in GLPI](#gestire-in-autonomia-linventario-in-glpi) |

## Come funziona

[GLPI Agent](https://github.com/glpi-project/glpi-agent) è installato su ogni computer. Invia da solo a
GLPI l'hardware e il software del computer, circa una volta al giorno. Con la distribuzione dei pacchetti
attivata, chiede anche a GLPI il software da installare o rimuovere.

```mermaid
flowchart LR
    A["GLPI Agent<br/>on a computer"] -- "HTTPS https://host/<br/>OAuth token" --> T["Traefik :443"]
    T --> G["GLPI<br/>native inventory"]
    T --> P["GLPI Inventory plugin<br/>deploy jobs"]
    G --> C[("Computers,<br/>software, devices")]
    G -. "request an inventory<br/>port 62354, optional" .-> A
```

L'agent si collega a GLPI sulla porta 443, tramite la stessa route delle pagine web. GLPI contatta
l'agent solo quando qualcuno fa clic su **Richiedi inventario**, vedere
[Richiedere un inventario da GLPI](#richiedere-un-inventario-da-glpi).

## Impostazioni in NethServer

Aprire la pagina **Impostazioni** dell'istanza, scheda **Agent**. Le nuove istanze partono con
l'inventario abilitato, le chiavi di registrazione e la distribuzione disabilitata.

| Impostazione | Scelta | Effetto |
|---|---|---|
| **Inventario** | **Abilitato** | GLPI accetta gli inventari. |
| | **Gestito in GLPI** | Le impostazioni di inventario di GLPI restano invariate. Le istanze installate prima dell'esistenza di questa pagina partono in questo stato, quindi un inventario configurato a mano continua a funzionare. |
| **Autenticazione degli agent** | **Chiavi di registrazione** | Consigliato. Ogni chiave è un client OAuth di GLPI, una per cliente o sede. Se ne può rimuovere una senza toccare le altre. |
| | **Credenziali condivise** | Tutti gli agent usano lo stesso nome utente e la stessa password. |
| | **Nessuna autenticazione** | Chiunque raggiunga il nome host può inviare computer falsi. |
| **Distribuzione dei pacchetti** | **Abilitato** | Installa e attiva il plugin GLPI Inventory, vedere la [guida alla distribuzione](deploy-guide.md). Non può essere scelto mentre l'inventario è disabilitato o gli agent non si autenticano: il motivo compare sotto le opzioni. |

## Registrare un computer

1. Aprire la pagina **Registrazione** dell'istanza. Con le chiavi di registrazione, fare clic su
   **Aggiungi chiave di registrazione** e assegnarle un nome, per esempio il cliente o la sede. Si aprono
   i comandi di installazione. Con le credenziali condivise o senza autenticazione, fare clic su
   **Mostra i comandi di installazione**.
2. Impostare il **Tag dell'agent**. Il valore predefinito è il nome della chiave. Le regole di GLPI
   possono usarlo per mettere il computer nell'entità giusta.
3. Copiare il comando del sistema operativo ed eseguirlo sul computer:
   - **Windows**: in PowerShell come amministratore.
   - **Linux**: come root, per esempio dopo `sudo -i`.
   - **macOS**: nel Terminale. `sudo` chiede la password dell'amministratore.

Il comando termina con `GLPI Agent 1.21 is linked to ...`, oppure con il motivo dell'errore: credenziali
rifiutate, certificato cambiato, inventario disabilitato. Pochi secondi dopo il computer compare nella
pagina **Agent** e in **Inventario > Computer** di GLPI.

Per cambiare le impostazioni di un computer, eseguire di nuovo il comando. Un agent già installato viene
solo riconfigurato.

> **Mantenere riservati i comandi.** Contengono il segreto della chiave. Chiunque lo possieda può inviare
> computer a GLPI. Consegnarli solo a chi installa gli agent.

<details>
<summary>Che cosa fa il comando</summary>

È di una sola riga. Scarica da GitHub lo script di registrazione di questa versione del modulo,
[`scripts/enroll.sh`](../../scripts/enroll.sh) o [`scripts/enroll.ps1`](../../scripts/enroll.ps1). Poi lo
script:

1. installa Perl quando manca, come su una Rocky Linux minimale,
2. installa GLPI Agent dalle sue release su GitHub,
3. scrive le sue impostazioni in un file leggibile solo da root,
4. invia un primo inventario.

</details>

<details>
<summary>Come viene verificato il programma di installazione</summary>

Lo script verifica lo SHA-256 del programma di installazione prima di eseguirlo. Un checksum errato, o
nessun checksum trovato, interrompe lo script prima che l'agent venga installato.

| Versione dell'agent | Origine del checksum | L'output riporta |
|---|---|---|
| Quella del modulo | lo script stesso | `verified with this script` |
| Un'altra, indicata con `--version` o `-Version` | l'elenco `glpi-agent-<version>.sha256` pubblicato con la sua release | `verified with the list published with the release` |

La seconda verifica è più debole: l'elenco proviene dalla stessa fonte del programma di installazione,
quindi rileva un download corrotto, non una release sostituita.

</details>

<details>
<summary>Rete chiusa, senza accesso a GitHub</summary>

Il computer deve raggiungere `raw.githubusercontent.com` e `github.com`. Su una rete chiusa, scaricare
prima lo script e il programma di installazione dell'agent. Gli script non leggono un programma di
installazione o un elenco locale: verificare a mano il programma di installazione rispetto a
`glpi-agent-<version>.sha256` della sua release:

| Sistema | Comando |
|---|---|
| Linux | `sha256sum <file>` |
| macOS | `shasum -a 256 <file>` |
| Windows, in PowerShell | `Get-FileHash -Algorithm SHA256 <file>` |

</details>

## Gestire le chiavi di registrazione

**Copiare i comandi quando si crea la chiave.** NethServer mostra il segreto una sola volta. Un
Super-Admin di GLPI può comunque leggerlo in **Configurazione > Client OAuth**.

**Segreto perso:** fare clic sul nome della chiave, poi su **Rigenera il segreto**. Fornisce nuovi comandi.
Ogni computer installato con il vecchio segreto si ferma finché non li esegue. Le credenziali condivise
funzionano allo stesso modo.

**Escludere i computer di una chiave:** usare **Rimuovi chiave di registrazione** nel suo menu. Il loro
inventario successivo viene rifiutato. I computer già in GLPI restano.

## Risoluzione dei problemi

Eseguire `glpi-agent --force --debug` sul computer e cercare l'errore:

| Errore | Causa | Soluzione |
|---|---|---|
| `403 Inventory is disabled` | L'inventario è disattivato. | Attivarlo nelle impostazioni. |
| `401` | La chiave è stata rimossa, oppure il segreto è errato. | Eseguire il comando di installazione di una chiave valida. |
| `certificate verify failed` | Il certificato di GLPI è cambiato dopo l'installazione. | Eseguire di nuovo il comando di installazione, oppure attivare Let's Encrypt nelle impostazioni. |

La pagina **Agent** contrassegna anche gli agent che richiedono attenzione:

| Etichetta | Significato |
|---|---|
| **Obsoleto** | L'agent è più vecchio della versione del modulo. Vedere [Aggiornare gli agent](#aggiornare-gli-agent). |
| **Silenzioso** | Nessun contatto da 7 giorni. |
| **Nessun inventario** | L'agent ha contattato GLPI ma non ha mai inviato un inventario completo. GLPI crea il computer solo con un inventario, quindi non è in **Inventario > Computer**. Se è un residuo, eliminare l'agent in GLPI, in **Amministrazione > Inventario > Agenti**. |

## Aggiornare gli agent

Un agent non si aggiorna mai da solo: il programma di installazione installa pacchetti locali, al di
fuori di qualsiasi repository. Quando una nuova release del modulo aumenta la versione dell'agent,
l'elenco **Agent** contrassegna gli agent più vecchi come **Obsoleto** e la pagina Stato li conta.

Fare clic su **Aggiorna gli agent** nella pagina **Agent**. In presenza di agent obsoleti il
pulsante riporta **Aggiorna 1 agent** o **Aggiorna N agent**. La finestra fornisce due serie di
comandi, una da eseguire a mano e una per la distribuzione di GLPI. Non richiedono alcun
segreto: il computer mantiene chiave, tag e impostazioni.

![Finestra di aggiornamento degli agent](../images/deploy/win-agent-update-modal.png)

Su Debian e Ubuntu il programma di installazione rifiuta di installare una versione più vecchia
sopra una più recente.

### A mano, su un solo computer

Eseguire il comando di **Un computer** come per l'installazione: in PowerShell come
amministratore su Windows, come root su Linux, nel Terminale su macOS. Termina con
`GLPI Agent updated from 1.21 to 1.23`. Su un computer già aggiornato stampa
`GLPI Agent 1.21 is already installed` e si ferma.

Il programma di installazione viene verificato come per un'installazione, vedere
[Registrare un computer](#registrare-un-computer).

### Con la distribuzione di GLPI, su tutti i computer

Richiede la distribuzione dei pacchetti, vedere la [guida alla distribuzione](deploy-guide.md).

1. Creare un pacchetto per ogni sistema, per esempio **GLPI Agent update (Windows)**. Un comando Windows
   fallisce su Linux, quindi non mescolare i sistemi in un solo pacchetto.
2. Aggiungervi un'unica azione **Comando**: la riga di comando di **Tutti i computer** per quel sistema e
   il controllo **Il codice di ritorno è** `0`.
3. Inviare ogni pacchetto con un'attività ai computer del suo sistema. Un **Gruppo dinamico** basato sul
   nome del sistema operativo mantiene l'elenco corretto man mano che i computer arrivano e se ne vanno.
4. Per mantenere aggiornati gli agent, lasciare attiva l'attività, con
   **Permetti di ripreparare l'attività dopo l'esecuzione** selezionato. Un computer che era spento riceve
   l'aggiornamento quando ritorna, e gli altri non fanno nulla.

**Quando una nuova release del modulo aumenta la versione dell'agent**, il comando cambia. Aprire di nuovo
**Aggiorna gli agent** e incollare il nuovo comando in ogni pacchetto. GLPI rifiuta di modificare un
pacchetto mentre un'attività attiva lo usa, con **Modifica negata**: deselezionare **Attivo**
nell'attività, modificare il pacchetto, poi selezionarlo di nuovo.

<details>
<summary>Che cosa succede sul computer</summary>

L'agent sostituisce sé stesso, quindi il comando si limita a pianificare l'aggiornamento 30
secondi più tardi: un'operazione pianificata denominata **GLPI Agent update** su Windows,
`systemd-run` su Linux, una shell in background su macOS. L'attività termina subito con
successo, poi l'agent mostra la nuova versione al contatto successivo. Su un computer già
aggiornato, il comando non fa nulla e anche in questo caso l'attività termina con successo.

Su Windows 11, un computer già alla versione del modulo ha eseguito il pacchetto con successo e
ha mantenuto il proprio agent. Per questa guida non è stato provato su Windows un aggiornamento
da una versione precedente.

</details>

## Richiedere un inventario da GLPI

Nella pagina di un computer in GLPI, nella parte **Informazioni sull'inventario**, fare clic su
**Richiedi inventario**. L'agent invia subito il suo inventario ed esegue anche le sue attività di
distribuzione in attesa. **Stato dell'agente** mostra se GLPI raggiunge l'agent.

![Richiesta di inventario](../images/deploy/win-06-request-inventory.png)

GLPI deve raggiungere il computer sulla porta 62354/tcp. Aprire questa porta sul computer verso
l'indirizzo di GLPI. I comandi di installazione consentono la richiesta dall'indirizzo impostato nella
finestra di installazione, per impostazione predefinita il nome del server GLPI. L'agent risolve di nuovo
un nome ogni minuto.

Dietro un router o in un cloud, GLPI raggiunge il computer dal proprio indirizzo pubblico: indicare un
nome che si risolva in esso, un indirizzo IP o una rete come 10.0.0.0/24.

## Nome host e certificato

**Nome host.** Gli agent lo conservano. Quando GLPI conosce un agent, la pagina **Impostazioni** lo blocca.
**Cambia nome host** chiede una conferma, poi lo sblocca per un vero spostamento. Ogni computer richiede
quindi il nuovo comando di installazione.

**Certificato.** Let's Encrypt può essere attivato o disattivato in qualsiasi momento. Un ripristino su un
altro nodo, o un nuovo Traefik, fornisce un nuovo certificato autofirmato: i computer installati senza
Let's Encrypt richiedono allora di nuovo il comando di installazione.

<details>
<summary>Come gli agent controllano il certificato</summary>

Gli agent controllano il certificato come di consueto e si fidano anche dell'impronta del certificato
autofirmato del nodo, fissata all'installazione. Un certificato Let's Encrypt supera il controllo consueto
e i suoi rinnovi non cambiano nulla. Tornando al certificato autofirmato, l'impronta fissata corrisponde.
Quel certificato appartiene al nodo e dura 10 anni.

</details>

## Gestire in autonomia l'inventario in GLPI

Con **Gestito in GLPI**, NethServer non cambia nulla. Eseguire la configurazione in GLPI:

1. Attivare l'inventario in **Amministrazione > Inventario** e scegliere
   l'**Intestazione dell'autorizzazione**.
2. Per OAuth, creare un client in **Configurazione > Client OAuth** con l'abilitazione
   **Credenziali Client** e l'ambito **inventory**. Usare nei comandi di installazione il proprio ID client
   e il proprio segreto.

La pagina **Agent** continua a elencare gli agent. Con l'autenticazione basic impostata in GLPI, la
rigenerazione dalla pagina **Registrazione** sostituisce la password esistente con una nuova.
