# Deploy guide

**English** · [Français](fr/deploy-guide.md) · [Español](es/deploy-guide.md) · [Italiano](it/deploy-guide.md) · [Deutsch](de/deploy-guide.md)

This guide is for the people who install, update or remove software on the computers with GLPI. The
computers must be linked to GLPI first, see the [agent guide](agent-guide.md).

**In short:** turn deployment on, create a **package** that holds the command to run, then a **task**
that sends it to the computers.

> **Only for trusted users.** Package deployment runs commands as root or SYSTEM on every agent. Give
> the GLPI deployment rights with care.

| I want to | Go to |
|---|---|
| Start from nothing | [Turn it on](#turn-it-on), [Create a package](#create-a-package), [Send it to the computers](#send-it-to-the-computers) |
| See why a job failed | [Follow the result](#follow-the-result) |
| Find the right command | [Commands for Linux](#commands-for-linux), [Commands for Windows](#commands-for-windows) |
| Remove a software | [Remove a software](#remove-a-software) |
| Keep software up to date | [Update the software on a schedule](#update-the-software-on-a-schedule) |
| Let users choose | [Let users install software themselves](#let-users-install-software-themselves) |

## Turn it on

1. In **Settings**, set **Package deployment** to **Enabled** and save. The module installs the
   GLPI Inventory plugin shipped with it. No Internet access is needed.
2. Enroll the computers again with the commands of the **Enrollment** page. With deployment on, the
   commands add the deploy and collect tasks to the agent, and point it at
   `https://host/plugins/glpiinventory/`. GLPI 12 gives deploy jobs only on that address.
   Computers enrolled before keep sending inventories, but get no job until they use the new
   commands.

The **Tasks** column of the **Agents** page shows **Deploy** on the computers that can receive
jobs.

## Create a package

The example installs `htop` on Debian, Ubuntu and Rocky Linux. The screenshots come from a real
run of it on a test instance.

1. In GLPI, open **Administration > GLPI Inventory**, then **Deploy > Package management**.

   ![Deploy menu of GLPI Inventory](images/deploy/01-deploy-menu.png)

2. Click **Add**, give the package a name, then **Add**.

   ![New package](images/deploy/02-new-package.png)

3. Open the **Package actions** tab. It has four parts, each with a **+** to add an item:
   - **Audits** run first and can skip the package, for example **File exists**,
     **Registry key exists** or **Registry value equals to**. Use them to do nothing when the
     software is already there.
   - **Files** are sent to the computer before the actions. Upload an MSI or an EXE here, or
     select a file already in the GLPI server folder. Small installers only: every agent
     downloads them from GLPI.
   - **Actions** run in order. A **Command** action runs a command line. The other actions copy,
     move, delete or create files and folders.
   - **User interactions** show a message to the person in front of the computer, on Windows.

4. Click the **+** of **Actions**, pick the type **Command**, fill **Action label** and **exec**.
   Click the **+** of **Execution checks**, and pick **Return code is equal to** `0`, so a failed
   command shows as an error. Then **Add**.

   ![Command action](images/deploy/03-command-action.png)

   ![Package ready](images/deploy/04-package-ready.png)

The commands to put in **exec** are in [Commands for Linux](#commands-for-linux) and
[Commands for Windows](#commands-for-windows).

## Send it to the computers

1. Open **Administration > GLPI Inventory**, then **Tasks > Task management**, and click **Add**.
   Name the task, **Add**, then check **Active** and **Save**. A task that is not active never
   runs.

   ![Task](images/deploy/05-task.png)

2. Open the **Job configuration** tab. Name the job, set **Module method** to
   **Package deploy**, then **Add**.
3. Click **Targets**, pick the type **Package** and the package, then **Add Target Item**.

   ![Job target](images/deploy/06-job-target.png)

4. Click **Actors**, pick **Computers** and a computer, then **Add Actor Item**. Repeat for each
   computer, or pick a group instead. A **Static group** is a fixed list. A **Dynamic group** is a
   GLPI search, for example all the computers with the tag `acme`, or all the computers without
   Firefox in their software. Click **Update**.

   ![Job target and actor](images/deploy/07-job-actor.png)

   One job can send several packages: they run one after the other.

   ![Job with several packages](images/deploy/win-05-job.png)

5. GLPI prepares the job within a minute. Each agent picks it up at its next contact. To run it
   now, click **Request inventory** on the page of the computer in GLPI (see the
   [agent guide](agent-guide.md#request-an-inventory-from-glpi)), or
   run `glpi-agent --force` on the computer. On Windows, in PowerShell as administrator:
   `& "C:\Program Files\GLPI-Agent\glpi-agent.bat" --force`.

## Follow the result

The **Job executions** tab of the task shows how many computers are prepared, running, successful
or in error. Click a state to see the computers and the output of the commands: a failed command
shows its return code and its last lines.

![Job executions](images/deploy/08-job-executions.png)

![Job executions on Windows](images/deploy/win-07-job-executions.png)

A job in error is prepared again every minute, and runs again at each contact of the agent until
it succeeds. Fix the package, or uncheck **Active** on the task, to stop it.

## Commands for Linux

| System | Install | Remove |
|---|---|---|
| Debian, Ubuntu | `DEBIAN_FRONTEND=noninteractive apt-get -y install htop` | `DEBIAN_FRONTEND=noninteractive apt-get -y remove htop` |
| Rocky, RHEL | `dnf -y install htop` | `dnf -y remove htop` |

One command can cover Debian and Rocky, as in the screenshots:

```sh
if command -v dnf >/dev/null; then dnf -y install htop; else DEBIAN_FRONTEND=noninteractive apt-get -y install htop; fi
```

## Commands for Windows

There are three ways, from the most to the least predictable:

| Way | Use it for |
|---|---|
| [Installer file](#installer-file) | the software that matters |
| [winget](#winget) | the rest, on Windows 11 |
| [Chocolatey](#chocolatey) | when it is already in use |

A deploy action runs its command as **SYSTEM**, with nobody in front of the screen, so every
installer must run silent. The command starts in a work folder of the agent, under
`C:\Program Files\GLPI-Agent\var\`, where the files of the package are downloaded. GLPI keeps only
the last 10 lines of output of each command. The commands below were tried on Windows 11 with GLPI
Agent 1.21.

### Installer file

In the **Files** part of the package, pick the type
**Upload from computer** and the MSI or EXE, up to 20 MiB. The agent downloads it from GLPI, then
the action runs it. No Internet access and no outside repository are needed, and the version is
the one you tested. Large files load GLPI: the **Mirror servers** of the Deploy menu let the
computers of a site download them locally.

![File of a package](images/deploy/win-01-msi-file.png)

The action gives the file name alone, since the command runs in the folder of the file:

![MSI install action](images/deploy/win-02-msi-action.png)

| Installer | Install | Remove |
|---|---|---|
| MSI | `msiexec /i "7z2601-x64.msi" /quiet /norestart` | `msiexec /x {23170F69-40C1-2702-2601-000001000000} /quiet /norestart` |
| EXE | the silent switch of the vendor, often `/S`, `/silent` or `/quiet` | the uninstaller of the vendor, with the same switch |

A newer MSI of the same software most often replaces the old one: 7-Zip 26.01 sent over 7-Zip
25.01 left a single 7-Zip. The remove command needs the product code of the MSI. To read it, send
a package with this command, then open its log in **Job executions**:

```bat
powershell -NoProfile -Command "Get-CimInstance Win32_Product | Where-Object Name -like '*7-Zip*' | Select-Object Name, IdentifyingNumber"
```

### winget

winget comes with Windows 11 and has a large catalog, but it is an app of each user: the
SYSTEM account does not find `winget` in its path, and a plain `winget install` fails in a deploy
job. Call it by its full path, and add `--scope machine` so the software is installed for every
user:

```bat
powershell -NoProfile -Command "$w = Resolve-Path 'C:\Program Files\WindowsApps\Microsoft.DesktopAppInstaller_*_x64__8wekyb3d8bbwe\winget.exe' | Select-Object -Last 1; & $w install --id Notepad++.Notepad++ -e --silent --scope machine --accept-package-agreements --accept-source-agreements"
```

Add `--version 8.9.8` to install a given version. To remove the software, the same command with
`uninstall --id Notepad++.Notepad++ -e --silent`. The catalog installers come from the vendors: a
few of them ignore the silent switch, try them first.

![winget install log](images/deploy/win-08-winget-log.png)

To update, use `upgrade` in place of `install`. When there is nothing to update, winget returns
`0x8A15002B` and the job shows an error:

![winget upgrade with nothing to update](images/deploy/win-09-winget-no-update-error.png)

A check accepts one return code only, and two checks do not add up: the agent stops at the first
one that fails. So the command turns that code into 0 itself:

```bat
powershell -NoProfile -Command "$w = Resolve-Path 'C:\Program Files\WindowsApps\Microsoft.DesktopAppInstaller_*_x64__8wekyb3d8bbwe\winget.exe' | Select-Object -Last 1; & $w upgrade --id Notepad++.Notepad++ -e --silent --scope machine --accept-package-agreements --accept-source-agreements; $c = $LASTEXITCODE; if ($c -eq -1978335189) { exit 0 }; exit $c"
```

![winget upgrade action](images/deploy/win-03-winget-action.png)

### Chocolatey

Chocolatey is made to run unattended as SYSTEM, and returns 0 when there is nothing to
do. It must be installed first, with its own package:

```bat
powershell -NoProfile -ExecutionPolicy Bypass -Command "[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor 3072; iex ((New-Object Net.WebClient).DownloadString('https://community.chocolatey.org/install.ps1'))"
```

Then each software is one command. Use the full path, since a new path is not read by the agent
until it restarts:

| Task | Command |
|---|---|
| Install | `C:\ProgramData\chocolatey\bin\choco.exe install putty -y --no-progress` |
| Update one software | `C:\ProgramData\chocolatey\bin\choco.exe upgrade putty -y --no-progress` |
| Update all it installed | `C:\ProgramData\chocolatey\bin\choco.exe upgrade all -y --no-progress` |
| Remove | `C:\ProgramData\chocolatey\bin\choco.exe uninstall putty -y` |

The public Chocolatey repository limits the downloads, and its packages are kept by volunteers:
for many computers, an internal repository or the paid edition is safer.

## Remove a software

Create a second package with the remove command of the system, from
[Commands for Linux](#commands-for-linux) or [Commands for Windows](#commands-for-windows), and send
it the same way.

## Update the software on a schedule

A task can keep the software up to date. Its package runs an update command, such as
`choco upgrade all` or the winget `upgrade` command above. Check
**Permit to re-prepare task after run** on the task: after a successful run, GLPI prepares the job
again, so it runs at each contact of the agent. **Preparation timeslot** and
**Execution timeslot** limit the runs to the hours you choose, for example at night. This option
was not run for this guide: try it on one computer first.

![Task form](images/deploy/win-04-task-recurring.png)

## Let users install software themselves

In the main form of the package, pick a group in
**Enable deploy on demand for the following group**. The users of that group then find the
package in the simplified interface of GLPI, and install it on their own computer.
