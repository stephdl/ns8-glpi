*** Settings ***
Library    SSHLibrary
Resource    glpi.resource

*** Variables ***
# A real GLPI Agent: installed in this version, then updated to the default one of the script.
# This version must not be the default, so its install checks the list published with the release.
${AGENT_OLD}         1.20
${READER_PASSWORD}   Ci,Reader-2026

*** Keywords ***
Agent contact
    [Arguments]    ${headers}
    ${output} =    Execute Command
    ...    curl -sk --resolve ${TEST_HOST}:443:127.0.0.1 https://${TEST_HOST}/ ${headers} -H 'Content-Type: application/json' -H 'GLPI-Agent-ID: 3a1c2f9e-0000-4000-8000-000000000001' -d '{"action":"contact","deviceid":"ci-agent-2026","name":"GLPI-Agent_v1.21","installed-tasks":["inventory"],"enabled-tasks":["inventory"]}' -w " \%{http_code}"
    RETURN    ${output}

Reader request
    [Arguments]    ${token}    ${action}
    ${code} =    Execute Command
    ...    curl -sk -o /dev/null -w "\%{http_code}" https://127.0.0.1/cluster-admin/api/module/${module_id}/tasks -H 'Authorization: Bearer ${token}' -H 'Content-Type: application/json' -d '{"action":"${action}","data":{"id":1},"extra":{}}'
    RETURN    ${code}

Agent seen with tag
    [Arguments]    ${tag}    ${version}
    ${agents} =    Run task    module/${module_id}/list-agents    {}
    # Robot variables are not visible inside a lambda body: default arguments read them outside it
    ${found} =    Evaluate    list(filter(lambda a, t=$tag, v=$version + "-": a["tag"] == t and a["version"].startswith(v), $agents["agents"]))
    Should Not Be Empty    ${found}    no agent with tag ${tag} in version ${version}
    RETURN    ${found}[0]

*** Test Cases ***
Check the agent settings of the scenario
    ${config} =    Run task    module/${module_id}/get-configuration    {}
    # The update scenario is unmanaged because it asked for it and keeps what the admin set in GLPI, a new one gets OAuth enrollment keys
    IF    '${SCENARIO}' == 'update'
        Should Be Equal    ${config['inventory']}    unmanaged
        Should Be Equal    ${config['deploy']}    unmanaged
        Run task    module/${module_id}/configure-module    {${BASE_CONFIG},"inventory":"enabled","inventory_auth":"client_credentials"}
    ELSE
        Should Be Equal    ${config['inventory']}    enabled
        Should Be Equal    ${config['inventory_auth']}    client_credentials
        Should Be Equal    ${config['deploy']}    disabled
    END
    ${enrollment} =    Run task    module/${module_id}/get-enrollment    {}
    Should Be True    ${enrollment['inventory_enabled']}
    Should Be Equal    ${enrollment['auth_required']}    client_credentials
    Should Be Equal    ${enrollment['server_url']}    https://${TEST_HOST}/

Check an agent without key is refused
    ${output} =    Agent contact    ${EMPTY}
    Should End With    ${output}    401

Check an enrollment key lets an agent in
    ${key} =    Run task    module/${module_id}/add-enrollment-key    {"name":"ci"}
    Set Suite Variable    ${key}
    ${output} =    Run task    module/${module_id}/add-enrollment-key    {"name":"ci"}
    ...    decode_json=${FALSE}    rc_expected=2
    Should Contain    ${output}    key_name_exists
    ${output} =    Inventory token    ${key}
    Should End With    ${output}    200
    ${token} =    Evaluate    json.loads($output.rsplit(" ", 1)[0])["access_token"]    modules=json
    Set Suite Variable    ${token}
    ${output} =    Agent contact    -H 'Authorization: Bearer ${token}'
    Should End With    ${output}    200
    Should Contain    ${output}    "status":"ok"
    ${agents} =    Run task    module/${module_id}/list-agents    {}
    ${names} =    Evaluate    [a["name"] for a in $agents["agents"]]
    Should Contain    ${names}    ci-agent-2026
    # The settings page locks the host name once GLPI knows an agent
    ${config} =    Run task    module/${module_id}/get-configuration    {}
    Should Be True    ${config['agents_count']} >= 1

Check a removed key is refused
    Run task    module/${module_id}/remove-enrollment-key    {"id":${key['id']}}
    ${output} =    Inventory token    ${key}
    Should End With    ${output}    401
    # A token given before the removal must stop at once, not when it expires
    ${output} =    Agent contact    -H 'Authorization: Bearer ${token}'
    Should End With    ${output}    401
    ${enrollment} =    Run task    module/${module_id}/get-enrollment    {}
    Should Be Empty    ${enrollment['keys']}

Check get-enrollment gives no secret
    # The reader role may run get-* actions: a secret shows only at creation or regeneration
    ${key} =    Run task    module/${module_id}/add-enrollment-key    {"name":"ci-reader"}
    ${enrollment} =    Run task    module/${module_id}/get-enrollment    {}
    ${output} =    Evaluate    json.dumps($enrollment)    modules=json
    Should Not Contain    ${output}    ${key['client_secret']}
    Set Suite Variable    ${reader_key}    ${key}

Check a regenerated key replaces the old secret
    ${new} =    Run task    module/${module_id}/regenerate-agent-credentials    {"id":${reader_key['id']}}
    Should Be Equal    ${new['client_id']}    ${reader_key['client_id']}
    Should Not Be Equal    ${new['client_secret']}    ${reader_key['client_secret']}
    ${output} =    Inventory token    ${reader_key}
    Should End With    ${output}    401
    ${output} =    Inventory token    ${new}
    Should End With    ${output}    200
    Run task    module/${module_id}/remove-enrollment-key    {"id":${reader_key['id']}}

Check the generated basic authentication lets an agent in
    Run task    module/${module_id}/configure-module    {${BASE_CONFIG},"inventory":"enabled","inventory_auth":"basic_auth"}
    ${secret} =    Run task    module/${module_id}/regenerate-agent-credentials    {}
    ${output} =    Agent contact    -u '${secret['basic_auth_login']}:${secret['basic_auth_password']}'
    Should End With    ${output}    200
    ${output} =    Agent contact    -u '${secret['basic_auth_login']}:wrong-password'
    Should End With    ${output}    401
    Run task    module/${module_id}/configure-module    {${BASE_CONFIG},"inventory_auth":"client_credentials"}

Check the health counters
    ${health} =    Run task    module/${module_id}/get-health    {}
    Should Be True    ${health['running']}
    Should Be True    ${health['agents']['total']} >= 1
    # The container runs the GLPI automatic actions every minute
    Should Be True    ${health['cron']['last_run']} > 0

Check deploy needs authentication
    ${output} =    Run task    module/${module_id}/configure-module    {${BASE_CONFIG},"inventory":"enabled","inventory_auth":"none","deploy":"enabled"}
    ...    decode_json=${FALSE}    rc_expected=2
    Should Contain    ${output}    deploy_requires_authentication

Check deploy installs the GLPI Inventory plugin
    Run task    module/${module_id}/configure-module    {${BASE_CONFIG},"deploy":"enabled"}
    ${enrollment} =    Run task    module/${module_id}/get-enrollment    {}
    Should Be True    ${enrollment['deploy_plugin']['active']}
    # Installed without a session, the plugin gives its rights to nobody: the module gives them to Super-Admin
    ${rights} =    GLPI php    $p = new Profile(); $p->getFromDBByCrit(["name" => "Super-Admin"]); echo countElementsInTable("glpi_profilerights", ["profiles_id" => $p->getID(), "name" => "plugin_glpiinventory_package", "rights" => ["!=", 0]]);
    Should Be Equal    ${rights}    1
    # Disabling keeps the plugin installed: uninstalling would drop the packages
    Run task    module/${module_id}/configure-module    {${BASE_CONFIG},"deploy":"disabled"}
    ${enrollment} =    Run task    module/${module_id}/get-enrollment    {}
    Should Be True    ${enrollment['deploy_plugin']['installed']}
    Should Not Be True    ${enrollment['deploy_plugin']['active']}

Check a reader cannot get agent secrets
    # NS8 gives every get-*, list-*, show-* and read-* action to the reader role
    ${hash} =    Evaluate    hashlib.sha256($READER_PASSWORD.encode()).hexdigest()    modules=hashlib
    Run task    cluster/add-user    {"user":"cireader","password_hash":"${hash}","set":{},"grant":[{"role":"reader","on":"module/${module_id}"}]}
    ${token} =    Execute Command
    ...    curl -sk https://127.0.0.1/cluster-admin/api/login -H 'Content-Type: application/json' -d '{"username":"cireader","password":"${READER_PASSWORD}"}' | python3 -c 'import sys, json; print(json.load(sys.stdin)["token"])'
    ${code} =    Reader request    ${token}    get-enrollment
    Should Be Equal    ${code}    201
    ${code} =    Reader request    ${token}    regenerate-agent-credentials
    Should Be Equal    ${code}    403
    ${code} =    Reader request    ${token}    add-enrollment-key
    Should Be Equal    ${code}    403
    [Teardown]    Run task    cluster/remove-user    {"user":"cireader"}

Check the settings load while GLPI is stopped
    # Settings must stay usable to fix GLPI: the agent count falls back to 0
    ${rc} =    Execute Command    runagent -m ${module_id} systemctl --user stop glpi-app.service
    ...    return_rc=True  return_stdout=False
    Should Be Equal As Integers    ${rc}  0
    ${config} =    Run task    module/${module_id}/get-configuration    {}
    Should Be Equal As Integers    ${config['agents_count']}    0
    [Teardown]    Run Keywords
    ...    Execute Command    runagent -m ${module_id} systemctl --user start glpi-app.service
    ...    AND    Wait Until Keyword Succeeds    30 times    10 seconds    GLPI answers

Check a real GLPI Agent enrolls and runs a deploy job
    # The install command of the Enrollment page, with the enrollment script of this build
    Run task    module/${module_id}/configure-module    {${BASE_CONFIG},"inventory":"enabled","inventory_auth":"client_credentials","deploy":"enabled"}
    ${key} =    Run task    module/${module_id}/add-enrollment-key    {"name":"ci-real"}
    ${enrollment} =    Run task    module/${module_id}/get-enrollment    {}
    Execute Command    grep -q ' ${TEST_HOST}$' /etc/hosts || echo '127.0.0.1 ${TEST_HOST}' >> /etc/hosts
    ${output}  ${rc} =    Execute Command
    ...    curl -fsSL ${enrollment['scripts_url']}/enroll.sh | GLPI_AGENT_SECRET='${key['client_secret']}' sh -s -- --server 'https://${TEST_HOST}/plugins/glpiinventory/' --client-id '${key['client_id']}' --tag ci-real --fingerprint '${enrollment['ssl_fingerprint']}' --httpd-trust 127.0.0.1 --version ${AGENT_OLD} --deploy
    ...    return_rc=True
    Should Be Equal As Integers    ${rc}  0    ${output}
    Should Contain    ${output}    GLPI Agent ${AGENT_OLD} is linked to
    Should Contain    ${output}    verified with the list published with the release
    ${agent} =    Agent seen with tag    ci-real    ${AGENT_OLD}
    Should Be True    ${agent['deploy']}
    Set Suite Variable    ${real_agent}    ${agent}
    # A package that leaves a file, sent to this computer only
    GLPI php    $json = json_encode(["jobs" => ["checks" => [], "associatedFiles" => [], "actions" => [["cmd" => ["exec" => "touch /tmp/ns8-ci-deploy", "name" => "ci", "logLineLimit" => "10", "retChecks" => [["type" => "okCode", "values" => ["0"]]]]]], "userinteractions" => []], "associatedFiles" => []]); \Session::callAsSystem(function () use ($json) { $p = (new PluginGlpiinventoryDeployPackage())->add(["entities_id" => 0, "name" => "ci-deploy", "is_recursive" => 1, "json" => $json]); $t = (new PluginGlpiinventoryTask())->add(["entities_id" => 0, "name" => "ci-deploy", "is_active" => 1]); (new PluginGlpiinventoryTaskjob())->add(["plugin_glpiinventory_tasks_id" => $t, "entities_id" => 0, "name" => "ci-deploy", "method" => "deployinstall", "targets" => json_encode([["PluginGlpiinventoryDeployPackage" => (string) $p]]), "actors" => json_encode([["Computer" => "${agent['items_id']}"]])]); PluginGlpiinventoryTask::cronTaskscheduler(); });
    ${rc} =    Execute Command    rm -f /tmp/ns8-ci-deploy; glpi-agent --force --tasks=deploy; test -f /tmp/ns8-ci-deploy
    ...    return_rc=True  return_stdout=False
    Should Be Equal As Integers    ${rc}  0    the deploy job left no file

Check a real GLPI Agent updates and keeps its settings
    ${before} =    Execute Command    sha256sum /etc/glpi-agent/conf.d/ns8.cfg
    ${enrollment} =    Run task    module/${module_id}/get-enrollment    {}
    # The repository script is not on the test host, so read the default version in the served one
    ${default} =    Execute Command    curl -fsSL ${enrollment['scripts_url']}/enroll.sh | sed -n 's/^version=//p'
    Should Not Be Empty    ${default}
    Should Not Be Equal    ${default}    ${AGENT_OLD}
    # The update command of the Agents page needs no secret
    ${output}  ${rc} =    Execute Command
    ...    curl -fsSL ${enrollment['scripts_url']}/enroll.sh | sh -s -- --update
    ...    return_rc=True
    Should Be Equal As Integers    ${rc}  0    ${output}
    Should Contain    ${output}    verified with this script
    Should Contain    ${output}    GLPI Agent updated from ${AGENT_OLD} to ${default}
    ${after} =    Execute Command    sha256sum /etc/glpi-agent/conf.d/ns8.cfg
    Should Be Equal    ${before}    ${after}
    Agent seen with tag    ci-real    ${default}
    # A second run finds the version there and does nothing
    ${output} =    Execute Command    curl -fsSL ${enrollment['scripts_url']}/enroll.sh | sh -s -- --update
    Should Contain    ${output}    GLPI Agent ${default} is already installed

Check a plugin installed by hand is never replaced
    # Without the NS8 marker, the plugin folder belongs to the admin
    ${rc} =    Execute Command    runagent -m ${module_id} podman exec glpi-app sh -c 'rm -f /var/glpi/marketplace/glpiinventory/.ns8-version && touch /var/glpi/marketplace/glpiinventory/ci-hand-made'
    ...    return_rc=True  return_stdout=False
    Should Be Equal As Integers    ${rc}  0
    Run task    module/${module_id}/configure-module    {${BASE_CONFIG},"deploy":"enabled"}
    ${rc} =    Execute Command    runagent -m ${module_id} podman exec glpi-app sh -c 'test -f /var/glpi/marketplace/glpiinventory/ci-hand-made && test ! -e /var/glpi/marketplace/glpiinventory/.ns8-version'
    ...    return_rc=True  return_stdout=False
    Should Be Equal As Integers    ${rc}  0    the plugin installed by hand was replaced

Check an instance from before these settings stays unmanaged
    # An updated, restored or cloned instance has a host but no agent settings yet
    ${rc} =    Execute Command    runagent -m ${module_id} python3 -c 'import agent; [agent.unset_env(k) for k in ("INVENTORY", "INVENTORY_AUTH", "DEPLOY")]'
    ...    return_rc=True  return_stdout=False
    Should Be Equal As Integers    ${rc}  0
    Run task    module/${module_id}/configure-module    {${BASE_CONFIG}}
    ${config} =    Run task    module/${module_id}/get-configuration    {}
    Should Be Equal    ${config['inventory']}    unmanaged
    Should Be Equal    ${config['deploy']}    unmanaged
