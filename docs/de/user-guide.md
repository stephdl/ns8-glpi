# Benutzerhandbuch

[English](../user-guide.md) · [Français](../fr/user-guide.md) · [Español](../es/user-guide.md) · [Italiano](../it/user-guide.md) · **Deutsch**

Dieses Handbuch richtet sich an die Personen, die GLPI nutzen: die Benutzer, die Tickets
eröffnen, und die Administratoren, die sie verwalten. Ihr Administrator nennt Ihnen die
Adresse, zum Beispiel `https://glpi.example.org/`.

## Anmeldung

Öffnen Sie die Adresse. Melden Sie sich mit Ihrem Domainkonto an.
Verwenden Sie Ihren Benutzernamen, nicht Ihre E-Mail-Adresse.

Manche Konten existieren nur in GLPI, wie der lokale Administrator `glpi`. Sie melden sich auf
derselben Seite an.

## Ihr Profil

```mermaid
flowchart LR
    U["Domain user"] -- "first login" --> SS["Self-Service<br/>own tickets"]
    A["Member of the<br/>administrators group"] -- "first login" --> SA["Super-Admin<br/>everything"]
    SS -. "changed by an admin<br/>in GLPI" .-> O["Technician or<br/>other profile"]
```

GLPI legt Ihr Konto bei Ihrer ersten Anmeldung an. Sie erhalten das Profil Self-Service: Sie
eröffnen Tickets und verfolgen Ihre eigenen. Die Mitglieder der Administratorgruppe, die Ihr
NS8-Administrator ausgewählt hat, erhalten stattdessen das Profil Super-Admin und können alles
ändern.

Ein GLPI-Administrator kann Ihnen in der GLPI-Oberfläche ein anderes Profil geben, zum
Beispiel Techniker.

Ihr Name und Ihre E-Mail-Adresse stammen aus der Domain und werden bei jeder Anmeldung
aktualisiert. Ändern Sie sie in der Domain, nicht in GLPI.

## Sprache

GLPI öffnet sich in der Standardsprache, die Ihr Administrator gewählt hat. Ändern Sie sie in
Ihren Einstellungen, im Menü mit Ihrem Namen oben rechts.

## Benachrichtigungen

GLPI sendet Ihnen eine E-Mail, wenn sich ein Ticket ändert, das Sie verfolgen, sofern Ihr
Administrator die E-Mail für den Cluster eingerichtet hat. Der Absender ist die Adresse, die
Ihr Administrator gewählt hat, zum Beispiel `noreply@glpi.example.org`.

## Wenn Sie ausscheiden

Wenn Ihr Konto aus der Domain entfernt wird, können Sie sich nicht mehr anmelden. Mit der
täglichen Synchronisierung deaktiviert GLPI innerhalb eines Tages auch Ihr GLPI-Konto. Ihre
Tickets bleiben erhalten. Wenn Ihr Konto zurückkehrt, aktiviert GLPI es wieder.

Zur Nutzung von GLPI selbst, zu Tickets, Assets und Wissensdatenbank, siehe die
[GLPI-Dokumentation](https://glpi-user-documentation.readthedocs.io/).
