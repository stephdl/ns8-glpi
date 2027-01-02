# ns8-glpi

[English](README.md) · [Français](README.fr.md) · **Español** · [Italiano](README.it.md) · [Deutsch](README.de.md)

Gestión de servicios de TI con [GLPI](https://glpi-project.org/) para [NethServer 8](https://github.com/NethServer/ns8-core).
Lleve el inventario de sus activos, abra y siga incidencias, y permita que los usuarios de un
dominio de usuarios de NS8 inicien sesión con su propia cuenta. GLPI envía sus notificaciones a
través del smarthost del clúster.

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

El módulo ejecuta la imagen oficial `glpi/glpi` con una base de datos MariaDB en el mismo pod
rootless. Traefik lo publica en su propio nombre de host.

La cuenta local `glpi` tiene el perfil Super-Admin. Su contraseña se define desde NS8, y la
contraseña predeterminada `glpi` nunca queda activa. Las cuentas de demostración `tech`,
`normal` y `post-only` están desactivadas. Los usuarios de un dominio de usuarios de NS8 también
pueden iniciar sesión. GLPI crea su cuenta en el primer inicio de sesión, con el perfil
Self-Service. De forma opcional, los miembros de un
grupo del dominio reciben Super-Admin.

## Documentación

- [Guía del administrador](docs/es/admin-guide.md): para el administrador de NS8. Instalación,
  ajustes, dominio de usuarios, correo, copia de seguridad y restauración, actualización,
  resolución de problemas.
- [Guía del usuario](docs/es/user-guide.md): para las personas que usan GLPI. Inicio de sesión,
  perfiles, notificaciones.
- [Guía del agente](docs/es/agent-guide.md): para quien vincula los equipos. Claves de registro,
  comandos de instalación para Windows, Linux y macOS, actualización de los agentes.
- [Guía de despliegue](docs/es/deploy-guide.md): para quien instala software en los equipos con GLPI.
- [Arquitectura](docs/es/architecture.md): contenedores, qué escribe el módulo en GLPI, copia de
  seguridad, eventos y acciones.

## Inicio rápido

```sh
add-module ghcr.io/stephdl/glpi:latest 1
```

La salida del comando devuelve el nombre de la instancia, por ejemplo `glpi1`. Después, rellene
la página Configuración, o bien:

```sh
api-cli run module/glpi1/configure-module --data '{"host": "glpi.example.org", "lets_encrypt": false, "language": "en_GB", "user_domain": "", "admin_group": "", "ldap_sync": false, "mail_from": "", "admin_password": "Choose,a-strong1"}'
```

Let's Encrypt necesita que `host` sea un nombre de dominio público válido que apunte al nodo.
Ponga `lets_encrypt` a `true` solo en ese caso, o la solicitud del certificado fallará.

El primer arranque instala la base de datos de GLPI y tarda aproximadamente un minuto. Abra
`https://glpi.example.org/` e inicie sesión como `glpi` con la contraseña que eligió.

## Limitaciones conocidas

- Un solo dominio de usuarios por instancia.
- Los usuarios del dominio reciben Self-Service, o Super-Admin mediante el grupo. Los demás
  perfiles y entidades se configuran a mano en GLPI.
- No hay correo sin el smarthost del clúster. En ese caso, GLPI no envía nada.
- El directorio LDAP `ns8-<domain>` y la regla `NS8 administrators group` se reescriben en cada
  configuración. Un cambio hecho en ellos desde GLPI se pierde.
- Los agentes registrados antes de activar el despliegue de paquetes deben registrarse de nuevo
  para recibir trabajos de despliegue: GLPI 12 solo los entrega en la URL del plugin.
- Los comandos de instalación usan GLPI Agent 1.21. Al RPM de la versión 1.22 le faltan sus
  dependencias de Perl
  ([glpi-agent#1286](https://github.com/glpi-project/glpi-agent/issues/1286)).
- Un clon conserva el nombre de host de su origen, y ambos lo comparten mientras se ejecutan.
  Asigne a uno de ellos un nombre de host nuevo en Configuración.

## Pruebas

Las pruebas de Robot Framework de [tests/](tests/) se ejecutan en un nodo NS8, en uno de dos
escenarios:

- `install` instala la imagen que se está probando en un nodo limpio.
- `update` instala la versión publicada en la forja de stephdl y después la pasa a la imagen que
  se está probando con `update-module`.

Ambos guardan un equipo, una incidencia vinculada a él con un seguimiento y un archivo en el
volumen de datos, y los vuelven a leer. El escenario de actualización los guarda antes de la
actualización. Comprueba que los ajustes, los datos y el archivo se conservan, y que el esquema
de la base de datos corresponde a la nueva versión de GLPI. Falla cuando la versión de la forja
incluye un GLPI más reciente que la imagen que se está probando.

Después, ambos comprueban las reglas de la contraseña, que la contraseña predeterminada `glpi`
ya no permite iniciar sesión, que el administrador inicia sesión y que se acepta una
reconfiguración sin contraseña. La CI ejecuta los dos escenarios.

El conjunto de pruebas de zona horaria comprueba que GLPI sigue la zona del nodo tras un
reinicio, y que una zona definida en GLPI sigue teniendo prioridad. En un nodo en UTC, pone el
nodo en `Asia/Kolkata` y restablece UTC al final. En un nodo en cualquier otra zona no cambia
nada y omite el caso de recurso a UTC.

```sh
./test-module.sh <leader address> ghcr.io/stephdl/glpi:latest [install|update]
```

### Pruebas unitarias

Las pruebas unitarias de [tests/unit/](tests/unit/) no necesitan ningún nodo NS8. Ejecútelas
desde la raíz del repositorio:

```sh
python3 -B -m unittest discover -s tests/unit
node --test 'tests/unit/*.test.mjs'
```

El primer comando prueba los pasos de las acciones en Python con un módulo `agent` simulado. El
segundo prueba el código de la interfaz. La CI ejecuta ambos en cada pull request.

## Traducciones

La interfaz está traducida al inglés, francés, italiano, alemán, español, portugués y euskera,
en `ui/public/i18n/<lang>/translation.json`. Este README y las páginas de `docs/` están
traducidos al francés, español, italiano y alemán, en `README.<lang>.md` y `docs/<lang>/`.
