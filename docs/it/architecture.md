# Architettura

[English](../architecture.md) · [Français](../fr/architecture.md) · [Español](../es/architecture.md) · **Italiano** · [Deutsch](../de/architecture.md)

Il funzionamento interno di ns8-glpi. Per l'uso quotidiano del modulo, consultare la
[guida per l'amministratore](admin-guide.md).

## Rete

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

Il core assegna una porta TCP. Con essa il pod pubblica Apache su `127.0.0.1` del nodo, dietro
Traefik. Nient'altro è aperto.

Il pod usa slirp4netns con `allow_host_loopback`: il loopback del nodo è `10.0.2.2` dentro il
pod. Il nome `accountprovider` punta a esso, così GLPI raggiunge il proxy LDAP del nodo. Anche
uno smarthost su `127.0.0.1` o `localhost` del nodo viene raggiunto su `10.0.2.2`.

GLPI si fida degli header `X-Forwarded-*`, poiché solo Traefik raggiunge il pod. Il cookie di
sessione è sempre sicuro, dato che Traefik impone HTTPS.

## Componenti

| Container | Immagine | Ruolo |
| --- | --- | --- |
| `glpi-app` | `docker.io/glpi/glpi` | GLPI, Apache e PHP |
| `mariadb-app` | `docker.io/mariadb`, ramo 12.3 | database `glpi`, `utf8mb4` |

### Unità systemd

`glpi.service` crea il pod, con il nome host di GLPI come nome host. Avvia
`mariadb-app.service`, che attende la risposta del database, poi `glpi-app.service`.
L'entrypoint di GLPI installa il database al primo avvio e ne aggiorna lo schema quando
l'immagine cambia. MariaDB aggiorna le proprie tabelle con `MARIADB_AUTO_UPGRADE`. Prima di
ogni avvio di `glpi-app`, `expand-timezone` scrive il fuso orario del nodo in
`state/php-timezone.ini`. GLPI imposta poi lo stesso fuso sulla propria sessione del database.

`glpi-ldap-sync.timer` esegue `glpi-ldap-sync.service` ogni giorno, con un ritardo casuale
fino a un'ora. Esegue `ldap:synchronize_users` in `glpi-app`, solo mentre quest'ultimo è in
esecuzione. `configure-module` attiva o disattiva il timer con `ldap_sync`.

### Volumi e file

| Volume o file | Contiene |
| --- | --- |
| `glpi-data` | configurazione di GLPI con `config_db.php` e `glpicrypt.key`, documenti, plugin del marketplace |
| `mysql-data` | dati di MariaDB |
| `state/secrets/mariadb.env`, `state/secrets/glpi.env` | password del database, casuali al momento di `create-module` |
| `glpi/local_define.php` | proxy attendibile e header inoltrati |
| `glpi/php-ns8.ini` | cookie di sessione sicuro |
| `state/php-timezone.ini` | `date.timezone` di PHP, scritto a ogni avvio, non incluso nel backup |

## glpi-apply-config

`glpi-apply-config` invia le impostazioni del modulo a GLPI. Viene eseguito alla fine di
`configure-module`, dopo un aggiornamento e sugli eventi dello smarthost e del dominio utenti.
Non fa nulla mentre `glpi-app` è fermo. Attende fino a 10 minuti che Apache risponda, poiché il
primo avvio installa il database.

Scrive le impostazioni in un file di ambiente privato, mai sulla riga di comando, poi esegue
`glpi/apply-config.php` in `glpi-app`. Lo script PHP viene eseguito come utente di sistema di
GLPI. Ogni esecuzione converge allo stesso stato:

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

Gli account locali vengono prima di LDAP: un errore LDAP non deve lasciare aperti la password
`glpi` predefinita o gli account dimostrativi.

### Password dell'amministratore

`configure-module` scrive una nuova password in `secrets/admin_password`. Non passa mai
attraverso l'ambiente del modulo. `glpi-apply-config` la passa a GLPI, poi elimina il file e
imposta `ADMIN_PASSWORD_SET` quando GLPI conferma. Se GLPI non è ancora in esecuzione, il file
attende l'esecuzione successiva. Una prima configurazione senza password viene rifiutata,
quindi la password `glpi` predefinita non resta mai.

### Directory LDAP

La directory si chiama `ns8-<domain>`, è quella predefinita, autenticata con le credenziali del
proxy LDAP, senza TLS all'interno del nodo.

| | Active Directory | OpenLDAP |
| --- | --- | --- |
| Nome di accesso | `sAMAccountName` | `uid` |
| Utenti | persone, account disabilitati esclusi | `posixAccount` |
| Campo di sincronizzazione | `objectGUID` | nessuno |
| Gruppi | `group`, `member` | `posixGroup` |

Entrambi usano il filtro utenti del proxy LDAP di NS8. L'appartenenza ai gruppi viene letta
dalle voci dei gruppi. GLPI disabilita gli utenti rimossi dalla directory e li riabilita quando
ritornano.

### Regola degli amministratori

La regola `NS8 administrators group`, con l'UUID `ns8-ldap-admin-group`, corrisponde alla
directory `ns8-<domain>` e al gruppo GLPI collegato al DN di `admin_group`. Assegna
Super-Admin sull'entità radice, in modo ricorsivo, come profilo predefinito. Il gruppo viene
risolto prima che la regola cambi: un errore di bind mantiene la regola attuale.

### Inventario e distribuzione

`INVENTORY`, `INVENTORY_AUTH` e `DEPLOY` contengono le impostazioni. Un valore mancante
significa non gestito, tranne su un'istanza ancora priva di host, cioè una nuova installazione,
che riceve l'inventario attivato, le chiavi di registrazione e la distribuzione disattivata. Le
istanze aggiornate, ripristinate e clonate mantengono quindi l'inventario configurato a mano in
GLPI.

Il passo dell'inventario scrive solo `enabled_inventory`, `auth_required` e, per
l'autenticazione basic, un nome di accesso e una password generati, tramite
`Config::setConfigurationValues`. La funzione `Conf::saveConf` di GLPI non viene usata:
reimposta ogni impostazione di inventario che non riceve.

L'archivio del plugin GLPI Inventory è nell'immagine del modulo. `glpi-apply-config` lo estrae
in `/var/glpi/marketplace/glpiinventory` con un marcatore `.ns8-version`, e lo sostituisce solo
quando quel marcatore indica un'altra versione. Un plugin senza il marcatore è stato installato
a mano e non viene mai toccato. La disattivazione della distribuzione disattiva il plugin, non
lo disinstalla mai.

## Backup e ripristino

Prima del backup, `module-dump-state` esegue il dump del database `glpi` in `state/glpi.sql`.
`module-cleanup-state` lo elimina dopo. Il backup contiene il dump, entrambi i file dei segreti
e il volume `glpi-data`. `mysql-data` non viene salvato così com'è.

`state-exclude.conf` esclude dal backup quattro cartelle di `glpi-data`: `files/_cache`,
`files/_sessions`, `files/_tmp` e `logs`. Contengono cache, sessioni, file temporanei e log di
cui GLPI non ha bisogno per funzionare. Il container di GLPI le ricrea a ogni avvio, con
proprietario `www-data`, quindi il ripristino non deve fare nulla. Le altre cartelle di GLPI
restano nel backup, perché possono contenere dati degli utenti.

Il nome host distingue un'istanza configurata da una nuova. Senza `TRAEFIK_HOST` l'istanza non
è mai stata configurata, quindi non c'è nulla di cui fare il dump. Restic si limita a
segnalare con un avviso che `glpi.sql` manca e il backup riesce.

`module-dump-state` per prima cosa rimuove l'eventuale `glpi.sql` lasciato da un'esecuzione
precedente. Con un nome host, fallisce quando `mariadb-app` non è attivo. Esegue il dump in
`glpi.sql.tmp` e lo rinomina solo quando il dump riesce. Il core salta `module-cleanup-state`
dopo un errore, quindi lo script rimuove da sé il file temporaneo. Un dump fallito fa fallire
il backup prima dell'esecuzione di Restic: non viene creato alcuno snapshot e quelli
precedenti restano.

`restore-module` ricopia le impostazioni, poi carica il dump in un container MariaDB
temporaneo senza rete, tramite `docker-entrypoint-initdb.d` dell'immagine. Poi esegue
`configure-module` con le impostazioni dell'origine.

Un backup senza nome host non ripristina nulla: i passi si fermano subito, quindi l'istanza
mantiene i valori predefiniti di una nuova installazione e non avvia alcun servizio. Un backup
con un nome host ma senza `glpi.sql` interrompe il ripristino prima dell'avvio di MariaDB.

`clone-module` fa lo stesso, per una clonazione e per uno spostamento: entrambi producono copie
identiche. La richiesta proviene da `glpi_copy.py`, condiviso con il ripristino.

`configure-module` accetta l'host e il dominio utenti già salvati nelle impostazioni
dell'istanza, senza verifiche. Una copia non ha ancora una route, mentre la sua origine
mantiene la propria. Possono quindi esistere due route per lo stesso host, finché il core non
rimuove un'origine sostituita o l'amministratore non rinomina una delle due. Un nuovo host
usato altrove, o un nuovo dominio che non è nel cluster, viene rifiutato. Una copia invia
sempre `lets_encrypt` false: il DNS potrebbe non puntare ancora al nodo e un certificato
rifiutato farebbe fallire il task.

## Dominio utenti che scompare e ritorna

Il core rifiuta di associare un dominio che non è nel cluster, quindi `configure-module` salta
l'associazione e registra un avviso nel log. `USER_DOMAIN`, `ADMIN_GROUP` e `LDAP_SYNC`
restano nell'ambiente.

`glpi-domain-changed` gestisce `user-domain-changed` e `service-ldap-changed`. Un dominio
interno che ritorna invia solo il secondo. Lo script associa il dominio, attende che il proxy
LDAP gli assegni una porta, poi esegue `glpi-apply-config`. Associa solo quando necessario:
un'associazione induce i provider di account a inviare di nuovo `service-ldap-changed`.

## Aggiornamento

`update-module.d/20restart` riavvia il pod sulle nuove immagini, poi esegue
`glpi-apply-config`.

## Azioni

| Azione | Funzione |
| --- | --- |
| `create-module` | password casuali del database |
| `configure-module` | convalida, imposta la route, l'ambiente e la password, associa il dominio utenti, avvia i servizi, applica le impostazioni |
| `get-configuration` | legge le impostazioni, con i domini utenti, lo stato dello smarthost e il numero di agent, mai la password |
| `get-enrollment` | URL del server, impronta del certificato, stato di inventario e distribuzione, chiavi di registrazione senza il loro segreto |
| `regenerate-agent-credentials` | nuovo segreto per una chiave di registrazione, o nuova password per le credenziali condivise, e revoca dei token di quelle precedenti. I segreti vengono mostrati solo qui e alla creazione della chiave, mai riletti. Il nome non rientra in `get-*`, `list-*`, `show-*`, `read-*`, che il ruolo reader di NS8 può eseguire |
| `add-enrollment-key`, `remove-enrollment-key` | creano o eliminano un client OAuth di GLPI denominato `ns8-<name>`, con l'ambito inventory. La rimozione ne revoca i token |
| `get-health` | contatori per la pagina Stato: agent visti oggi o silenziosi da 7 giorni, stato di inventario e distribuzione, email in attesa o fallite, ultima esecuzione ed errori delle azioni automatiche di GLPI |
| `list-agents` | gli agent che GLPI conosce, con tag, versione, indirizzo, ultimo contatto e attività |
| `clone-module`, `restore-module` | copia e ripristino |
| `destroy-module` | rilascia il dominio utenti |
