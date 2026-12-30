# Arquitectura

[English](../architecture.md) · [Français](../fr/architecture.md) · **Español** · [Italiano](../it/architecture.md) · [Deutsch](../de/architecture.md)

Cómo funciona ns8-glpi por dentro. Para el uso diario del módulo, consulte la
[guía del administrador](admin-guide.md).

## Red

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

El núcleo proporciona un puerto TCP. El pod publica con él Apache en el `127.0.0.1` del nodo,
detrás de Traefik. No hay nada más abierto.

El pod usa slirp4netns con `allow_host_loopback`: el loopback del nodo es `10.0.2.2` dentro del
pod. El nombre `accountprovider` apunta a esa dirección, así GLPI llega al proxy LDAP del nodo.
También se llega en `10.0.2.2` a un smarthost en `127.0.0.1` o `localhost` del nodo.

GLPI confía en las cabeceras `X-Forwarded-*`, ya que solo Traefik llega al pod. La cookie de
sesión es siempre segura, porque Traefik fuerza HTTPS.

## Componentes

| Contenedor | Imagen | Función |
| --- | --- | --- |
| `glpi-app` | `docker.io/glpi/glpi` | GLPI, Apache y PHP |
| `mariadb-app` | `docker.io/mariadb`, rama 12.3 | base de datos `glpi`, `utf8mb4` |

### Unidades de systemd

`glpi.service` crea el pod, con el nombre de host de GLPI como nombre de host. Arranca
`mariadb-app.service`, que espera a que la base de datos responda, y después `glpi-app.service`.
El entrypoint de GLPI instala la base de datos en el primer arranque, y actualiza su esquema
cuando cambia la imagen. MariaDB actualiza sus propias tablas con `MARIADB_AUTO_UPGRADE`. Antes
de cada arranque de `glpi-app`, `expand-timezone` escribe la zona horaria del nodo en
`state/php-timezone.ini`. GLPI define entonces la misma zona en su sesión de base de datos.

`glpi-ldap-sync.timer` ejecuta `glpi-ldap-sync.service` cada día, con un retardo aleatorio de
hasta una hora. Este ejecuta `ldap:synchronize_users` en `glpi-app`, solo mientras ese
contenedor está en ejecución. `configure-module` activa o desactiva el temporizador con `ldap_sync`.

### Volúmenes y archivos

| Volumen o archivo | Contiene |
| --- | --- |
| `glpi-data` | configuración de GLPI con `config_db.php` y `glpicrypt.key`, documentos, plugins del marketplace |
| `mysql-data` | datos de MariaDB |
| `state/secrets/mariadb.env`, `state/secrets/glpi.env` | contraseñas de la base de datos, aleatorias en `create-module` |
| `glpi/local_define.php` | proxy de confianza y cabeceras reenviadas |
| `glpi/php-ns8.ini` | cookie de sesión segura |
| `state/php-timezone.ini` | `date.timezone` de PHP, escrito en cada arranque, no está en la copia de seguridad |

## glpi-apply-config

`glpi-apply-config` traslada los ajustes del módulo a GLPI. Se ejecuta al final de
`configure-module`, después de una actualización y con los eventos de smarthost y de dominio de
usuarios. No hace nada mientras `glpi-app` está detenido. Espera hasta 10 minutos a que Apache
responda, ya que el primer arranque instala la base de datos.

Escribe los ajustes en un archivo de entorno privado, nunca en la línea de comandos, y después
ejecuta `glpi/apply-config.php` en `glpi-app`. El script PHP se ejecuta como el usuario de
sistema de GLPI. Cada ejecución converge al mismo estado:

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

Las cuentas locales van antes que LDAP: un fallo de LDAP no debe dejar activas la contraseña
predeterminada `glpi` ni las cuentas de demostración.

### Contraseña de administrador

`configure-module` escribe una contraseña nueva en `secrets/admin_password`. Nunca pasa por el
entorno del módulo. `glpi-apply-config` se la pasa a GLPI, después borra el archivo y define
`ADMIN_PASSWORD_SET` una vez que GLPI lo confirma. Si GLPI todavía no está en ejecución, el
archivo espera a la siguiente ejecución. Una primera configuración sin contraseña se rechaza, así
la contraseña predeterminada `glpi` nunca permanece.

### Directorio LDAP

El directorio se llama `ns8-<domain>`, es el predeterminado y se conecta con las credenciales del
proxy LDAP, sin TLS dentro del nodo.

| | Active Directory | OpenLDAP |
| --- | --- | --- |
| Inicio de sesión | `sAMAccountName` | `uid` |
| Usuarios | personas, sin las cuentas desactivadas | `posixAccount` |
| Campo de sincronización | `objectGUID` | ninguno |
| Grupos | `group`, `member` | `posixGroup` |

Ambos usan el filtro de usuarios del proxy LDAP de NS8. La pertenencia a grupos se lee de las
entradas de grupo. GLPI desactiva los usuarios eliminados del directorio y los vuelve a activar
cuando regresan.

### Regla de administradores

La regla `NS8 administrators group`, con el UUID `ns8-ldap-admin-group`, coincide con el
directorio `ns8-<domain>` y el grupo de GLPI vinculado al DN de `admin_group`. Otorga
Super-Admin en la entidad raíz, de forma recursiva, como perfil predeterminado. El grupo se
resuelve antes de que cambie la regla: un fallo de conexión conserva la regla actual.

### Inventario y despliegue

`INVENTORY`, `INVENTORY_AUTH` y `DEPLOY` contienen los ajustes. Un valor ausente significa no
gestionado, salvo en una instancia que todavía no tiene host, una instalación nueva, que recibe
el inventario activado, las claves de registro y el despliegue desactivado. Por tanto, las
instancias actualizadas, restauradas y clonadas conservan el inventario configurado a mano en
GLPI.

El paso del inventario escribe solo `enabled_inventory`, `auth_required` y, para la
autenticación básica, un usuario y una contraseña generados, mediante
`Config::setConfigurationValues`. No se usa `Conf::saveConf` del propio GLPI: restablece todos
los ajustes de inventario que no recibe.

El archivo del plugin GLPI Inventory está en la imagen del módulo. `glpi-apply-config` lo extrae
en `/var/glpi/marketplace/glpiinventory` con un marcador `.ns8-version`, y solo lo sustituye
cuando ese marcador muestra otra versión. Un plugin sin el marcador se instaló a mano y nunca se
toca. Desactivar el despliegue desactiva el plugin, nunca lo desinstala.

## Copia de seguridad y restauración

Antes de la copia de seguridad, `module-dump-state` vuelca la base de datos `glpi` en
`state/glpi.sql`. `module-cleanup-state` lo borra después. La copia de seguridad contiene el
volcado, los dos archivos de secretos y el volumen `glpi-data`. De `mysql-data` no se hace copia
tal cual.

`state-exclude.conf` excluye de la copia de seguridad cuatro carpetas de `glpi-data`:
`files/_cache`, `files/_sessions`, `files/_tmp` y `logs`. Contienen cachés, sesiones, archivos
temporales y registros que GLPI no necesita para funcionar. El contenedor de GLPI las vuelve a
crear en cada arranque, propiedad de `www-data`, así que la restauración no tiene que hacer nada.
Las demás carpetas de GLPI permanecen en la copia, porque pueden contener datos de usuarios.

El nombre de host distingue una instancia configurada de una nueva. Sin `TRAEFIK_HOST`, la
instancia nunca se ha configurado, así que no hay nada que volcar. Restic solo avisa de que falta
`glpi.sql` y la copia de seguridad termina correctamente.

`module-dump-state` primero elimina cualquier `glpi.sql` que haya dejado una ejecución anterior.
Con un nombre de host, falla cuando `mariadb-app` no está activo. Vuelca en `glpi.sql.tmp` y lo
renombra solo cuando el volcado tiene éxito. El núcleo omite `module-cleanup-state` después de un
fallo, así que el script elimina él mismo el archivo temporal. Un volcado fallido hace fallar la
copia de seguridad antes de que se ejecute Restic: no se crea ninguna instantánea y las
anteriores se conservan.

`restore-module` copia los ajustes y después carga el volcado en un contenedor MariaDB temporal
sin red, mediante el `docker-entrypoint-initdb.d` de la imagen. Después ejecuta
`configure-module` con los ajustes del origen.

Una copia de seguridad sin nombre de host no restaura nada: los pasos se detienen pronto, así la
instancia conserva los valores predeterminados de una instalación nueva y no arranca ningún
servicio. Una copia con un nombre de host pero sin `glpi.sql` detiene la restauración antes de
que arranque MariaDB.

`clone-module` hace lo mismo, para una clonación y para un traslado: ambos son copias idénticas.
La petición viene de `glpi_copy.py`, compartido con la restauración.

`configure-module` acepta sin comprobación el host y el dominio de usuarios ya guardados en los
ajustes de la instancia. Una copia todavía no tiene ruta, mientras que su origen conserva la
suya. Por tanto, pueden existir dos rutas para el mismo host, hasta que el núcleo elimine un
origen sustituido o el administrador renombre una de ellas. Se rechaza un host nuevo usado en
otro sitio, o un dominio nuevo que no está en el clúster. Una copia siempre envía `lets_encrypt`
a false: el DNS puede no apuntar todavía al nodo, y un certificado rechazado haría fallar la
tarea.

## Dominio de usuarios que desaparece y vuelve

El núcleo se niega a vincular un dominio que no está en el clúster, así que `configure-module`
omite la vinculación y registra un aviso. `USER_DOMAIN`, `ADMIN_GROUP` y `LDAP_SYNC` permanecen
en el entorno.

`glpi-domain-changed` gestiona `user-domain-changed` y `service-ldap-changed`. Un dominio interno
que vuelve solo envía el segundo. El script vincula el dominio, espera a que el proxy LDAP le
asigne un puerto y después ejecuta `glpi-apply-config`. Solo vincula cuando hace falta: una
vinculación hace que los proveedores de cuentas vuelvan a enviar `service-ldap-changed`.

## Actualización

`update-module.d/20restart` reinicia el pod con las imágenes nuevas y después ejecuta
`glpi-apply-config`.

## Acciones

| Acción | Qué hace |
| --- | --- |
| `create-module` | contraseñas aleatorias de la base de datos |
| `configure-module` | valida, define la ruta, el entorno y la contraseña, vincula el dominio de usuarios, arranca los servicios y aplica los ajustes |
| `get-configuration` | lee los ajustes, con los dominios de usuarios, el estado del smarthost y el número de agentes, nunca la contraseña |
| `get-enrollment` | URL del servidor, huella del certificado, estado del inventario y del despliegue, claves de registro sin su secreto |
| `regenerate-agent-credentials` | secreto nuevo para una clave de registro, o contraseña nueva para el inicio de sesión compartido, y revoca los tokens emitidos con el valor anterior. Los secretos solo se muestran aquí y al crear la clave, nunca se vuelven a leer. Su nombre queda fuera de `get-*`, `list-*`, `show-*`, `read-*`, los patrones que el rol de lector de NS8 puede ejecutar |
| `add-enrollment-key`, `remove-enrollment-key` | crea o borra un cliente OAuth de GLPI llamado `ns8-<name>`, con el ámbito de inventario. Al eliminarlo se revocan sus tokens |
| `get-health` | contadores para la página Estado: agentes vistos hoy o sin actividad desde hace 7 días, estado del inventario y del despliegue, correos en espera o con error, última ejecución y fallos de las acciones automáticas de GLPI |
| `list-agents` | los agentes que GLPI conoce, con etiqueta, versión, dirección, último contacto y tareas |
| `clone-module`, `restore-module` | copia y restauración |
| `destroy-module` | libera el dominio de usuarios |
