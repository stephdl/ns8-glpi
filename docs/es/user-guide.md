# Guía del usuario

[English](../user-guide.md) · [Français](../fr/user-guide.md) · **Español** · [Italiano](../it/user-guide.md) · [Deutsch](../de/user-guide.md)

Esta guía es para las personas que usan GLPI: los usuarios que abren incidencias y los
administradores que las gestionan. Su administrador le da la dirección, como
`https://glpi.example.org/`.

## Iniciar sesión

Abra la dirección. Inicie sesión con su cuenta del dominio.
Use su nombre de usuario, no su dirección de correo.

Algunas cuentas solo existen en GLPI, como el administrador local `glpi`. Inician sesión en la
misma página.

## Su perfil

```mermaid
flowchart LR
    U["Domain user"] -- "first login" --> SS["Self-Service<br/>own tickets"]
    A["Member of the<br/>administrators group"] -- "first login" --> SA["Super-Admin<br/>everything"]
    SS -. "changed by an admin<br/>in GLPI" .-> O["Technician or<br/>other profile"]
```

GLPI crea su cuenta en su primer inicio de sesión. Usted recibe el perfil Self-Service: abre
incidencias y sigue las suyas. Los miembros del grupo de administradores elegido por su
administrador de NS8 reciben en su lugar el perfil Super-Admin, y pueden cambiar todo.

Un administrador de GLPI puede asignarle otro perfil, como Técnico, desde la interfaz de GLPI.

Su nombre y su correo vienen del dominio, y se actualizan en cada inicio de sesión. Cámbielos en
el dominio, no en GLPI.

## Idioma

GLPI se abre en el idioma predeterminado elegido por su administrador. Cámbielo en sus
preferencias, desde el menú con su nombre situado arriba a la derecha.

## Notificaciones

GLPI le envía un correo cuando cambia una incidencia que usted sigue, si su administrador ha
configurado el correo del clúster. El remitente es la dirección que eligió su administrador, como
`noreply@glpi.example.org`.

## Cuando usted se va

Cuando su cuenta se elimina del dominio, ya no puede iniciar sesión. Con la sincronización
diaria, GLPI además desactiva su cuenta de GLPI en el plazo de un día. Sus incidencias se
conservan. Si su cuenta vuelve, GLPI la activa de nuevo.

Para el uso del propio GLPI, incidencias, activos y base de conocimiento, consulte la
[documentación de GLPI](https://glpi-user-documentation.readthedocs.io/).
