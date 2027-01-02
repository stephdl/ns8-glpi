# Guida per l'amministratore

[English](../admin-guide.md) · [Français](../fr/admin-guide.md) · [Español](../es/admin-guide.md) · **Italiano** · [Deutsch](../de/admin-guide.md)

Questa guida è per l'amministratore NS8 che gestisce il modulo. Chi usa GLPI ha una propria
[guida utente](user-guide.md). Il funzionamento interno del modulo è descritto in
[architettura](architecture.md).

Gli esempi usano l'istanza `glpi1`.

## Installazione

```sh
add-module ghcr.io/stephdl/glpi:latest 1
```

L'output del comando restituisce il nome dell'istanza, per esempio `glpi1`.

Al momento dell'installazione, il volume `glpi-data` può essere collocato su un disco
aggiuntivo. Contiene la configurazione di GLPI, la chiave di cifratura, i documenti e i plugin
del marketplace. Su un nodo possono funzionare più istanze, ciascuna con il proprio nome host.

## Pagine del modulo

**Stato** mostra i servizi, le immagini e i volumi, con un pulsante per aprire GLPI e uno per
riavviare l'applicazione. Le sue schede **Stato di GLPI** sono descritte più avanti.

**Agent** elenca gli agent di GLPI e fornisce i comandi di aggiornamento.

**Registrazione** crea le chiavi di registrazione e fornisce i comandi di installazione.

**Impostazioni** ha una scheda per argomento: **Accesso web** (nome host, Let's Encrypt),
**Generale** (lingua predefinita, mittente delle email), **Amministratore locale** (password
dell'account `glpi`), **Utenti del dominio** (dominio utenti, gruppo degli amministratori,
sincronizzazione giornaliera) e **Agent** (inventario, autenticazione degli agent,
distribuzione dei pacchetti). Un unico pulsante **Salva impostazioni** le salva tutte.

**Informazioni** mostra la versione di GLPI accanto alla versione del modulo.

## Impostazioni

Compilare la pagina Impostazioni, oppure eseguire `configure-module`:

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

Leggere le impostazioni con `api-cli run module/glpi1/get-configuration`. Il comando non
restituisce mai la password: indica solo se è impostata.

### Campi

Tutti i campi sono obbligatori, tranne `admin_password`, `inventory`, `inventory_auth` e
`deploy`.

- `host`: nome host di GLPI, con almeno un punto. Non deve essere usato da un'altra route di
  Traefik. HTTP viene sempre reindirizzato a HTTPS.
- `lets_encrypt`: richiede un certificato Let's Encrypt (true/false). Serve un nome pubblico
  che punti al nodo.
- `language`: lingua predefinita di GLPI: `en_GB`, `en_US`, `fr_FR`, `it_IT`, `es_ES`,
  `de_DE`, `pt_PT`, `pt_BR` o `nl_NL`. Ogni utente può cambiarla nelle proprie preferenze.
- `user_domain`: dominio utenti NS8 per l'accesso LDAP, OpenLDAP o Active Directory. Deve
  esistere nel cluster. Vuoto per usare solo gli account locali.
- `admin_group`: gruppo del dominio utenti i cui membri ricevono il profilo Super-Admin. Vuoto
  per nessuno. Ignorato senza un dominio utenti.
- `ldap_sync`: sincronizza gli utenti del dominio ogni giorno (true/false). Sempre disattivato
  senza un dominio utenti.
- `mail_from`: mittente delle notifiche di GLPI. Vuoto significa `noreply@<host>`.
- `admin_password`: password dell'account locale `glpi`. Almeno 8 caratteri, con una lettera
  minuscola, una lettera maiuscola, una cifra e un simbolo. Obbligatoria alla prima
  configurazione. Ometterla in seguito per mantenere quella attuale.
- `inventory`: inventario di GLPI tramite GLPI Agent: `enabled`, `disabled` o `unmanaged`.
  `unmanaged` lascia invariate le impostazioni di GLPI. Omettere il campo per mantenere il
  valore attuale.
- `inventory_auth`: modalità di autenticazione degli agent: `client_credentials` (chiavi di
  registrazione), `basic_auth` (credenziali condivise) o `none`. Omettere il campo per
  mantenere il valore attuale.
- `deploy`: distribuzione dei pacchetti con il plugin GLPI Inventory: `enabled`, `disabled` o
  `unmanaged`. `enabled` viene rifiutato quando l'inventario è disattivato o gli agent non si
  autenticano. Omettere il campo per mantenere il valore attuale.

Il salvataggio delle impostazioni non riavvia nulla, a meno che il nome host sia cambiato: in
tal caso il pod viene riavviato, affinché il server di posta veda il nuovo nome.

### Cosa scrive il modulo in GLPI

A ogni configurazione, aggiornamento del modulo, modifica dello smarthost e modifica del
dominio utenti, il modulo scrive le proprie impostazioni in GLPI:

- l'URL `https://<host>`, la lingua predefinita e il mittente,
- la password di `glpi`, quando ne è stata indicata una nuova,
- gli account dimostrativi `tech`, `normal` e `post-only`, di nuovo disabilitati,
- le impostazioni di posta dello smarthost del cluster,
- la directory LDAP `ns8-<domain>` e la regola `NS8 administrators group`.

Una modifica a questi elementi fatta dall'interfaccia di GLPI viene sovrascritta. Tutto il
resto rimane sotto il proprio controllo: profili, entità, regole, plugin, modelli di notifica.

L'account interno `glpi-system` viene mantenuto. GLPI lo usa per le azioni automatiche e
nessuno può accedere con esso.

Per scrivere di nuovo le impostazioni a mano:

```sh
runagent -m glpi1 glpi-apply-config
```

## Utenti e gruppi

Gli utenti del dominio accedono con il proprio account di dominio: il `sAMAccountName` su
Active Directory, l'`uid` su OpenLDAP. Gli account Active Directory disabilitati non possono
accedere. GLPI crea l'account al primo accesso con il profilo Self-Service e aggiorna i dati
dell'utente a ogni accesso.

I membri di `admin_group` ricevono il profilo Super-Admin sull'entità radice e sulle sue
entità figlie. La loro sessione si apre con questo profilo. Se il gruppo non esiste più nel
dominio, la regola viene rimossa e i membri accedono come Self-Service.

Con `ldap_sync`, il timer `glpi-ldap-sync.timer` viene eseguito una volta al giorno, a un
orario casuale nella prima ora. Aggiorna i nomi e le email, disabilita gli utenti rimossi dal
dominio e li riabilita se ritornano.

L'account locale `glpi` funziona sempre, anche quando il dominio non è raggiungibile.

### Quando il dominio utenti scompare

Se il dominio utenti non è raggiungibile, la directory LDAP e la regola degli amministratori
vengono lasciate come sono.

Se il dominio utenti viene rimosso dal cluster, la directory LDAP viene disabilitata ma non
eliminata. Gli account locali continuano a funzionare. Le impostazioni conservano il dominio,
il gruppo degli amministratori e la sincronizzazione, e mostrano un avviso. Quando il dominio
ritorna, i suoi utenti possono accedere di nuovo senza dover fare nulla. Lo stesso accade dopo
un ripristino, una clonazione o uno spostamento su un cluster privo di quel dominio.

## Email

GLPI invia le notifiche tramite lo smarthost del cluster. Le notifiche sono attive solo quando
lo smarthost è impostato. Senza di esso, GLPI non invia nulla. Una modifica dello smarthost
raggiunge GLPI subito.

Il nome host del pod è il nome host di GLPI, quindi il comando SMTP EHLO usa il FQDN.

## Inventario con GLPI Agent

GLPI compila il proprio elenco dei beni a partire da GLPI Agent, installato su ogni computer.
La scheda **Agent** delle impostazioni attiva l'inventario, sceglie come si autenticano gli
agent e attiva la distribuzione dei pacchetti. **Gestito in GLPI** lascia invariate le
impostazioni di GLPI: le istanze installate prima dell'esistenza di queste impostazioni partono
da lì. La pagina **Registrazione** crea le chiavi di registrazione e fornisce i comandi di
installazione. La pagina **Agent** elenca gli agent e fornisce i comandi di aggiornamento. I
dettagli sono nella [guida agli agent](agent-guide.md).

La distribuzione dei pacchetti installa il plugin GLPI Inventory fornito con il modulo.
Disattivandola, il plugin viene disattivato ma i suoi pacchetti e le sue attività vengono
mantenuti. Un plugin installato a mano dal marketplace non viene mai sostituito. L'uso è descritto nella
[guida alla distribuzione](deploy-guide.md).

## Stato di GLPI nella pagina Stato

Le schede **Stato di GLPI** della pagina Stato mostrano gli agent visti oggi e quelli
silenziosi da 7 giorni, l'autenticazione degli agent e il plugin di distribuzione, le email in
attesa o fallite, e l'ultima esecuzione delle azioni automatiche di GLPI. Compare un avviso
quando gli agent non si autenticano, quando l'inventario non ha un metodo di autenticazione,
quando l'invio delle email fallisce o quando le azioni automatiche non vengono eseguite da 15
minuti. Il container le esegue ogni minuto: un silenzio più lungo significa che si sono
fermate, e le email e le attività di distribuzione restano in attesa. In tal caso riavviare
l'applicazione.

## Fuso orario

GLPI usa il fuso orario del nodo, per PHP e per il database. Il modulo lo legge a ogni avvio
dell'applicazione. Dopo una modifica del fuso orario del nodo, riavviare l'applicazione dalla
pagina **Stato**.

Un fuso orario impostato in GLPI ha la precedenza: quello globale in **Configurazione >
Generale > Valori predefiniti**, e quello che un utente imposta nelle preferenze. Quando il
modulo non riesce a leggere il fuso orario del nodo, GLPI funziona in UTC e il modulo registra
un avviso nel log.

Le release precedenti eseguivano GLPI in UTC. Con l'aggiornamento, due tipi di orari si
comportano in modo diverso.

Una data con un orario mantiene il suo momento e GLPI la mostra nell'ora locale. Questo vale
per i ticket e per un orario inserito a mano, per esempio un'attività pianificata. L'ora
mostrata cambia: un'attività pianificata alle 14:00 in UTC viene mostrata alle 15:00 a Parigi
in inverno.

Un orario senza data mantiene il suo numero e ora indica l'ora locale. Questo vale per gli
orari dei calendari, le ore di assistenza dei contratti e la finestra di esecuzione delle
azioni automatiche. Un calendario dalle 08:00 alle 20:00 era in UTC e ora è in ora locale. Le
nuove scadenze SLA e le esecuzioni delle azioni automatiche lo seguono. Se questi orari erano
stati spostati per compensare l'UTC, riportarli ai valori originali.

Dopo l'aggiornamento, controllare le attività pianificate, i calendari, le ore dei contratti e
le finestre di esecuzione delle azioni automatiche.

In un fuso con l'ora legale, ogni autunno la pagina **Stato** può segnalare per un massimo di
un'ora, nell'ora ripetuta, che le azioni automatiche si sono fermate.

GLPI converte le date solo quando `use_timezones` è true in `config_db.php`, nel volume
`glpi-data`. È true dopo un'installazione. Se qualcuno l'ha disattivato, PHP e il database non
sono concordi e le nuove date sono errate. Riattivarlo, poi riavviare l'applicazione:

```sh
runagent -m glpi1 podman exec -ti glpi-app php /var/www/glpi/bin/console database:enable_timezones
```

## Backup, ripristino, clonazione e spostamento

Il backup contiene un dump del database, le password del database e il volume `glpi-data`. Le
password devono corrispondere a `config_db.php`, salvato nel volume, quindi vanno insieme. Le
cache, le sessioni, i file temporanei e i log di GLPI non sono nel backup, quindi dopo un
ripristino gli utenti devono accedere di nuovo.

Il backup di un'istanza configurata richiede MariaDB in esecuzione, perché il dump viene creato
a partire da esso. Se MariaDB non è in esecuzione, o il dump fallisce, il backup fallisce con
un messaggio nel log. I backup precedenti restano. Avviare GLPI ed eseguire di nuovo il backup.

Un'istanza mai configurata non ha un database. Se ne può fare il backup e il ripristino, e dopo
il ripristino resta non configurata, con i valori predefiniti di una nuova installazione.

Un ripristino, una clonazione e uno spostamento producono una copia identica: stesso nome host,
impostazioni, dati e password di `glpi`. Se il dominio utenti non è nel cluster, possono
accedere solo gli account locali finché il dominio non ritorna.

Un ripristino sul posto sostituisce l'istanza. La vecchia istanza viene rimossa alla fine del
ripristino e il nome host potrebbe non rispondere per alcuni secondi mentre ciò avviene.

Una clonazione, o un ripristino accanto a un'origine in esecuzione, produce una copia con lo
stesso nome host. A quel nome può rispondere l'una o l'altra istanza, quindi assegnare a una
delle due un nuovo nome host nelle impostazioni. Se GLPI conosce già degli agent, usare prima
**Cambia nome host**.

Let's Encrypt è disattivato dopo un ripristino, una clonazione o uno spostamento, perché il DNS
potrebbe non puntare ancora al nodo. Riattivarlo nelle impostazioni quando il DNS punta al
nodo.

Un'email ancora in coda in GLPI al momento del backup può essere inviata due volte.

Un backup creato con la release 1.1.0 o precedente non può essere ripristinato mentre la sua
origine è installata, neppure sul posto. Il ripristino installa la release che ha creato il
backup, e quella release rifiuta il nome host dell'origine. Quando un ripristino di questo tipo
riesce, mantiene l'impostazione Let's Encrypt del backup.

## Aggiornamento

L'immagine di GLPI aggiorna lo schema del database all'avvio quando la sua versione cambia.
Anche MariaDB aggiorna le proprie tabelle. Dopo un aggiornamento, il modulo scrive di nuovo le
proprie impostazioni in GLPI.

Eseguire il backup dell'istanza prima di un aggiornamento a una nuova versione principale di
GLPI e verificare che i plugin in uso la supportino. Renovate apre le pull request di
aggiornamento delle immagini. Resta sul ramo MariaDB 12.3 e non unisce mai da solo una versione
principale di GLPI.

## Disinstallazione

```sh
remove-module --no-preserve glpi1
```

Il modulo rilascia il dominio utenti. Il core rimuove la route di Traefik.

## Risoluzione dei problemi

Leggere i log del modulo nell'interfaccia NS8, oppure sul nodo:

```sh
journalctl _UID=$(id -u glpi1) -f
```

Mostrare l'ambiente del modulo:

```sh
runagent -m glpi1 env
```

Eseguire la console di GLPI:

```sh
runagent -m glpi1 podman exec -ti glpi-app php /var/www/glpi/bin/console list
```

Eseguire subito la sincronizzazione degli utenti:

```sh
runagent -m glpi1 systemctl --user start glpi-ldap-sync.service
```

Il primo avvio richiede circa un minuto: GLPI installa il proprio database. Le impostazioni
raggiungono GLPI quando risponde, entro 10 minuti.

Gli utenti del dominio non riescono ad accedere: verificare che il dominio sia raggiungibile,
poi eseguire `glpi-apply-config` e leggerne l'output. L'output indica il passo non riuscito.

Nessuna email: controllare lo smarthost nelle impostazioni del cluster, poi eseguire di nuovo
`glpi-apply-config`.
