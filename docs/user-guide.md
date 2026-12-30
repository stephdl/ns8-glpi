# User guide

**English** · [Français](fr/user-guide.md) · [Español](es/user-guide.md) · [Italiano](it/user-guide.md) · [Deutsch](de/user-guide.md)

This guide is for the people who use GLPI: the users who open tickets, and the administrators
who manage them. Your administrator gives you the address, like `https://glpi.example.org/`.

## Log in

Open the address. Log in with your domain account.
Use your user name, not your email address.

Some accounts exist only in GLPI, like the local `glpi` administrator. They log in on the same
page.

## Your profile

```mermaid
flowchart LR
    U["Domain user"] -- "first login" --> SS["Self-Service<br/>own tickets"]
    A["Member of the<br/>administrators group"] -- "first login" --> SA["Super-Admin<br/>everything"]
    SS -. "changed by an admin<br/>in GLPI" .-> O["Technician or<br/>other profile"]
```

GLPI creates your account at your first login. You get the Self-Service profile: you open
tickets and follow your own. Members of the administrators group chosen by your NS8
administrator get the Super-Admin profile instead, and can change everything.

A GLPI administrator can give you another profile, like Technician, from the GLPI interface.

Your name and email come from the domain, and are updated at each login. Change them in the
domain, not in GLPI.

## Language

GLPI opens in the default language chosen by your administrator. Change it in your preferences,
from the menu with your name at the top right.

## Notifications

GLPI sends you an email when a ticket you follow changes, if your administrator set up email for
the cluster. The sender is the address your administrator chose, like `noreply@glpi.example.org`.

## When you leave

When your account is removed from the domain, you can no longer log in. With the daily
synchronization, GLPI also disables your GLPI account within a day. Your tickets stay. If your
account comes back, GLPI enables it again.

For the use of GLPI itself, tickets, assets and knowledge base, see the
[GLPI documentation](https://glpi-user-documentation.readthedocs.io/).
