# ns8-glpi

[English](README.md) · [Français](README.fr.md) · [Español](README.es.md) · **Italiano** · [Deutsch](README.de.md)

Gestione dei servizi IT con [GLPI](https://glpi-project.org/) per [NethServer 8](https://github.com/NethServer/ns8-core).
Permette di censire i beni informatici, aprire e seguire i ticket e far accedere gli utenti di
un dominio utenti NS8 con il proprio account. GLPI invia le notifiche tramite lo smarthost del
cluster.

```mermaid
flowchart LR
    B[Browser]
    subgraph NS8["NS8 node"]
        T["Traefik :443<br/>HTTP redirected to HTTPS"] --> G
        subgraph Pod["rootless pod glpi"]
            G["glpi-app<br/>Apache, PHP"]
            M[("mariadb-app<br/>database")]
            G --- M
        end
        G --- V[("glpi-data<br/>config, documents, plugins")]
        G -- "LDAP login" --> L["NS8 user domain<br/>OpenLDAP or AD"]
        G -- "notifications" --> S["cluster smarthost"]
    end
    B -- "https://host/" --> T
```

Il modulo esegue l'immagine ufficiale `glpi/glpi` con un database MariaDB nello stesso pod
rootless. Traefik la pubblica sul proprio nome host.

L'account locale `glpi` ha il profilo Super-Admin. La sua password si imposta da NS8 e la
password `glpi` predefinita non resta mai attiva. Gli account dimostrativi `tech`, `normal` e
`post-only` sono disabilitati. Possono accedere anche gli utenti di un dominio utenti NS8. GLPI
crea il loro account al primo accesso, con il profilo Self-Service. I membri di un gruppo del
dominio facoltativo ricevono Super-Admin.

## Documentazione

- [Guida per l'amministratore](docs/it/admin-guide.md): per l'amministratore NS8. Installazione,
  impostazioni, dominio utenti, email, backup e ripristino, aggiornamento, risoluzione dei
  problemi.
- [Guida utente](docs/it/user-guide.md): per chi usa GLPI. Accesso, profili, notifiche.
- [Guida agli agent](docs/it/agent-guide.md): per chi collega i computer. Chiavi di registrazione,
  comandi di installazione per Windows, Linux e macOS, aggiornamento degli agent.
- [Guida alla distribuzione](docs/it/deploy-guide.md): per chi installa software sui computer con
  GLPI.
- [Architettura](docs/it/architecture.md): container, ciò che il modulo scrive in GLPI, backup,
  eventi e azioni.

## Avvio rapido

```sh
add-module ghcr.io/stephdl/glpi:latest 1
```

L'output del comando restituisce il nome dell'istanza, per esempio `glpi1`. Compilare poi la
pagina Impostazioni, oppure:

```sh
api-cli run module/glpi1/configure-module --data '{"host": "glpi.example.org", "lets_encrypt": false, "language": "en_GB", "user_domain": "", "admin_group": "", "ldap_sync": false, "mail_from": "", "admin_password": "Choose,a-strong1"}'
```

Let's Encrypt richiede per `host` un nome di dominio pubblico valido, che punti al nodo.
Impostare `lets_encrypt` a `true` solo in questo caso, altrimenti la richiesta del certificato
fallisce.

Il primo avvio installa il database di GLPI e richiede circa un minuto. Aprire
`https://glpi.example.org/` e accedere come `glpi` con la password scelta.

## Limiti noti

- Un solo dominio utenti per istanza.
- Gli utenti del dominio ricevono Self-Service, oppure Super-Admin tramite il gruppo. Gli altri
  profili e le entità si impostano a mano in GLPI.
- Nessuna email senza lo smarthost del cluster. In tal caso GLPI non invia nulla.
- La directory LDAP `ns8-<domain>` e la regola `NS8 administrators group` vengono riscritte a
  ogni configurazione. Una modifica fatta a queste in GLPI va persa.
- Gli agent registrati prima dell'attivazione della distribuzione dei pacchetti devono essere
  registrati di nuovo per ricevere le attività di distribuzione: GLPI 12 le fornisce solo
  sull'URL del plugin.
- I comandi di installazione usano GLPI Agent 1.21. Al pacchetto RPM della versione 1.22
  mancano le sue dipendenze Perl
  ([glpi-agent#1286](https://github.com/glpi-project/glpi-agent/issues/1286)).
- Un clone mantiene il nome host della sua origine, ed entrambi lo condividono mentre sono in
  esecuzione. Assegnare a uno dei due un nuovo nome host nelle impostazioni.

## Test

I test Robot Framework in [tests/](tests/) vengono eseguiti su un nodo NS8, in uno di due
scenari:

- `install` installa l'immagine in prova su un nodo pulito.
- `update` installa la release della forge stephdl, poi la porta all'immagine in prova con
  `update-module`.

Entrambi salvano un computer, un ticket collegato a esso con un followup e un file nel volume
dei dati, e li rileggono. Lo scenario di aggiornamento li salva prima dell'aggiornamento.
Verifica che le impostazioni, i dati e il file sopravvivano e che lo schema del database
corrisponda alla nuova release di GLPI. Fallisce quando la release della forge contiene un GLPI
più recente di quello dell'immagine in prova.

Poi entrambi verificano le regole della password, che la password `glpi` predefinita non
permetta più l'accesso, che l'amministratore acceda e che una riconfigurazione senza password
sia accettata. La CI esegue entrambi gli scenari.

La suite del fuso orario verifica che GLPI segua il fuso del nodo dopo un riavvio e che un fuso
impostato in GLPI continui ad avere la precedenza. Su un nodo in UTC imposta il nodo su
`Asia/Kolkata` e alla fine ripristina UTC. Su un nodo con qualsiasi altro fuso non cambia nulla
e salta il caso del ripiego su UTC.

```sh
./test-module.sh <leader address> ghcr.io/stephdl/glpi:latest [install|update]
```

### Test unitari

I test unitari in [tests/unit/](tests/unit/) non richiedono alcun nodo NS8. Eseguirli dalla
radice del repository:

```sh
python3 -B -m unittest discover -s tests/unit
node --test 'tests/unit/*.test.mjs'
```

Il primo comando verifica i passi delle azioni Python con un modulo `agent` fittizio. Il
secondo verifica il codice dell'interfaccia. La CI li esegue entrambi a ogni pull request.

## Traduzioni

L'interfaccia è tradotta in inglese, francese, italiano, tedesco, spagnolo, portoghese e basco,
in `ui/public/i18n/<lang>/translation.json`. Questo README e le pagine di `docs/` sono tradotti
in francese, spagnolo, italiano e tedesco, in `README.<lang>.md` e `docs/<lang>/`.
