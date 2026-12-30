# Guía del agente

[English](../agent-guide.md) · [Français](../fr/agent-guide.md) · **Español** · [Italiano](../it/agent-guide.md) · [Deutsch](../de/agent-guide.md)

Esta guía es para las personas que vinculan los equipos a GLPI e instalan software en ellos. Los
ajustes del módulo se describen en la [guía del administrador](admin-guide.md).

GLPI rellena su lista de activos a partir de
[GLPI Agent](https://github.com/glpi-project/glpi-agent), instalado en cada equipo. El agente
envía por sí solo el hardware y el software del equipo a GLPI, aproximadamente una vez al día.
Con el despliegue de paquetes activado, además pide a GLPI el software que debe instalar o
quitar.

```mermaid
flowchart LR
    A["GLPI Agent<br/>on a computer"] -- "HTTPS https://host/<br/>OAuth token" --> T["Traefik :443"]
    T --> G["GLPI<br/>native inventory"]
    T --> P["GLPI Inventory plugin<br/>deploy jobs"]
    G --> C[("Computers,<br/>software, devices")]
    G -. "request an inventory<br/>port 62354, optional" .-> A
```

El agente se conecta a GLPI por el puerto 443, a través de la misma ruta que las páginas web.
GLPI contacta con el agente solo cuando alguien pulsa **Petición de inventario** en GLPI, véase
la última sección.

## 1. Ajustes en NethServer

Abra la página **Configuración** de la instancia, tarjeta **Agentes**.

- **Inventario**: **Activado** permite que GLPI acepte inventarios. **Gestionado en GLPI** deja
  como están los ajustes de inventario de GLPI. Las instancias instaladas antes de que existiera
  esta página empiezan en ese estado, así un inventario configurado a mano sigue funcionando.
- **Autenticación de los agentes**: **Claves de registro** es el método recomendado. Cada clave
  es un cliente OAuth de GLPI, una por cliente o sede, y puede eliminar una sin afectar a las
  demás. **Inicio de sesión compartido** da a todos los agentes el mismo usuario y contraseña.
  **Sin autenticación** permite que cualquiera que llegue al nombre de host envíe equipos falsos.
- **Despliegue de paquetes**: instala y activa el plugin GLPI Inventory. Véase la sección 5.
  No se puede elegir **Activado** mientras el inventario está desactivado o los agentes no se
  autentican: el motivo aparece debajo de las opciones.

Las instancias nuevas empiezan con el inventario activado, las claves de registro y el despliegue
desactivado.

## 2. Registrar un equipo

Abra la página **Registro** de la instancia.

1. Con las claves de registro, pulse **Añadir clave de registro** y póngale un nombre, por
   ejemplo el cliente o la sede. Se abren los comandos de instalación. Con un inicio de sesión
   compartido o sin autenticación, pulse **Mostrar los comandos de instalación**.
2. Defina la **Etiqueta del agente**. Por defecto es el nombre de la clave. Las reglas de GLPI
   pueden usarla para colocar el equipo en la entidad correcta.
3. Copie el comando del sistema operativo y ejecútelo en el equipo:
   - **Windows**: en PowerShell como administrador.
   - **Linux**: como root, por ejemplo después de `sudo -i`.
   - **macOS**: en Terminal. `sudo` pide la contraseña del administrador.

Cada comando ocupa una línea. Descarga de GitHub el script de registro de esta versión del
módulo, [`scripts/enroll.sh`](../../scripts/enroll.sh) o
[`scripts/enroll.ps1`](../../scripts/enroll.ps1). El script instala Perl cuando falta, como en un
Rocky Linux mínimo, instala GLPI Agent desde sus versiones publicadas en GitHub, escribe sus
ajustes en un archivo que solo root puede leer y envía un primer inventario. Termina con
`GLPI Agent 1.21 is linked to ...`, o con el motivo del fallo: credenciales rechazadas,
certificado cambiado, inventario desactivado. Unos segundos después, el equipo aparece en la
página **Agentes** y en **Activos > Computadores** de GLPI.

El script comprueba el SHA-256 del instalador antes de ejecutarlo. Para la versión del agente del
módulo, las sumas de comprobación están escritas en el propio script, y la salida indica
`verified with this script`. Otra versión, indicada con `--version` o `-Version`, usa la lista
`glpi-agent-<version>.sha256` publicada con esa versión, y la salida indica
`verified with the list published with the release`. Esta segunda comprobación es más débil: la
lista viene del mismo sitio que el instalador, así que detecta una descarga dañada, no una
versión publicada que haya sido sustituida. Una suma de comprobación errónea, o no encontrar
ninguna, detiene el script antes de instalar el agente.

Vuelva a ejecutar el mismo comando para cambiar los ajustes de un equipo, por ejemplo después de
regenerar el secreto: un agente ya instalado solo se reconfigura. El equipo debe poder acceder a
`raw.githubusercontent.com` y `github.com`. En una red cerrada, descargue antes el script y el
instalador del agente. Los scripts no leen un instalador ni una lista locales: compruebe a mano
el instalador con `glpi-agent-<version>.sha256` de su versión, con `sha256sum <file>` en Linux,
`shasum -a 256 <file>` en macOS o `Get-FileHash -Algorithm SHA256 <file>` en PowerShell.

Los comandos contienen el secreto de la clave. Cualquiera que lo tenga puede enviar equipos a
GLPI. Entréguelos solo a las personas que instalan los agentes.

NethServer muestra el secreto una sola vez, cuando se crea la clave. Copie los comandos en ese
momento. Más tarde, al pulsar el nombre de la clave se ofrece **Regenerar el secreto**: genera
comandos nuevos, y todos los equipos instalados con el secreto antiguo dejan de funcionar hasta
que los ejecuten. El inicio de sesión compartido de la autenticación básica funciona igual. Un
Super-Admin de GLPI puede seguir leyendo el secreto en **Configuración > Clientes OAuth**.

Para cortar el acceso a los equipos de una clave, use **Eliminar clave de registro** en su menú.
Su siguiente inventario se rechaza. Los equipos que ya están en GLPI se conservan.

Si el agente indica un error, ejecute `glpi-agent --force --debug` en el equipo:

- `403 Inventory is disabled`: el inventario está desactivado en los ajustes.
- `401`: la clave se ha eliminado, o el secreto es erróneo.
- `certificate verify failed`: el certificado de GLPI ha cambiado desde la instalación. Vuelva a
  ejecutar los comandos, o active Let's Encrypt en los ajustes.

## 3. Gestionar usted mismo el inventario en GLPI

Con **Gestionado en GLPI**, NethServer no cambia nada. Active el inventario en GLPI, en
**Administración > Inventario**, y elija el **Encabezado de autorización**. Para OAuth, cree un
cliente en **Configuración > Clientes OAuth** con la concesión **Credenciales del cliente** y el
ámbito **inventory**.

La página **Agentes** sigue listando los agentes. Con la autenticación básica configurada en
GLPI, la regeneración en la página **Registro** sustituye su contraseña por una nueva. Con OAuth
configurado a mano, use su propio ID de cliente y su secreto en los comandos.

### Nombre de host y certificado

Los agentes conservan el nombre de host. Una vez que GLPI conoce un agente, la página
**Configuración** lo bloquea. **Cambiar el nombre de host** pide una confirmación y después lo
desbloquea para un traslado real. En ese caso, cada equipo necesita el nuevo comando de
instalación.

Let's Encrypt se puede activar o desactivar en cualquier momento. Los agentes comprueban el
certificado como de costumbre, y además confían en la huella del certificado autofirmado del
nodo, fijada durante la instalación. Un certificado Let's Encrypt supera la comprobación
habitual, y sus renovaciones no cambian nada. Al volver al certificado autofirmado, la huella
fijada coincide. Ese certificado pertenece al nodo y dura 10 años. Una restauración en otro nodo,
o un Traefik nuevo, da uno nuevo: los equipos instalados sin Let's Encrypt necesitan entonces el
comando de instalación otra vez.

## 4. Actualizar los agentes

Los comandos de instalación proporcionan la versión del agente del módulo. Cuando una nueva
versión del módulo la sube, la lista **Agentes** marca los agentes antiguos como **Obsoleto**, y
la página Estado los cuenta. Un agente nunca se actualiza solo: el instalador instala paquetes
locales, fuera de cualquier repositorio.

La lista tiene otras dos etiquetas. **Sin actividad** marca un agente sin contacto desde hace 7
días. **Sin inventario** marca un agente que contactó con GLPI pero nunca envió un inventario
completo: GLPI crea el agente en su primer contacto y el equipo solo con un inventario, así que
este agente no tiene equipo en **Activos > Computadores**. Bórrelo en GLPI, en
**Administración > Inventario > Agentes**, si es un resto.

Pulse **Actualizar los agentes** en la página **Agentes**. Con agentes obsoletos, el botón dice
**Actualizar 1 agente** o **Actualizar N agentes**. La ventana proporciona dos grupos de
comandos, uno para ejecutar a mano y otro para el despliegue de GLPI. No necesitan secreto: el
equipo conserva su clave, su etiqueta y sus ajustes.

![Ventana de actualización de los agentes](../images/deploy/win-agent-update-modal.png)

### A mano, en un equipo

Ejecute el comando de **Un equipo** igual que para la instalación: en PowerShell como
administrador en Windows, como root en Linux, en Terminal en macOS. Termina con
`GLPI Agent updated from 1.21 to 1.23`. En un equipo ya actualizado muestra
`GLPI Agent 1.21 is already installed` y se detiene.

Una actualización comprueba el instalador de la misma forma que una instalación, antes de
ejecutarlo. Véase [Registrar un equipo](#2-registrar-un-equipo).

### Con el despliegue de GLPI, en todos los equipos

Para esto se necesita el despliegue de paquetes, véase la sección siguiente.

1. Cree un paquete para cada sistema, por ejemplo **GLPI Agent update (Windows)**, con una acción
   **Comando**: la línea de comandos de **Todos los equipos, con el despliegue de GLPI** para ese
   sistema, y la comprobación **El código de retorno es igual a** `0`. Un comando de Windows
   falla en Linux, así que no mezcle los sistemas en un mismo paquete.
2. Envíe cada paquete con una tarea a los equipos de su sistema. Un **Grupo dinámico** sobre el
   nombre del sistema operativo mantiene la lista correcta a medida que entran y salen equipos.

El agente se sustituye a sí mismo, así que el comando solo programa la actualización 30 segundos
más tarde: una tarea programada llamada **GLPI Agent update** en Windows, `systemd-run` en Linux,
un shell en segundo plano en macOS. El trabajo termina con éxito de inmediato, y después el
agente muestra su nueva versión en su siguiente contacto. En un equipo ya actualizado, el comando
no hace nada y el trabajo también termina con éxito.

En Windows 11, un equipo que ya tenía la versión del módulo ejecutó el paquete con éxito y
conservó su agente. Para esta guía no se probó en Windows una actualización desde una versión
anterior.

### Mantener los agentes actualizados

Deje la tarea activa, con **Permit to re-prepare task after run** (permitir volver a preparar la
tarea después de ejecutarla) marcado. Un equipo que estaba apagado recibe la actualización cuando
vuelve, y los demás no hacen nada. Cuando una nueva versión del módulo sube la versión del
agente, el comando cambia: vuelva a abrir **Actualizar los agentes** y pegue el comando nuevo en
cada paquete. GLPI se niega a cambiar un paquete mientras una tarea activa lo usa, con
**Modificación Denegada**: desmarque **Activo** en la tarea, cambie el paquete y vuelva a
marcarlo.

En Debian y Ubuntu, el instalador se niega a instalar una versión anterior sobre una más
reciente.

## 5. Desplegar una aplicación

El despliegue de paquetes permite que GLPI instale, actualice o quite software en los equipos.
Ejecuta comandos como root o SYSTEM en todos los agentes, así que dé los derechos de despliegue
de GLPI solo a usuarios de confianza.

### Activarlo

1. En **Configuración**, ponga **Despliegue de paquetes** en **Activado** y guarde. El módulo
   instala el plugin GLPI Inventory que incluye. No se necesita acceso a Internet.
2. Vuelva a registrar los equipos con los comandos de la página **Registro**. Con el despliegue
   activado, los comandos añaden al agente las tareas deploy y collect, y lo dirigen a
   `https://host/plugins/glpiinventory/`. GLPI 12 solo entrega trabajos de despliegue en esa
   dirección. Los equipos registrados antes siguen enviando inventarios, pero no reciben ningún
   trabajo hasta que usan los comandos nuevos.

La columna **Tareas** de la página **Agentes** muestra **Deploy** en los equipos que pueden
recibir trabajos.

### Crear un paquete

El ejemplo instala `htop` en Debian, Ubuntu y Rocky Linux. Las capturas de pantalla proceden de
una ejecución real en una instancia de prueba.

1. En GLPI, abra **Administración > Inventario GLPI** y después
   **Despliegue > Gestión de paquetes**.

   ![Menú de despliegue de GLPI Inventory](../images/deploy/01-deploy-menu.png)

2. Pulse **Añadir**, dé un nombre al paquete y después pulse **Añadir**.

   ![Nuevo paquete](../images/deploy/02-new-package.png)

3. Abra la pestaña **Acciones del paquete**. Tiene cuatro partes, cada una con un **+** para
   añadir un elemento:
   - Los **Exámenes** se ejecutan primero y pueden omitir el paquete, por ejemplo
     **El fichero existe**, **La clave de registro existe** o
     **El valor del registro equivale a**. Úselos para no hacer nada cuando el software ya está.
   - Los **Ficheros** se envían al equipo antes de las acciones. Suba aquí un MSI o un EXE, o
     seleccione un fichero que ya esté en la carpeta del servidor GLPI. Solo instaladores
     pequeños: cada agente los descarga desde GLPI.
   - Las **Acciones** se ejecutan en orden. Una acción **Comando** ejecuta una línea de comandos.
     Las demás acciones copian, mueven, borran o crean ficheros y carpetas.
   - Las **Interacciones de usuario** muestran un mensaje a la persona que está delante del
     equipo, en Windows.

4. Pulse el **+** de **Acciones**, elija el tipo **Comando** y rellene **Etiqueta de acción** y
   **Comando a ejecutar**. Pulse el **+** de **Comprobaciones de ejecución** y elija
   **El código de retorno es igual a** `0`, para que un comando fallido aparezca como error.
   Después pulse **Añadir**.

   ![Acción de comando](../images/deploy/03-command-action.png)

   ![Paquete listo](../images/deploy/04-package-ready.png)

Ejemplos de comandos para Linux:

| Sistema | Instalar | Quitar |
|---|---|---|
| Debian, Ubuntu | `DEBIAN_FRONTEND=noninteractive apt-get -y install htop` | `DEBIAN_FRONTEND=noninteractive apt-get -y remove htop` |
| Rocky, RHEL | `dnf -y install htop` | `dnf -y remove htop` |

Un solo comando puede servir para Debian y Rocky, como en las capturas:

```sh
if command -v dnf >/dev/null; then dnf -y install htop; else DEBIAN_FRONTEND=noninteractive apt-get -y install htop; fi
```

### Software para Windows

Los comandos siguientes se probaron en Windows 11 con GLPI Agent 1.21. Una acción de despliegue
ejecuta su comando como **SYSTEM**, sin nadie delante de la pantalla, así que todos los
instaladores deben ejecutarse en modo silencioso. El comando arranca en una carpeta de trabajo
del agente, bajo `C:\Program Files\GLPI-Agent\var\`, donde se descargan los ficheros del paquete.
GLPI conserva solo las últimas 10 líneas de la salida de cada comando.

Hay tres formas, de la más predecible a la menos.

**1. El fichero del instalador en el paquete.** En la parte **Ficheros** del paquete, elija el
tipo **Cargar desde el ordenador** y el MSI o EXE, de hasta 20 MiB. El agente lo descarga desde
GLPI y después la acción lo ejecuta. No se necesita acceso a Internet ni ningún repositorio
externo, y la versión es la que usted probó. Los ficheros grandes sobrecargan GLPI: los
**Servidores en espejo** del menú de despliegue permiten que los equipos de una sede los
descarguen en local.

![Fichero de un paquete](../images/deploy/win-01-msi-file.png)

La acción indica solo el nombre del fichero, ya que el comando se ejecuta en la carpeta del
fichero:

![Acción de instalación de un MSI](../images/deploy/win-02-msi-action.png)

| Instalador | Instalar | Quitar |
|---|---|---|
| MSI | `msiexec /i "7z2601-x64.msi" /quiet /norestart` | `msiexec /x {23170F69-40C1-2702-2601-000001000000} /quiet /norestart` |
| EXE | el modificador silencioso del fabricante, a menudo `/S`, `/silent` o `/quiet` | el desinstalador del fabricante, con el mismo modificador |

Un MSI más reciente del mismo software casi siempre sustituye al antiguo: 7-Zip 26.01 enviado
sobre 7-Zip 25.01 dejó un único 7-Zip. El comando de eliminación necesita el código de producto
del MSI. Para leerlo, envíe un paquete con este comando y después abra su registro en
**Ejecuciones de trabajo**:

```bat
powershell -NoProfile -Command "Get-CimInstance Win32_Product | Where-Object Name -like '*7-Zip*' | Select-Object Name, IdentifyingNumber"
```

**2. winget.** Viene con Windows 11 y tiene un catálogo amplio, pero es una aplicación de cada
usuario: la cuenta SYSTEM no encuentra `winget` en su ruta, y un simple `winget install` falla en
un trabajo de despliegue. Llámelo por su ruta completa y añada `--scope machine` para que el
software se instale para todos los usuarios:

```bat
powershell -NoProfile -Command "$w = Resolve-Path 'C:\Program Files\WindowsApps\Microsoft.DesktopAppInstaller_*_x64__8wekyb3d8bbwe\winget.exe' | Select-Object -Last 1; & $w install --id Notepad++.Notepad++ -e --silent --scope machine --accept-package-agreements --accept-source-agreements"
```

Añada `--version 8.9.8` para instalar una versión concreta. Para quitar el software, el mismo
comando con `uninstall --id Notepad++.Notepad++ -e --silent`. Los instaladores del catálogo
vienen de los fabricantes: algunos ignoran el modificador silencioso. Pruébelos antes.

![Registro de instalación de winget](../images/deploy/win-08-winget-log.png)

Para actualizar, use `upgrade` en lugar de `install`. Cuando no hay nada que actualizar, winget
devuelve `0x8A15002B` y el trabajo muestra un error:

![winget upgrade sin nada que actualizar](../images/deploy/win-09-winget-no-update-error.png)

Una comprobación acepta un solo código de retorno, y dos comprobaciones no se suman: el agente se
detiene en la primera que falla. Por eso el comando convierte él mismo ese código en 0:

```bat
powershell -NoProfile -Command "$w = Resolve-Path 'C:\Program Files\WindowsApps\Microsoft.DesktopAppInstaller_*_x64__8wekyb3d8bbwe\winget.exe' | Select-Object -Last 1; & $w upgrade --id Notepad++.Notepad++ -e --silent --scope machine --accept-package-agreements --accept-source-agreements; $c = $LASTEXITCODE; if ($c -eq -1978335189) { exit 0 }; exit $c"
```

![Acción de actualización con winget](../images/deploy/win-03-winget-action.png)

**3. Chocolatey.** Está pensado para ejecutarse sin intervención como SYSTEM, y devuelve 0 cuando
no hay nada que hacer. Primero hay que instalarlo, con su propio paquete:

```bat
powershell -NoProfile -ExecutionPolicy Bypass -Command "[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor 3072; iex ((New-Object Net.WebClient).DownloadString('https://community.chocolatey.org/install.ps1'))"
```

Después, cada software es un solo comando. Use la ruta completa, ya que el agente no lee una ruta
nueva hasta que se reinicia:

| Tarea | Comando |
|---|---|
| Instalar | `C:\ProgramData\chocolatey\bin\choco.exe install putty -y --no-progress` |
| Actualizar un software | `C:\ProgramData\chocolatey\bin\choco.exe upgrade putty -y --no-progress` |
| Actualizar todo lo que ha instalado | `C:\ProgramData\chocolatey\bin\choco.exe upgrade all -y --no-progress` |
| Quitar | `C:\ProgramData\chocolatey\bin\choco.exe uninstall putty -y` |

El repositorio público de Chocolatey limita las descargas, y sus paquetes los mantienen
voluntarios: para muchos equipos, es más seguro usar un repositorio interno o la edición de pago.

En resumen: el fichero del instalador para el software importante, winget para el resto en
Windows 11 y Chocolatey cuando ya está en uso.

### Quitar un software

Cree un segundo paquete con el comando de eliminación de las tablas anteriores y envíelo de la
misma forma.

### Enviarlo a los equipos

1. Abra **Administración > Inventario GLPI**, después **Tareas > Gestión de tareas** y pulse
   **Añadir**. Dé un nombre a la tarea, pulse **Añadir**, marque **Activo** y pulse **Guardar**.
   Una tarea que no está activa nunca se ejecuta.

   ![Tarea](../images/deploy/05-task.png)

2. Abra la pestaña **Job configuration** (configuración de trabajos). Dé un nombre al trabajo,
   ponga **Método del módulo** en **Despliegue del paquete** y pulse **Añadir**.
3. Pulse **Destinos**, elija el tipo **Paquete** y el paquete, y después pulse
   **Add Target Item** (añadir destino).

   ![Destino del trabajo](../images/deploy/06-job-target.png)

4. Pulse **Actores**, elija **Computadores** y un equipo, y después pulse **Add Actor Item**
   (añadir actor). Repita para cada equipo, o elija un grupo en su lugar. Un **Grupo estático**
   es una lista fija. Un **Grupo dinámico** es una búsqueda de GLPI, por ejemplo todos los
   equipos con la etiqueta `acme`, o todos los equipos sin Firefox en su software. Pulse
   **Actualizar**.

   ![Destino y actor del trabajo](../images/deploy/07-job-actor.png)

   Un trabajo puede enviar varios paquetes: se ejecutan uno tras otro.

   ![Trabajo con varios paquetes](../images/deploy/win-05-job.png)

5. GLPI prepara el trabajo en menos de un minuto. Cada agente lo recoge en su siguiente contacto.
   Para ejecutarlo ahora, pulse **Petición de inventario** en la página del equipo en GLPI (véase
   la última sección), o ejecute `glpi-agent --force` en el equipo. En Windows, en PowerShell
   como administrador: `& "C:\Program Files\GLPI-Agent\glpi-agent.bat" --force`.

La pestaña **Ejecuciones de trabajo** de la tarea muestra cuántos equipos están preparados, en
ejecución, con éxito o con error. Pulse un estado para ver los equipos y la salida de los
comandos: un comando fallido muestra su código de retorno y sus últimas líneas.

![Ejecuciones de trabajo](../images/deploy/08-job-executions.png)

![Ejecuciones de trabajo en Windows](../images/deploy/win-07-job-executions.png)

Un trabajo con error se prepara de nuevo cada minuto, y se vuelve a ejecutar en cada contacto del
agente hasta que tiene éxito. Corrija el paquete, o desmarque **Activo** en la tarea, para
detenerlo.

### Actualizar el software de forma programada

Una tarea puede mantener el software actualizado. Su paquete ejecuta un comando de
actualización, como `choco upgrade all` o el comando `upgrade` de winget anterior. Marque
**Permit to re-prepare task after run** en la tarea: tras una ejecución con éxito, GLPI vuelve a
preparar el trabajo, así que se ejecuta en cada contacto del agente. **Preparación horario** y
**Ejecución horario** limitan las ejecuciones a las horas que usted elija, por ejemplo de noche.
Esta opción no se ejecutó para esta guía: pruébela antes en un equipo.

![Formulario de la tarea](../images/deploy/win-04-task-recurring.png)

### Permitir que los usuarios instalen software ellos mismos

En el formulario principal del paquete, elija un grupo en
**Habilite la implementación bajo demanda para el siguiente grupo**. Los usuarios de ese grupo
encuentran entonces el paquete en la interfaz simplificada de GLPI y lo instalan en su propio
equipo.

## 6. Pedir un inventario desde GLPI

GLPI puede pedir a un agente un inventario inmediato, con el botón **Petición de inventario** de
un equipo, en la parte **Información de inventario** de su página. El agente ejecuta entonces
también sus trabajos de despliegue pendientes. **Estado del agente** muestra si GLPI llega al
agente.

![Petición de inventario](../images/deploy/win-06-request-inventory.png)

Los comandos de instalación lo permiten desde la dirección definida en la ventana de instalación,
que por defecto es el nombre del servidor GLPI. El agente vuelve a resolver un nombre cada
minuto. Detrás de un router o en una nube, GLPI llega al equipo desde su dirección pública:
indique un nombre que resuelva a ella, una dirección IP o una red como 10.0.0.0/24. Abra el
puerto 62354/tcp en el equipo para esa dirección.
