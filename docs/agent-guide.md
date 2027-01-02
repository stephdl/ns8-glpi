# Agent guide

**English** · [Français](fr/agent-guide.md) · [Español](es/agent-guide.md) · [Italiano](it/agent-guide.md) · [Deutsch](de/agent-guide.md)

This guide is for the people who link the computers to GLPI. To install software on them, see the
[deploy guide](deploy-guide.md). The module settings are in the [admin guide](admin-guide.md).

**In short:** open the **Enrollment** page, add a key, copy the command, run it on the computer. The
computer then shows on the **Agents** page.

| I want to | Go to |
|---|---|
| Choose how agents connect | [Settings in NethServer](#settings-in-nethserver) |
| Link a computer | [Enroll a computer](#enroll-a-computer) |
| Change or remove a key | [Manage the enrollment keys](#manage-the-enrollment-keys) |
| Fix an agent that reports an error | [Troubleshooting](#troubleshooting) |
| Update the agents | [Update the agents](#update-the-agents) |
| Get an inventory now | [Request an inventory from GLPI](#request-an-inventory-from-glpi) |
| Change the host name or the certificate | [Host name and certificate](#host-name-and-certificate) |
| Keep my own GLPI inventory settings | [Manage the inventory in GLPI yourself](#manage-the-inventory-in-glpi-yourself) |

## How it works

[GLPI Agent](https://github.com/glpi-project/glpi-agent) is installed on each computer. It sends the
hardware and software of the computer to GLPI by itself, about once a day. With package deployment
on, it also asks GLPI for software to install or remove.

```mermaid
flowchart LR
    A["GLPI Agent<br/>on a computer"] -- "HTTPS https://host/<br/>OAuth token" --> T["Traefik :443"]
    T --> G["GLPI<br/>native inventory"]
    T --> P["GLPI Inventory plugin<br/>deploy jobs"]
    G --> C[("Computers,<br/>software, devices")]
    G -. "request an inventory<br/>port 62354, optional" .-> A
```

The agent connects to GLPI on port 443, through the same route as the web pages. GLPI contacts the
agent only when someone clicks **Request inventory**, see
[Request an inventory from GLPI](#request-an-inventory-from-glpi).

## Settings in NethServer

Open the **Settings** page of the instance, card **Agents**. New instances start with the inventory
enabled, enrollment keys, and deployment disabled.

| Setting | Choice | Effect |
|---|---|---|
| **Inventory** | **Enabled** | GLPI accepts inventories. |
| | **Managed in GLPI** | The GLPI inventory settings stay as they are. Instances installed before this page existed start here, so an inventory set up by hand keeps working. |
| **Agent authentication** | **Enrollment keys** | Recommended. Each key is a GLPI OAuth client, one per customer or site. You can remove one without touching the others. |
| | **Shared login** | Every agent uses the same user name and password. |
| | **No authentication** | Anyone who reaches the host name can send fake computers. |
| **Package deployment** | **Enabled** | Installs and activates the GLPI Inventory plugin, see the [deploy guide](deploy-guide.md). Cannot be picked while the inventory is disabled or agents do not authenticate: the reason shows under the options. |

## Enroll a computer

1. Open the **Enrollment** page of the instance. With enrollment keys, click **Add enrollment key**
   and give it a name, for example the customer or the site. The install commands open. With a
   shared login or no authentication, click **Show install commands**.
2. Set the **Agent tag**. It defaults to the key name. GLPI rules can use it to put the computer
   in the right entity.
3. Copy the command of the operating system and run it on the computer:
   - **Windows**: in PowerShell as administrator.
   - **Linux**: as root, for example after `sudo -i`.
   - **macOS**: in Terminal. `sudo` asks the administrator password.

The command ends with `GLPI Agent 1.21 is linked to ...`, or with the reason of the failure: refused
credentials, changed certificate, inventory disabled. A few seconds later the computer shows on the
**Agents** page, and in **Assets > Computers** of GLPI.

To change the settings of a computer, run the command again. An agent already installed is only
reconfigured.

> **Keep the commands private.** They contain the key secret. Anyone who has it can send computers to
> GLPI. Give them only to the people who install the agents.

<details>
<summary>What the command does</summary>

It is one line. It downloads the enrollment script of this module version,
[`scripts/enroll.sh`](../scripts/enroll.sh) or [`scripts/enroll.ps1`](../scripts/enroll.ps1),
from GitHub. The script then:

1. installs Perl when it is missing, as on a minimal Rocky Linux,
2. installs GLPI Agent from its GitHub releases,
3. writes its settings in a file only root can read,
4. sends a first inventory.

</details>

<details>
<summary>How the installer is checked</summary>

The script checks the SHA-256 of the installer before it runs it. A wrong checksum, or no checksum
found, stops the script before the agent is installed.

| Agent version | Checksum comes from | The output says |
|---|---|---|
| The one of the module | the script itself | `verified with this script` |
| Another one, given with `--version` or `-Version` | the list `glpi-agent-<version>.sha256` published with its release | `verified with the list published with the release` |

The second check is weaker: the list comes from the same place as the installer, so it catches a
broken download, not a replaced release.

</details>

<details>
<summary>Closed network, without access to GitHub</summary>

The computer must reach `raw.githubusercontent.com` and `github.com`. On a closed network, download
the script and the agent installer first. The scripts do not read a local installer or list: check
the installer by hand against `glpi-agent-<version>.sha256` of its release:

| System | Command |
|---|---|
| Linux | `sha256sum <file>` |
| macOS | `shasum -a 256 <file>` |
| Windows, in PowerShell | `Get-FileHash -Algorithm SHA256 <file>` |

</details>

## Manage the enrollment keys

**Copy the commands when you create the key.** NethServer shows the secret only once. A GLPI
Super-Admin can still read it in **Setup > OAuth clients**.

**Lost secret:** click the key name, then **Regenerate the secret**. It gives new commands. Every
computer installed with the old secret stops until it runs them. The shared login works the same way.

**Cut off the computers of a key:** use **Remove enrollment key** in its menu. Their next inventory is
refused. The computers already in GLPI stay.

## Troubleshooting

Run `glpi-agent --force --debug` on the computer and look for the error:

| Error | Cause | Fix |
|---|---|---|
| `403 Inventory is disabled` | The inventory is off. | Turn it on in the settings. |
| `401` | The key was removed, or the secret is wrong. | Run the install command of a valid key. |
| `certificate verify failed` | The GLPI certificate changed since the install. | Run the install command again, or turn on Let's Encrypt in the settings. |

The **Agents** page also tags the agents that need attention:

| Tag | Meaning |
|---|---|
| **Outdated** | The agent is older than the version of the module. See [Update the agents](#update-the-agents). |
| **Silent** | No contact for 7 days. |
| **No inventory** | The agent contacted GLPI but never sent a full inventory. GLPI creates the computer only with an inventory, so it is not in **Assets > Computers**. If it is a leftover, delete it in GLPI, in **Administration > Inventory > Agents**. |

## Update the agents

An agent never updates by itself: the installer sets local packages, outside any repository. When a
new module release raises the agent version, the **Agents** list tags the older agents **Outdated**
and the Status page counts them.

Click **Update agents** on the **Agents** page. With outdated agents the button reads **Update 1
agent** or **Update N agents**. The window gives two sets of commands, one to run by hand and one for
GLPI deploy. They need no secret: the computer keeps its key, tag and settings.

![Update agents window](images/deploy/win-agent-update-modal.png)

On Debian and Ubuntu the installer refuses to install an older version over a newer one.

### By hand, on one computer

Run the command of **One computer** as for the install: in PowerShell as administrator on
Windows, as root on Linux, in Terminal on macOS. It ends with
`GLPI Agent updated from 1.21 to 1.23`. On a computer already up to date it prints
`GLPI Agent 1.21 is already installed` and stops.

The installer is checked in the same way as for an install, see
[Enroll a computer](#enroll-a-computer).

### With GLPI deploy, on every computer

This needs package deployment, see the [deploy guide](deploy-guide.md).

1. Create one package for each system, for example **GLPI Agent update (Windows)**. A Windows
   command fails on Linux, so do not mix the systems in one package.
2. Add one **Command** action to it: the command line of **Every computer** for that system, and the
   check **Return code is equal to** `0`.
3. Send each package with a task to the computers of its system. A **Dynamic group** on the
   operating system name keeps the list right as computers come and go.
4. To keep the agents up to date, leave the task active, with **Permit to re-prepare task after
   run** checked. A computer that was off gets the update when it comes back, and the others do
   nothing.

**When a new module release raises the agent version**, the command changes. Open **Update agents**
again and paste the new command in each package. GLPI refuses to change a package while an active
task uses it, with **Modification Denied**: uncheck **Active** on the task, change the package, then
check it again.

<details>
<summary>What happens on the computer</summary>

The agent replaces itself, so the command only schedules the update 30 seconds later: a scheduled
task named **GLPI Agent update** on Windows, `systemd-run` on Linux, a background shell on macOS.
The job ends with success at once, then the agent shows its new version at its next contact. On a
computer already up to date, the command does nothing and the job ends with success too.

On Windows 11, a computer already on the module version ran the package with success and kept its
agent. An update from an older version was not tried on Windows for this guide.

</details>

## Request an inventory from GLPI

On the page of a computer in GLPI, in the **Inventory information** part, click **Request
inventory**. The agent sends its inventory now, and also runs its pending deploy jobs. **Agent
status** shows whether GLPI reaches the agent.

![Request inventory](images/deploy/win-06-request-inventory.png)

GLPI must reach the computer on port 62354/tcp. Open this port on the computer to the address of
GLPI. The install commands allow the request from the address set in the install window, the GLPI
server name by default. The agent resolves a name again every minute.

Behind a router or in a cloud, GLPI reaches the computer from its public address: give a name that
resolves to it, an IP address, or a network such as 10.0.0.0/24.

## Host name and certificate

**Host name.** The agents keep it. Once GLPI knows an agent, the **Settings** page locks it. **Change
host name** asks for a confirmation, then unlocks it for a real move. Every computer then needs the
new install command.

**Certificate.** Let's Encrypt can be turned on or off at any time. A restore on another node, or a new
Traefik, gives a new self-signed certificate: the computers installed without Let's Encrypt then need
the install command again.

<details>
<summary>How the agents check the certificate</summary>

The agents check the certificate as usual, and also trust the fingerprint of the self-signed
certificate of the node, pinned at install. A Let's Encrypt certificate passes the usual check, and
its renewals change nothing. Back to the self-signed certificate, the pinned fingerprint matches.
That certificate belongs to the node and lasts 10 years.

</details>

## Manage the inventory in GLPI yourself

With **Managed in GLPI**, NethServer changes nothing. Do the setup in GLPI:

1. Turn the inventory on in **Administration > Inventory**, and pick the **Authorization header**.
2. For OAuth, create a client in **Setup > OAuth clients** with the grant **Client credentials** and
   the scope **inventory**. Use your own client ID and secret in the install commands.

The **Agents** page still lists the agents. With basic authentication set in GLPI, the regeneration
on the **Enrollment** page replaces your password with a new one.
