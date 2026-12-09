# Agent guide

This guide is for the people who link the computers to GLPI: a GLPI Super-Admin for steps 1 and
2, then whoever installs software on the computers for steps 3 and 4. The settings of the module
are in the [admin guide](admin-guide.md).

GLPI fills its asset list from [GLPI Agent](https://github.com/glpi-project/glpi-agent), installed
on each computer. The agent sends the hardware and software of the computer to GLPI, by itself,
about once a day. GLPI has its own inventory since version 10, no plugin is needed.

```mermaid
flowchart LR
    A["GLPI Agent<br/>on a computer"] -- "HTTPS POST https://host/<br/>OAuth token" --> T["Traefik :443"]
    T --> G["GLPI<br/>native inventory"]
    G --> C[("Computers,<br/>software, devices")]
```

The agent always connects to GLPI, never the opposite. The computers need to reach the GLPI host
name on port 443. The module changes nothing here: the inventory goes through the same route as
the web pages.

The module does not turn the inventory on. Do it once in GLPI, with steps 1 and 2.

## 1. Create an OAuth client in GLPI

GLPI asks each agent to authenticate. OAuth is the method GLPI recommends.

1. Log in to GLPI as Super-Admin, then open **Setup > OAuth clients**.
2. Add a client named, for example, `glpi-agent`.
3. Give it the grant **Client credentials** and the scope **inventory**, then save.
4. Copy its **Client ID** and **Client secret**. Every agent uses the same pair.

## 2. Turn the inventory on

1. Open **Administration > Inventory**.
2. Check **Enable inventory**.
3. In **Authorization header**, pick **OAuth - Client credentials**, then save.

GLPI also offers **Basic Authentication**, with a login and a password, and **None**. Do not use
None when GLPI is reachable from the Internet: anyone could then send fake computers.

## 3. Download and install the agent

Download the agent from the
[GLPI Agent releases](https://github.com/glpi-project/glpi-agent/releases). Take the same version
on every computer. The examples use version 1.21, the `glpi.example.org` host name, and the client
of step 1.

The server URL is the address of GLPI, with a slash at the end: `https://glpi.example.org/`.

**Windows**: download `GLPI-Agent-1.21-x64.msi`, then run as administrator:

```bat
msiexec /i GLPI-Agent-1.21-x64.msi /quiet SERVER="https://glpi.example.org/" OAUTH_CLIENT_ID="<client id>" OAUTH_CLIENT_SECRET="<client secret>" RUNNOW=1
```

`RUNNOW=1` sends a first inventory right after the install. The same command works from a GPO or
any deployment tool. Without `/quiet`, the installer asks the same values in its screens.

**Linux**: download `glpi-agent-1.21-linux-installer.pl`, then run as root:

```sh
perl glpi-agent-1.21-linux-installer.pl --server="https://glpi.example.org/" --runnow
```

The Linux installer has no OAuth options. Write them in a file of the agent, then restart it:

```sh
cat > /etc/glpi-agent/conf.d/oauth.cfg <<EOF
oauth-client-id = <client id>
oauth-client-secret = <client secret>
EOF
chmod 600 /etc/glpi-agent/conf.d/oauth.cfg
systemctl restart glpi-agent
```

**macOS**: install `GLPI-Agent-1.21_arm64.pkg` on Apple silicon, or `GLPI-Agent-1.21_x86_64.pkg`
on Intel. Then write the server and the client in
`/Applications/GLPI-Agent/etc/conf.d/server.cfg`:

```ini
server = https://glpi.example.org/
oauth-client-id = <client id>
oauth-client-secret = <client secret>
```

## 4. Check the link

Force an inventory on the computer, as root or administrator:

```sh
glpi-agent --force
```

On Windows, run `"C:\Program Files\GLPI-Agent\perl\bin\glpi-agent.exe" --force`. A few seconds later, the computer
shows in **Assets > Computers** of GLPI. Its **GLPI Agent** tab shows the last contact.

If nothing arrives, read the output of `glpi-agent --force --debug`:

- `403 Inventory is disabled`: step 2 is not done.
- `401` or another `403`: wrong client ID or secret, or the client lacks the inventory scope.
- A certificate error: GLPI has no valid certificate. Turn on Let's Encrypt in the module, or
  give the agent `--ssl-fingerprint` with the fingerprint of the GLPI certificate. Avoid
  `--no-ssl-check`, which accepts any server.

The client secret is the key to your asset list: anyone who has it can send computers. Keep it
like a password. To revoke it, delete the client in GLPI and give a new one to the agents.
