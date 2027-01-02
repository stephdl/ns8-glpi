# Guía del administrador

[English](../admin-guide.md) · [Français](../fr/admin-guide.md) · **Español** · [Italiano](../it/admin-guide.md) · [Deutsch](../de/admin-guide.md)

Esta guía es para el administrador de NS8 que gestiona el módulo. Las personas que usan GLPI
tienen su propia [guía del usuario](user-guide.md). El funcionamiento interno del módulo se
describe en [arquitectura](architecture.md).

Los ejemplos usan la instancia `glpi1`.

## Instalación

```sh
add-module ghcr.io/stephdl/glpi:latest 1
```

La salida del comando devuelve el nombre de la instancia, por ejemplo `glpi1`.

El volumen `glpi-data` se puede colocar en un disco adicional durante la instalación. Contiene la
configuración de GLPI, la clave de cifrado, los documentos y los plugins del marketplace. En un
mismo nodo se pueden ejecutar varias instancias, cada una con su propio nombre de host.

## Páginas del módulo

**Estado** muestra los servicios, las imágenes y los volúmenes, con un botón para abrir GLPI y
otro para reiniciar la aplicación. Sus tarjetas **Estado de GLPI** se describen más abajo.

**Agentes** lista los agentes de GLPI y proporciona los comandos de actualización.

**Registro** crea las claves de registro y proporciona los comandos de instalación.

**Configuración** tiene una tarjeta por tema: **Acceso web** (nombre de host, Let's Encrypt),
**General** (idioma predeterminado, remitente del correo), **Administrador local** (contraseña de
la cuenta `glpi`), **Usuarios del dominio** (dominio de usuarios, grupo de administradores,
sincronización diaria) y **Agentes** (inventario, autenticación de los agentes, despliegue de
paquetes). Un único botón **Guardar configuración** las guarda todas.

**Acerca de** muestra la versión de GLPI junto a la versión del módulo.

## Ajustes

Rellene la página Configuración, o ejecute `configure-module`:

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

Lea los ajustes con `api-cli run module/glpi1/get-configuration`. Nunca devuelve la contraseña.
Solo indica si hay una definida.

### Campos

Todos los campos son obligatorios, excepto `admin_password`, `inventory`, `inventory_auth` y
`deploy`.

- `host`: nombre de host de GLPI, con al menos un punto. No debe usarlo otra ruta de Traefik.
  HTTP se redirige siempre a HTTPS.
- `lets_encrypt`: solicitar un certificado Let's Encrypt (true/false). Necesita un nombre público
  que apunte al nodo.
- `language`: idioma predeterminado de GLPI: `en_GB`, `en_US`, `fr_FR`, `it_IT`, `es_ES`,
  `de_DE`, `pt_PT`, `pt_BR` o `nl_NL`. Cada usuario puede cambiarlo en sus preferencias.
- `user_domain`: dominio de usuarios de NS8 para el inicio de sesión LDAP, OpenLDAP o Active
  Directory. Debe existir en el clúster. Vacío para usar solo cuentas locales.
- `admin_group`: grupo del dominio de usuarios cuyos miembros reciben el perfil Super-Admin.
  Vacío para ninguno. Se ignora sin un dominio de usuarios.
- `ldap_sync`: sincronizar los usuarios del dominio cada día (true/false). Siempre desactivado
  sin un dominio de usuarios.
- `mail_from`: remitente de las notificaciones de GLPI. Vacío equivale a `noreply@<host>`.
- `admin_password`: contraseña de la cuenta local `glpi`. Al menos 8 caracteres, con una letra
  minúscula, una letra mayúscula, un dígito y un símbolo. Obligatoria en la primera
  configuración. Omítala después para conservar la actual.
- `inventory`: inventario de GLPI desde GLPI Agent: `enabled`, `disabled` o `unmanaged`.
  `unmanaged` deja los ajustes de GLPI como están. Omítalo para conservar el valor actual.
- `inventory_auth`: cómo se autentican los agentes: `client_credentials` (claves de registro),
  `basic_auth` (un inicio de sesión compartido) o `none`. Omítalo para conservar el valor
  actual.
- `deploy`: despliegue de paquetes con el plugin GLPI Inventory: `enabled`, `disabled` o
  `unmanaged`. `enabled` se rechaza cuando el inventario está desactivado o los agentes no se
  autentican. Omítalo para conservar el valor actual.

Guardar los ajustes no reinicia nada, salvo si ha cambiado el nombre de host: en ese caso el pod
se reinicia, para que el servidor de correo vea el nombre nuevo.

### Qué escribe el módulo en GLPI

En cada configuración, actualización del módulo, cambio de smarthost y cambio del dominio de
usuarios, el módulo escribe sus ajustes en GLPI:

- la URL `https://<host>`, el idioma predeterminado y el remitente,
- la contraseña de `glpi`, cuando se ha indicado una nueva,
- las cuentas de demostración `tech`, `normal` y `post-only`, desactivadas de nuevo,
- los ajustes de correo del smarthost del clúster,
- el directorio LDAP `ns8-<domain>` y la regla `NS8 administrators group`.

Un cambio hecho en ellos desde la interfaz de GLPI se sobrescribe. Todo lo demás sigue siendo
suyo: perfiles, entidades, reglas, plugins, plantillas de notificación.

La cuenta interna `glpi-system` se conserva. GLPI la usa para las acciones automáticas, y nadie
puede iniciar sesión con ella.

Para volver a escribir los ajustes a mano:

```sh
runagent -m glpi1 glpi-apply-config
```

## Usuarios y grupos

Los usuarios del dominio inician sesión con su cuenta del dominio: el `sAMAccountName` en Active
Directory, el `uid` en OpenLDAP. Las cuentas de Active Directory desactivadas no pueden iniciar
sesión. GLPI crea la cuenta en el primer inicio de sesión con el perfil Self-Service, y actualiza
los datos del usuario en cada inicio de sesión.

Los miembros de `admin_group` reciben el perfil Super-Admin en la entidad raíz y sus entidades
hijas. Su sesión se abre con él. Si el grupo ya no existe en el dominio, la regla se elimina y
esos usuarios inician sesión como Self-Service.

Con `ldap_sync`, el temporizador `glpi-ldap-sync.timer` se ejecuta una vez al día, a una hora
aleatoria dentro de la primera hora. Actualiza los nombres y las direcciones de correo, desactiva
los usuarios eliminados del dominio y los vuelve a activar si regresan.

La cuenta local `glpi` siempre funciona, incluso cuando el dominio está caído.

### Cuando desaparece el dominio de usuarios

Si no se puede acceder al dominio de usuarios, el directorio LDAP y la regla de administradores
se conservan tal como están.

Si el dominio de usuarios se elimina del clúster, el directorio LDAP se desactiva pero no se
borra. Las cuentas locales siguen funcionando. Configuración conserva el dominio, el grupo de
administradores y la sincronización, y muestra un aviso. Cuando el dominio vuelve, sus usuarios
pueden iniciar sesión de nuevo sin tener que hacer nada. Ocurre lo mismo después de una
restauración, una clonación o un traslado a un clúster sin ese dominio.

## Correo

GLPI envía sus notificaciones a través del smarthost del clúster. Las notificaciones solo están
activadas cuando el smarthost está configurado. Sin él, GLPI no envía nada. Un cambio de
smarthost llega a GLPI de inmediato.

El nombre de host del pod es el nombre de host de GLPI, de modo que el EHLO de SMTP usa el FQDN.

## Inventario con GLPI Agent

GLPI rellena su lista de activos a partir de GLPI Agent, instalado en cada equipo. La tarjeta
**Agentes** de los ajustes activa el inventario, elige cómo se autentican los agentes y activa el
despliegue de paquetes. **Gestionado en GLPI** deja intactos los ajustes de GLPI: las instancias
instaladas antes de estos ajustes empiezan así. La página **Registro** crea las claves de
registro y proporciona los comandos de instalación. La página **Agentes** lista los agentes y
proporciona los comandos de actualización. Los detalles están en la
[guía del agente](agent-guide.md).

El despliegue de paquetes instala el plugin GLPI Inventory incluido con el módulo. Al
desactivarlo, se desactiva el plugin pero se conservan sus paquetes y tareas. Un plugin instalado
a mano desde el marketplace nunca se sustituye. Su uso se explica en la
[guía de despliegue](deploy-guide.md).

## Estado de GLPI en la página Estado

Las tarjetas **Estado de GLPI** de la página Estado muestran los agentes vistos hoy y los que no
dan señales desde hace 7 días, la autenticación de los agentes y el plugin de despliegue, los
correos en espera o con error, y la última ejecución de las acciones automáticas de GLPI. Aparece
un aviso cuando los agentes no se autentican, cuando el inventario no tiene método de
autenticación, cuando fallan los correos o cuando las acciones automáticas no se han ejecutado
durante 15 minutos. El contenedor las ejecuta cada minuto: un silencio más largo significa que se
han detenido, y los correos y los trabajos de despliegue quedan en espera. Reinicie entonces la
aplicación.

## Zona horaria

GLPI usa la zona horaria del nodo, para PHP y para la base de datos. El módulo la lee en cada
arranque de la aplicación. Tras cambiar la zona horaria del nodo, reinicie la aplicación desde la
página **Estado**.

Una zona horaria definida en GLPI tiene prioridad: la global en
**Configuración > General > Valores predeterminados**, y la que un usuario define en sus
preferencias. Cuando el módulo no puede leer la zona horaria del nodo, GLPI funciona en UTC y el
módulo registra un aviso.

Las versiones anteriores ejecutaban GLPI en UTC. Con la actualización, dos tipos de horas se
comportan de forma distinta.

Una fecha con hora conserva su instante, y GLPI la muestra en hora local. Esto se aplica a las
incidencias y a una hora escrita a mano, como la de una tarea planificada. La hora que se muestra
cambia: una tarea planificada a las 14:00 en UTC aparece a las 15:00 en París en invierno.

Una hora sin fecha conserva su número y ahora significa hora local. Esto se aplica a las horas de
los calendarios, a las horas de soporte de los contratos y a la franja de ejecución de las
acciones automáticas. Un calendario de 08:00 a 20:00 estaba en UTC y ahora está en hora local.
Las nuevas fechas de vencimiento de los SLA y las ejecuciones de las acciones automáticas lo
siguen. Si había desplazado estas horas para compensar el UTC, vuelva a ponerlas como estaban.

Después de la actualización, revise las tareas planificadas, los calendarios, las horas de los
contratos y las franjas de ejecución de las acciones automáticas.

En una zona con horario de verano, la página **Estado** puede avisar durante un máximo de una
hora cada otoño, en la hora repetida, de que las acciones automáticas se han detenido.

GLPI convierte las fechas solo cuando `use_timezones` es true en `config_db.php`, en el volumen
`glpi-data`. Es true después de una instalación. Si alguien lo ha desactivado, PHP y la base de
datos no coinciden y las fechas nuevas son erróneas. Vuelva a activarlo y después reinicie la
aplicación:

```sh
runagent -m glpi1 podman exec -ti glpi-app php /var/www/glpi/bin/console database:enable_timezones
```

## Copia de seguridad, restauración, clonación y traslado

La copia de seguridad contiene un volcado de la base de datos, las contraseñas de la base de
datos y el volumen `glpi-data`. Las contraseñas deben coincidir con `config_db.php`, almacenado
en el volumen, por lo que van juntos. Las cachés, las sesiones, los archivos temporales y los
registros de GLPI no están en la copia de seguridad, así que los usuarios vuelven a iniciar
sesión después de una restauración.

La copia de seguridad de una instancia configurada necesita MariaDB en funcionamiento, porque el
volcado se genera a partir de ella. Si MariaDB no está en ejecución, o el volcado falla, la copia
de seguridad falla con un mensaje en el registro. Las copias anteriores se conservan. Arranque
GLPI y vuelva a ejecutar la copia de seguridad.

Una instancia que nunca se ha configurado no tiene base de datos. Se puede incluir en una copia
de seguridad y restaurar, y después de la restauración sigue sin configurar, con los valores
predeterminados de una instalación nueva.

Una restauración, una clonación y un traslado dan una copia idéntica: mismo nombre de host,
ajustes, datos y contraseña de `glpi`. Si el dominio de usuarios no está en el clúster, solo las
cuentas locales pueden iniciar sesión hasta que vuelva.

Una restauración en el mismo lugar sustituye la instancia. La instancia anterior se elimina al
final de la restauración, y el nombre de host puede no responder durante unos segundos mientras
esto ocurre.

Una clonación, o una restauración junto a un origen en ejecución, da una copia con el mismo
nombre de host. Cualquiera de las dos instancias puede responder en ese nombre, así que asigne a
una de ellas un nombre de host nuevo en Configuración. Si GLPI ya conoce agentes, use antes
**Cambiar el nombre de host**.

Let's Encrypt está desactivado después de una restauración, una clonación o un traslado, porque
el DNS puede no apuntar todavía al nodo. Vuelva a activarlo en Configuración cuando el DNS
apunte al nodo.

Un correo que seguía en la cola de GLPI cuando se hizo la copia de seguridad puede enviarse dos
veces.

Una copia de seguridad hecha con la versión 1.1.0 o anterior no se puede restaurar mientras su
origen esté instalado, tampoco en el mismo lugar. La restauración instala la versión que hizo la
copia, y esa versión rechaza el nombre de host del origen. Cuando una restauración de este tipo
funciona, conserva el ajuste de Let's Encrypt de la copia.

## Actualización

La imagen de GLPI actualiza el esquema de la base de datos al arrancar cuando cambia su versión.
MariaDB también actualiza sus propias tablas. Después de una actualización, el módulo vuelve a
escribir sus ajustes en GLPI.

Haga una copia de seguridad de la instancia antes de actualizar a una nueva versión principal de
GLPI, y compruebe que sus plugins la admiten. Renovate abre las pull requests de actualización de
las imágenes. Se mantiene en la rama MariaDB 12.3 y nunca fusiona por sí solo una versión
principal de GLPI.

## Desinstalación

```sh
remove-module --no-preserve glpi1
```

El módulo libera el dominio de usuarios. El núcleo elimina la ruta de Traefik.

## Resolución de problemas

Lea los registros del módulo en la interfaz de NS8, o en el nodo:

```sh
journalctl _UID=$(id -u glpi1) -f
```

Muestre el entorno del módulo:

```sh
runagent -m glpi1 env
```

Ejecute la consola de GLPI:

```sh
runagent -m glpi1 podman exec -ti glpi-app php /var/www/glpi/bin/console list
```

Ejecute ahora la sincronización de usuarios:

```sh
runagent -m glpi1 systemctl --user start glpi-ldap-sync.service
```

El primer arranque tarda aproximadamente un minuto: GLPI instala su base de datos. Los ajustes
llegan a GLPI cuando este responde, en un plazo de 10 minutos.

Los usuarios del dominio no pueden iniciar sesión: compruebe que se puede acceder al dominio,
después ejecute `glpi-apply-config` y lea su salida. Indica el paso que ha fallado.

No llega ningún correo: compruebe el smarthost en los ajustes del clúster y después vuelva a
ejecutar `glpi-apply-config`.
