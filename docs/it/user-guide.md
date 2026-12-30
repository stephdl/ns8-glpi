# Guida utente

[English](../user-guide.md) · [Français](../fr/user-guide.md) · [Español](../es/user-guide.md) · **Italiano** · [Deutsch](../de/user-guide.md)

Questa guida è per chi usa GLPI: gli utenti che aprono i ticket e gli amministratori che li
gestiscono. L'amministratore fornisce l'indirizzo, per esempio `https://glpi.example.org/`.

## Accesso

Aprire l'indirizzo. Accedere con il proprio account di dominio.
Usare il nome utente, non l'indirizzo email.

Alcuni account esistono solo in GLPI, come l'amministratore locale `glpi`. Accedono dalla
stessa pagina.

## Il proprio profilo

```mermaid
flowchart LR
    U["Domain user"] -- "first login" --> SS["Self-Service<br/>own tickets"]
    A["Member of the<br/>administrators group"] -- "first login" --> SA["Super-Admin<br/>everything"]
    SS -. "changed by an admin<br/>in GLPI" .-> O["Technician or<br/>other profile"]
```

GLPI crea l'account al primo accesso. Si riceve il profilo Self-Service: si aprono ticket e si
seguono i propri. I membri del gruppo degli amministratori scelto dall'amministratore NS8
ricevono invece il profilo Super-Admin e possono modificare tutto.

Un amministratore di GLPI può assegnare un altro profilo, per esempio Tecnico, dall'interfaccia
di GLPI.

Il nome e l'email provengono dal dominio e vengono aggiornati a ogni accesso. Modificarli nel
dominio, non in GLPI.

## Lingua

GLPI si apre nella lingua predefinita scelta dall'amministratore. Cambiarla nelle preferenze,
dal menu con il proprio nome in alto a destra.

## Notifiche

GLPI invia un'email quando un ticket seguito cambia, se l'amministratore ha configurato le
email per il cluster. Il mittente è l'indirizzo scelto dall'amministratore, per esempio
`noreply@glpi.example.org`.

## Quando si lascia l'organizzazione

Quando l'account viene rimosso dal dominio, non è più possibile accedere. Con la
sincronizzazione giornaliera, GLPI disabilita anche l'account GLPI entro un giorno. I ticket
restano. Se l'account ritorna, GLPI lo riabilita.

Per l'uso di GLPI, ticket, beni e base di conoscenza, consultare la
[documentazione di GLPI](https://glpi-user-documentation.readthedocs.io/) (in inglese).
