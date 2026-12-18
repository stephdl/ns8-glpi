# Agent guide

This guide is for the people who link the computers to GLPI and install software on them. The
module settings are in the [admin guide](admin-guide.md).

GLPI fills its asset list from [GLPI Agent](https://github.com/glpi-project/glpi-agent), installed
on each computer. The agent sends the hardware and software of the computer to GLPI by itself,
about once a day. With package deployment on, it also asks GLPI for software to install or remove.

```mermaid
flowchart LR
    A["GLPI Agent<br/>on a computer"] -- "HTTPS https://host/<br/>OAuth token" --> T["Traefik :443"]
    T --> G["GLPI<br/>native inventory"]
    T --> P["GLPI Inventory plugin<br/>deploy jobs"]
    G --> C[("Computers,<br/>software, devices")]
    G -. "request an inventory<br/>port 62354, optional" .-> A
```

The agent connects to GLPI on port 443, through the same route as the web pages. GLPI contacts the
agent only when someone clicks **Request inventory** in GLPI, see the last section.

## 1. Settings in NethServer

Open the **Settings** page of the instance, section **Agents and inventory**.

- **Inventory from GLPI Agent**: **Enabled** lets GLPI accept inventories. **Managed in GLPI**
  leaves the GLPI inventory settings as they are. Instances installed before this page exist start
  in that state, so an inventory set up by hand keeps working.
- **Agent authentication**: **Enrollment keys** is the recommended method. Each key is a GLPI OAuth
  client, one per customer or site, and you can remove one without touching the others.
  **Shared login** gives every agent the same user name and password. **No authentication** lets
  anyone who reaches the host name send fake computers.
- **Package deployment**: installs and activates the GLPI Inventory plugin. See section 5.

New instances start with the inventory enabled, enrollment keys, and deployment disabled.

## 2. Enroll a computer

Open the **Enrollment** page of the instance.

1. With enrollment keys, click **Add enrollment key** and give it a name, for example the
   customer or the site. The install commands open.
2. Set the **Agent tag**. It defaults to the key name. GLPI rules can use it to put the computer
   in the right entity.
3. Copy the command of the operating system and run it on the computer:
   - **Windows**: in PowerShell as administrator.
   - **Linux**: as root, for example after `sudo -i`.
   - **macOS**: in Terminal. `sudo` asks the administrator password.

Each command is one line. It downloads the enrollment script of this module version,
[`scripts/enroll.sh`](../scripts/enroll.sh) or [`scripts/enroll.ps1`](../scripts/enroll.ps1),
from GitHub. The script installs Perl when it is missing, as on a minimal Rocky Linux, installs
GLPI Agent from its GitHub releases, writes its settings in a file only root can read, and sends a
first inventory. It ends with `GLPI Agent 1.21 is linked to ...`, or with the reason of the
failure: refused credentials, changed certificate, inventory disabled. A few seconds later the
computer shows on the **Agents** page, and in **Assets > Computers** of GLPI.

Run the same command again to change the settings of a computer, for example after a secret
regeneration: an agent already installed is only reconfigured. The computer must reach
`raw.githubusercontent.com` and `github.com`. On a closed network, download the script and the
agent installer first.

The commands contain the key secret. Anyone who has it can send computers to GLPI. Give them only
to the people who install the agents.

NethServer shows the secret only once, when the key is created. Copy the commands then. Later,
clicking the key name offers **Regenerate the secret**: it gives new commands, and every computer
installed with the old secret stops until it runs them. The shared login of basic authentication
works the same way. A GLPI Super-Admin can still read the secret in **Setup > OAuth clients**.

To cut off the computers of one key, use **Remove enrollment key** in its menu. Their next
inventory is refused. The computers already in GLPI stay.

If the agent reports an error, run `glpi-agent --force --debug` on the computer:

- `403 Inventory is disabled`: the inventory is off in the settings.
- `401`: the key was removed, or the secret is wrong.
- `certificate verify failed`: the GLPI certificate changed since the install. Run the commands
  again, or turn on Let's Encrypt in the settings.

## 3. Manage the inventory in GLPI yourself

With **Managed in GLPI**, NethServer changes nothing. Turn the inventory on in GLPI, in
**Administration > Inventory**, and pick the **Authorization header**. For OAuth, create a client
in **Setup > OAuth clients** with the grant **Client credentials** and the scope **inventory**.

The **Agents** page still lists the agents. With basic authentication set in GLPI, the
regeneration on the **Enrollment** page replaces your password with a new one. With OAuth set by hand, use your own client ID and secret in
the commands.

### Host name and certificate

The agents keep the host name. Once GLPI knows an agent, the **Settings** page locks it.
**Change the host name anyway** unlocks it for a real move, then every computer needs the new
install command.

Let's Encrypt can be turned on or off at any time. The agents check the certificate as usual, and
also trust the fingerprint of the self-signed certificate of the node, pinned at install. A Let's
Encrypt certificate passes the usual check, and its renewals change nothing. Back to the
self-signed certificate, the pinned fingerprint matches. That certificate belongs to the node and
lasts 10 years. A restore on another node, or a new Traefik, gives a new one: the computers
installed without Let's Encrypt then need the install command again.

## 4. Update the agents

The install commands give the agent version of the module. When a new module release raises it,
the **Agents** list tags the older agents **Outdated**, and the Status page counts them. An agent
never updates by itself: the installer sets local packages, outside any repository.

Click **Update agents** on the **Agents** page. The commands need no secret: the computer keeps
its key, tag and settings. They do nothing on a computer already up to date.

- **One computer**: run the command as for the install. It ends with
  `GLPI Agent updated from 1.21 to 1.23`.
- **Every computer, with GLPI deploy**: create a package with one **Command** action for each
  system, the command line of the page, and the check **Return code is equal to** `0`. Send it
  with a task to all the computers, or to a group. The agent replaces itself, so the command only
  schedules the update 30 seconds later, with `systemd-run` on Linux, a scheduled task on Windows,
  and a background shell on macOS. The job ends with success at once, then the agent shows its
  new version at its next contact. Keep the task active: a computer that was off gets the update
  at its next contact, the others do nothing.

On Debian and Ubuntu the installer refuses to install an older version over a newer one.

## 5. Deploy an application

Package deployment lets GLPI install, update or remove software on the computers. It runs
commands as root or SYSTEM on every agent, so give the GLPI deployment rights only to trusted
users.

### Turn it on

1. In **Settings**, set **Package deployment** to **Enabled** and save. The module installs the
   GLPI Inventory plugin shipped with it. No Internet access is needed.
2. Enroll the computers again with the commands of the **Enrollment** page. With deployment on, the
   commands add the deploy and collect tasks to the agent, and point it at
   `https://host/plugins/glpiinventory/`. GLPI 12 gives deploy jobs only on that address.
   Computers enrolled before keep sending inventories, but get no job until they use the new
   commands.

The **Tasks** column of the **Agents** page shows **Deploy** on the computers that can receive
jobs.

### Create a package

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

Examples of commands for Linux:

| System | Install | Remove |
|---|---|---|
| Debian, Ubuntu | `DEBIAN_FRONTEND=noninteractive apt-get -y install htop` | `DEBIAN_FRONTEND=noninteractive apt-get -y remove htop` |
| Rocky, RHEL | `dnf -y install htop` | `dnf -y remove htop` |

One command can cover Debian and Rocky, as in the screenshots:

```sh
if command -v dnf >/dev/null; then dnf -y install htop; else DEBIAN_FRONTEND=noninteractive apt-get -y install htop; fi
```

### Software for Windows

The examples target Windows 11: Windows 10 is out of support. A deploy action runs its command as
**SYSTEM**, with nobody in front of the screen, so every installer must run silent. There are
three ways, from the most to the least predictable. None of the Windows commands below could be
tried on a real computer for this guide: try a package on one computer before sending it to all.

**1. The installer file in the package.** Add the MSI or EXE in the **Files** part of the package:
the agent downloads it from GLPI, then the action runs it. No Internet access and no outside
repository are needed, and the version is the one you tested. Large files load GLPI: the
**Mirror servers** of the Deploy menu let the computers of a site download them locally.

| Installer | Install | Remove |
|---|---|---|
| MSI | `msiexec /i "Firefox Setup 128.0.msi" /quiet /norestart` | `msiexec /x {PRODUCT-CODE} /quiet /norestart` |
| EXE | the silent switch of the vendor, often `/S`, `/silent` or `/quiet` | the uninstaller of the vendor, with the same switch |

The product code of an MSI shows with
`Get-CimInstance Win32_Product | Where-Object Name -like "*Firefox*" | Select-Object Name, IdentifyingNumber`.

**2. winget.** It comes with Windows 11 and has a large catalog, but it is an app of each user: the
SYSTEM account does not find `winget` in its path, and a plain `winget install` fails in a deploy
job. Call it by its full path, and add `--scope machine` so the software is installed for every
user:

```bat
powershell -NoProfile -Command "$w = Resolve-Path 'C:\Program Files\WindowsApps\Microsoft.DesktopAppInstaller_*_x64__8wekyb3d8bbwe\winget.exe' | Select-Object -Last 1; & $w install --id Mozilla.Firefox -e --silent --scope machine --accept-package-agreements --accept-source-agreements"
```

To remove it, the same command with `uninstall --id Mozilla.Firefox -e --silent`. The catalog
installers come from the vendors: a few of them ignore the silent switch, try them first.

**3. Chocolatey.** It is made to run unattended as SYSTEM, and `choco upgrade all -y` updates every
software it installed. It must be installed first, with its own package:

```bat
powershell -NoProfile -ExecutionPolicy Bypass -Command "[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor 3072; iex ((New-Object Net.WebClient).DownloadString('https://community.chocolatey.org/install.ps1'))"
```

Then each software is one command. Use the full path, since a new path is not read by the agent
until it restarts:

```bat
C:\ProgramData\chocolatey\bin\choco.exe install firefox -y --no-progress
```

To remove it: `C:\ProgramData\chocolatey\bin\choco.exe uninstall firefox -y`. The public
Chocolatey repository limits the downloads, and its packages are kept by volunteers: for many
computers, an internal repository or the paid edition is safer.

In short: the installer file for the software that matters, winget for the rest on Windows 11, and
Chocolatey when it is already in use.

### Remove a software

Create a second package with the remove command of the tables above, and send it the same way.

### Send it to the computers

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

5. GLPI prepares the job within a minute. Each agent picks it up at its next contact, or right away
   with `glpi-agent --force` on the computer.

The **Job executions** tab of the task shows how many computers are prepared, running, successful
or in error. Click a state to see the computers and the output of the commands: a failed command
shows its return code and its last lines.

![Job executions](images/deploy/08-job-executions.png)

### Let users install software themselves

In the main form of the package, pick a group in
**Enable deploy on demand for the following group**. The users of that group then find the
package in the simplified interface of GLPI, and install it on their own computer.

## 6. Request an inventory from GLPI

GLPI can ask an agent for an inventory now, from the **Request inventory** button of a computer.
The install commands allow it from the address set in the install window, the GLPI server name by
default. The agent resolves a name again every minute. Behind a router or in a cloud, GLPI reaches
the computer from its public address: give a name that resolves to it, an IP address, or a network
such as 10.0.0.0/24. Open port 62354/tcp on the computer to that address.
