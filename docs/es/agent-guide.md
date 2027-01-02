# Guía del agente

[English](../agent-guide.md) · [Français](../fr/agent-guide.md) · **Español** · [Italiano](../it/agent-guide.md) · [Deutsch](../de/agent-guide.md)

Esta guía es para las personas que vinculan los equipos a GLPI. Para instalar software en ellos, véase
la [guía de despliegue](deploy-guide.md). Los ajustes del módulo se describen en la
[guía del administrador](admin-guide.md).

**En resumen:** abra la página **Registro**, añada una clave, copie el comando y ejecútelo en el equipo.
El equipo aparece después en la página **Agentes**.

| Quiero | Ir a |
|---|---|
| Elegir cómo se conectan los agentes | [Ajustes en NethServer](#ajustes-en-nethserver) |
| Vincular un equipo | [Registrar un equipo](#registrar-un-equipo) |
| Cambiar o eliminar una clave | [Gestionar las claves de registro](#gestionar-las-claves-de-registro) |
| Arreglar un agente que indica un error | [Resolución de problemas](#resolución-de-problemas) |
| Actualizar los agentes | [Actualizar los agentes](#actualizar-los-agentes) |
| Obtener un inventario ahora | [Pedir un inventario desde GLPI](#pedir-un-inventario-desde-glpi) |
| Cambiar el nombre de host o el certificado | [Nombre de host y certificado](#nombre-de-host-y-certificado) |
| Conservar mis propios ajustes de inventario de GLPI | [Gestionar usted mismo el inventario en GLPI](#gestionar-usted-mismo-el-inventario-en-glpi) |

## Cómo funciona

[GLPI Agent](https://github.com/glpi-project/glpi-agent) está instalado en cada equipo. Envía por sí
solo el hardware y el software del equipo a GLPI, aproximadamente una vez al día. Con el despliegue de
paquetes activado, además pide a GLPI el software que debe instalar o quitar.

```mermaid
flowchart LR
    A["GLPI Agent<br/>on a computer"] -- "HTTPS https://host/<br/>OAuth token" --> T["Traefik :443"]
    T --> G["GLPI<br/>native inventory"]
    T --> P["GLPI Inventory plugin<br/>deploy jobs"]
    G --> C[("Computers,<br/>software, devices")]
    G -. "request an inventory<br/>port 62354, optional" .-> A
```

El agente se conecta a GLPI por el puerto 443, a través de la misma ruta que las páginas web. GLPI
contacta con el agente solo cuando alguien pulsa **Petición de inventario**, véase
[Pedir un inventario desde GLPI](#pedir-un-inventario-desde-glpi).

## Ajustes en NethServer

Abra la página **Configuración** de la instancia, tarjeta **Agentes**. Las instancias nuevas empiezan
con el inventario activado, las claves de registro y el despliegue desactivado.

| Ajuste | Opción | Efecto |
|---|---|---|
| **Inventario** | **Activado** | GLPI acepta inventarios. |
| | **Gestionado en GLPI** | Los ajustes de inventario de GLPI se quedan como están. Las instancias instaladas antes de que existiera esta página empiezan así, y un inventario configurado a mano sigue funcionando. |
| **Autenticación de los agentes** | **Claves de registro** | Recomendado. Cada clave es un cliente OAuth de GLPI, una por cliente o sede. Puede eliminar una sin afectar a las demás. |
| | **Inicio de sesión compartido** | Todos los agentes usan el mismo usuario y la misma contraseña. |
| | **Sin autenticación** | Cualquiera que llegue al nombre de host puede enviar equipos falsos. |
| **Despliegue de paquetes** | **Activado** | Instala y activa el plugin GLPI Inventory, véase la [guía de despliegue](deploy-guide.md). No se puede elegir mientras el inventario está desactivado o los agentes no se autentican: el motivo aparece debajo de las opciones. |

## Registrar un equipo

1. Abra la página **Registro** de la instancia. Con las claves de registro, pulse
   **Añadir clave de registro** y póngale un nombre, por ejemplo el cliente o la sede. Se abren los
   comandos de instalación. Con un inicio de sesión compartido o sin autenticación, pulse
   **Mostrar los comandos de instalación**.
2. Defina la **Etiqueta del agente**. Por defecto es el nombre de la clave. Las reglas de GLPI pueden
   usarla para colocar el equipo en la entidad correcta.
3. Copie el comando del sistema operativo y ejecútelo en el equipo:
   - **Windows**: en PowerShell como administrador.
   - **Linux**: como root, por ejemplo después de `sudo -i`.
   - **macOS**: en Terminal. `sudo` pide la contraseña del administrador.

El comando termina con `GLPI Agent 1.21 is linked to ...`, o con el motivo del fallo: credenciales
rechazadas, certificado cambiado, inventario desactivado. Unos segundos después, el equipo aparece en la
página **Agentes** y en **Activos > Computadores** de GLPI.

Para cambiar los ajustes de un equipo, vuelva a ejecutar el comando. Un agente ya instalado solo se
reconfigura.

> **Mantenga los comandos en privado.** Contienen el secreto de la clave. Cualquiera que lo tenga puede
> enviar equipos a GLPI. Entréguelos solo a las personas que instalan los agentes.

<details>
<summary>Qué hace el comando</summary>

Ocupa una línea. Descarga de GitHub el script de registro de esta versión del módulo,
[`scripts/enroll.sh`](../../scripts/enroll.sh) o [`scripts/enroll.ps1`](../../scripts/enroll.ps1).
Después, el script:

1. instala Perl cuando falta, como en un Rocky Linux mínimo,
2. instala GLPI Agent desde sus versiones publicadas en GitHub,
3. escribe sus ajustes en un archivo que solo root puede leer,
4. envía un primer inventario.

</details>

<details>
<summary>Cómo se comprueba el instalador</summary>

El script comprueba el SHA-256 del instalador antes de ejecutarlo. Una suma de comprobación errónea, o no
encontrar ninguna, detiene el script antes de instalar el agente.

| Versión del agente | Origen de la suma de comprobación | La salida indica |
|---|---|---|
| La del módulo | el propio script | `verified with this script` |
| Otra, indicada con `--version` o `-Version` | la lista `glpi-agent-<version>.sha256` publicada con esa versión | `verified with the list published with the release` |

La segunda comprobación es más débil: la lista viene del mismo sitio que el instalador, así que detecta
una descarga dañada, no una versión publicada que haya sido sustituida.

</details>

<details>
<summary>Red cerrada, sin acceso a GitHub</summary>

El equipo debe poder acceder a `raw.githubusercontent.com` y `github.com`. En una red cerrada, descargue
antes el script y el instalador del agente. Los scripts no leen un instalador ni una lista locales:
compruebe a mano el instalador con `glpi-agent-<version>.sha256` de su versión:

| Sistema | Comando |
|---|---|
| Linux | `sha256sum <file>` |
| macOS | `shasum -a 256 <file>` |
| Windows, en PowerShell | `Get-FileHash -Algorithm SHA256 <file>` |

</details>

## Gestionar las claves de registro

**Copie los comandos al crear la clave.** NethServer muestra el secreto una sola vez. Un Super-Admin de
GLPI puede seguir leyéndolo en **Configuración > Clientes OAuth**.

**Secreto perdido:** pulse el nombre de la clave y después **Regenerar el secreto**. Genera comandos
nuevos. Todos los equipos instalados con el secreto antiguo dejan de funcionar hasta que los ejecuten.
El inicio de sesión compartido funciona igual.

**Cortar el acceso a los equipos de una clave:** use **Eliminar clave de registro** en su menú. Su
siguiente inventario se rechaza. Los equipos que ya están en GLPI se conservan.

## Resolución de problemas

Ejecute `glpi-agent --force --debug` en el equipo y busque el error:

| Error | Causa | Solución |
|---|---|---|
| `403 Inventory is disabled` | El inventario está desactivado. | Actívelo en los ajustes. |
| `401` | La clave se ha eliminado, o el secreto es erróneo. | Ejecute el comando de instalación de una clave válida. |
| `certificate verify failed` | El certificado de GLPI ha cambiado desde la instalación. | Vuelva a ejecutar el comando de instalación, o active Let's Encrypt en los ajustes. |

La página **Agentes** también marca los agentes que requieren atención:

| Etiqueta | Significado |
|---|---|
| **Obsoleto** | El agente es más antiguo que la versión del módulo. Véase [Actualizar los agentes](#actualizar-los-agentes). |
| **Sin actividad** | Sin contacto desde hace 7 días. |
| **Sin inventario** | El agente contactó con GLPI pero nunca envió un inventario completo. GLPI crea el equipo solo con un inventario, así que no está en **Activos > Computadores**. Si es un resto, borre el agente en GLPI, en **Administración > Inventario > Agentes**. |

## Actualizar los agentes

Un agente nunca se actualiza solo: el instalador instala paquetes locales, fuera de cualquier
repositorio. Cuando una nueva versión del módulo sube la versión del agente, la lista **Agentes** marca
los agentes antiguos como **Obsoleto** y la página Estado los cuenta.

Pulse **Actualizar los agentes** en la página **Agentes**. Con agentes obsoletos, el botón dice
**Actualizar 1 agente** o **Actualizar N agentes**. La ventana proporciona dos grupos de
comandos, uno para ejecutar a mano y otro para el despliegue de GLPI. No necesitan secreto: el
equipo conserva su clave, su etiqueta y sus ajustes.

![Ventana de actualización de los agentes](../images/deploy/win-agent-update-modal.png)

En Debian y Ubuntu, el instalador se niega a instalar una versión anterior sobre una más
reciente.

### A mano, en un equipo

Ejecute el comando de **Un equipo** igual que para la instalación: en PowerShell como
administrador en Windows, como root en Linux, en Terminal en macOS. Termina con
`GLPI Agent updated from 1.21 to 1.23`. En un equipo ya actualizado muestra
`GLPI Agent 1.21 is already installed` y se detiene.

El instalador se comprueba de la misma forma que en una instalación, véase [Registrar un equipo](#registrar-un-equipo).

### Con el despliegue de GLPI, en todos los equipos

Para esto se necesita el despliegue de paquetes, véase la [guía de despliegue](deploy-guide.md).

1. Cree un paquete para cada sistema, por ejemplo **GLPI Agent update (Windows)**. Un comando de
   Windows falla en Linux, así que no mezcle los sistemas en un mismo paquete.
2. Añádale una acción **Comando**: la línea de comandos de
   **Todos los equipos, con el despliegue de GLPI** para ese sistema, y la comprobación
   **El código de retorno es igual a** `0`.
3. Envíe cada paquete con una tarea a los equipos de su sistema. Un **Grupo dinámico** sobre el nombre
   del sistema operativo mantiene la lista correcta a medida que entran y salen equipos.
4. Para mantener los agentes actualizados, deje la tarea activa, con
   **Permit to re-prepare task after run** (permitir volver a preparar la tarea después de ejecutarla)
   marcado. Un equipo que estaba apagado recibe la actualización cuando vuelve, y los demás no hacen
   nada.

**Cuando una nueva versión del módulo sube la versión del agente**, el comando cambia. Vuelva a abrir
**Actualizar los agentes** y pegue el comando nuevo en cada paquete. GLPI se niega a cambiar un paquete
mientras una tarea activa lo usa, con **Modificación Denegada**: desmarque **Activo** en la tarea, cambie
el paquete y vuelva a marcarlo.

<details>
<summary>Qué ocurre en el equipo</summary>

El agente se sustituye a sí mismo, así que el comando solo programa la actualización 30 segundos
más tarde: una tarea programada llamada **GLPI Agent update** en Windows, `systemd-run` en Linux,
un shell en segundo plano en macOS. El trabajo termina con éxito de inmediato, y después el
agente muestra su nueva versión en su siguiente contacto. En un equipo ya actualizado, el comando
no hace nada y el trabajo también termina con éxito.

En Windows 11, un equipo que ya tenía la versión del módulo ejecutó el paquete con éxito y
conservó su agente. Para esta guía no se probó en Windows una actualización desde una versión
anterior.

</details>

## Pedir un inventario desde GLPI

En la página de un equipo en GLPI, en la parte **Información de inventario**, pulse
**Petición de inventario**. El agente envía su inventario de inmediato y ejecuta también sus trabajos de
despliegue pendientes. **Estado del agente** muestra si GLPI llega al agente.

![Petición de inventario](../images/deploy/win-06-request-inventory.png)

GLPI debe llegar al equipo por el puerto 62354/tcp. Abra este puerto en el equipo para la dirección de
GLPI. Los comandos de instalación permiten la petición desde la dirección definida en la ventana de
instalación, que por defecto es el nombre del servidor GLPI. El agente vuelve a resolver un nombre cada
minuto.

Detrás de un router o en una nube, GLPI llega al equipo desde su dirección pública: indique un nombre que
resuelva a ella, una dirección IP o una red como 10.0.0.0/24.

## Nombre de host y certificado

**Nombre de host.** Los agentes lo conservan. Una vez que GLPI conoce un agente, la página
**Configuración** lo bloquea. **Cambiar el nombre de host** pide una confirmación y después lo desbloquea
para un traslado real. En ese caso, cada equipo necesita el nuevo comando de instalación.

**Certificado.** Let's Encrypt se puede activar o desactivar en cualquier momento. Una restauración en
otro nodo, o un Traefik nuevo, da un certificado autofirmado nuevo: los equipos instalados sin Let's
Encrypt necesitan entonces el comando de instalación otra vez.

<details>
<summary>Cómo comprueban los agentes el certificado</summary>

Los agentes comprueban el certificado como de costumbre, y además confían en la huella del certificado
autofirmado del nodo, fijada durante la instalación. Un certificado Let's Encrypt supera la comprobación
habitual, y sus renovaciones no cambian nada. Al volver al certificado autofirmado, la huella fijada
coincide. Ese certificado pertenece al nodo y dura 10 años.

</details>

## Gestionar usted mismo el inventario en GLPI

Con **Gestionado en GLPI**, NethServer no cambia nada. Haga los ajustes en GLPI:

1. Active el inventario en **Administración > Inventario** y elija el **Encabezado de autorización**.
2. Para OAuth, cree un cliente en **Configuración > Clientes OAuth** con la concesión
   **Credenciales del cliente** y el ámbito **inventory**. Use su propio ID de cliente y su secreto en los
   comandos de instalación.

La página **Agentes** sigue listando los agentes. Con la autenticación básica configurada en GLPI, la
regeneración en la página **Registro** sustituye su contraseña por una nueva.
