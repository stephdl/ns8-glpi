# Guía de despliegue

[English](../deploy-guide.md) · [Français](../fr/deploy-guide.md) · **Español** · [Italiano](../it/deploy-guide.md) · [Deutsch](../de/deploy-guide.md)

Esta guía es para las personas que instalan, actualizan o quitan software en los equipos con GLPI. Los
equipos deben estar vinculados antes a GLPI, véase la [guía del agente](agent-guide.md).

**En resumen:** active el despliegue, cree un **paquete** que contenga el comando que se va a ejecutar y
después una **tarea** que lo envíe a los equipos.

> **Solo para usuarios de confianza.** El despliegue de paquetes ejecuta comandos como root o SYSTEM en
> todos los agentes. Conceda con cuidado los derechos de despliegue de GLPI.

| Quiero | Ir a |
|---|---|
| Empezar desde cero | [Activar el despliegue](#activar-el-despliegue), [Crear un paquete](#crear-un-paquete), [Enviar el paquete a los equipos](#enviar-el-paquete-a-los-equipos) |
| Ver por qué falló un trabajo | [Seguir el resultado](#seguir-el-resultado) |
| Encontrar el comando correcto | [Comandos para Linux](#comandos-para-linux), [Comandos para Windows](#comandos-para-windows) |
| Quitar un software | [Quitar un software](#quitar-un-software) |
| Mantener el software actualizado | [Actualizar el software de forma programada](#actualizar-el-software-de-forma-programada) |
| Dejar elegir a los usuarios | [Permitir que los usuarios instalen software ellos mismos](#permitir-que-los-usuarios-instalen-software-ellos-mismos) |

## Activar el despliegue

1. En **Configuración**, ponga **Despliegue de paquetes** en **Activado** y guarde. El módulo
   instala el plugin GLPI Inventory que incluye. No se necesita acceso a Internet.
2. Vuelva a registrar los equipos con los comandos de la página **Registro**. Con el despliegue
   activado, los comandos añaden al agente las tareas deploy y collect, y lo dirigen a
   `https://host/plugins/glpiinventory/`. GLPI 12 solo entrega trabajos de despliegue en esa
   dirección. Los equipos registrados antes siguen enviando inventarios, pero no reciben ningún
   trabajo hasta que usan los comandos nuevos.

La columna **Tareas** de la página **Agentes** muestra **Deploy** en los equipos que pueden
recibir trabajos.

## Crear un paquete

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

Los comandos que se ponen en **Comando a ejecutar** están en [Comandos para Linux](#comandos-para-linux) y
[Comandos para Windows](#comandos-para-windows).

## Enviar el paquete a los equipos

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
   Para ejecutarlo ahora, pulse **Petición de inventario** en la página del equipo en GLPI (véase la
   [guía del agente](agent-guide.md#pedir-un-inventario-desde-glpi)), o ejecute `glpi-agent --force` en el equipo. En Windows, en PowerShell
   como administrador: `& "C:\Program Files\GLPI-Agent\glpi-agent.bat" --force`.

## Seguir el resultado

La pestaña **Ejecuciones de trabajo** de la tarea muestra cuántos equipos están preparados, en
ejecución, con éxito o con error. Pulse un estado para ver los equipos y la salida de los
comandos: un comando fallido muestra su código de retorno y sus últimas líneas.

![Ejecuciones de trabajo](../images/deploy/08-job-executions.png)

![Ejecuciones de trabajo en Windows](../images/deploy/win-07-job-executions.png)

Un trabajo con error se prepara de nuevo cada minuto, y se vuelve a ejecutar en cada contacto del
agente hasta que tiene éxito. Corrija el paquete, o desmarque **Activo** en la tarea, para
detenerlo.

## Comandos para Linux

| Sistema | Instalar | Quitar |
|---|---|---|
| Debian, Ubuntu | `DEBIAN_FRONTEND=noninteractive apt-get -y install htop` | `DEBIAN_FRONTEND=noninteractive apt-get -y remove htop` |
| Rocky, RHEL | `dnf -y install htop` | `dnf -y remove htop` |

Un solo comando puede servir para Debian y Rocky, como en las capturas:

```sh
if command -v dnf >/dev/null; then dnf -y install htop; else DEBIAN_FRONTEND=noninteractive apt-get -y install htop; fi
```

## Comandos para Windows

Hay tres formas, de la más predecible a la menos:

| Forma | Úsela para |
|---|---|
| [Fichero del instalador](#fichero-del-instalador) | el software importante |
| [winget](#winget) | el resto, en Windows 11 |
| [Chocolatey](#chocolatey) | cuando ya está en uso |

Los comandos siguientes se probaron en Windows 11 con GLPI Agent 1.21. Una acción de despliegue
ejecuta su comando como **SYSTEM**, sin nadie delante de la pantalla, así que todos los
instaladores deben ejecutarse en modo silencioso. El comando arranca en una carpeta de trabajo
del agente, bajo `C:\Program Files\GLPI-Agent\var\`, donde se descargan los ficheros del paquete.
GLPI conserva solo las últimas 10 líneas de la salida de cada comando.

### Fichero del instalador

En la parte **Ficheros** del paquete, elija el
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

### winget

winget viene con Windows 11 y tiene un catálogo amplio, pero es una aplicación de cada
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

### Chocolatey

Chocolatey está pensado para ejecutarse sin intervención como SYSTEM, y devuelve 0 cuando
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

## Quitar un software

Cree un segundo paquete con el comando de eliminación del sistema, de
[Comandos para Linux](#comandos-para-linux) o
[Comandos para Windows](#comandos-para-windows), y envíelo de la misma forma.

## Actualizar el software de forma programada

Una tarea puede mantener el software actualizado. Su paquete ejecuta un comando de
actualización, como `choco upgrade all` o el comando `upgrade` de winget anterior. Marque
**Permit to re-prepare task after run** en la tarea: tras una ejecución con éxito, GLPI vuelve a
preparar el trabajo, así que se ejecuta en cada contacto del agente. **Preparación horario** y
**Ejecución horario** limitan las ejecuciones a las horas que usted elija, por ejemplo de noche.
Esta opción no se ejecutó para esta guía: pruébela antes en un equipo.

![Formulario de la tarea](../images/deploy/win-04-task-recurring.png)

## Permitir que los usuarios instalen software ellos mismos

En el formulario principal del paquete, elija un grupo en
**Habilite la implementación bajo demanda para el siguiente grupo**. Los usuarios de ese grupo
encuentran entonces el paquete en la interfaz simplificada de GLPI y lo instalan en su propio
equipo.
