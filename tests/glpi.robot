*** Settings ***
Library    SSHLibrary
Resource    api.resource

*** Variables ***
${ADMIN_USER}        admin
${ADMIN_PASSWORD}    Nethesis,1234
# Any resolvable-looking name: the schema demands a dot, nothing resolves it.
${TEST_HOST}         glpi.ns8-ci.test
${GLPI_PASSWORD}     Ns8,Glpi-Test1
${BASE_CONFIG}       "host":"${TEST_HOST}","lets_encrypt":false,"user_domain":"","admin_group":"","ldap_sync":false,"mail_from":"","language":"en_GB"
${SCENARIO}          install
# A real GLPI Agent: installed in this version, then updated to the next one
${AGENT_OLD}         1.20
${AGENT_NEW}         1.21
${READER_PASSWORD}   Ci,Reader-2026
# The inventory settings an admin made by hand in GLPI before this module managed them
${HAND_INVENTORY}    ["enabled_inventory", "auth_required", "basic_auth_login", "import_volume"]
# Boots the GLPI kernel in glpi-app, so the tests use its own classes. Single quotes stay out of the PHP code.
${GLPI_PHP}          podman exec glpi-app php -d display_errors=stderr -r 'require "/var/www/glpi/vendor/autoload.php"; (new Glpi\\Kernel\\Kernel())->boot();
# The rows the tests read back, written as the glpi super-admin through GLPI classes like the UI does
${FILL_DATA}         $u = new User(); $u->getFromDBbyName("glpi"); $_SESSION["glpiID"] = $u->getID(); $_SESSION["glpiname"] = "glpi"; $_SESSION["glpiactive_entity"] = 0; $_SESSION["glpiactiveentities"] = [0]; $_SESSION["glpiactiveentities_string"] = chr(39)."0".chr(39); $_SESSION["glpiactiveprofile"] = ["id" => 4, "interface" => "central"]; $pc = new Computer(); $pcid = $pc->add(["name" => "ci-update-pc", "serial" => "CI-SERIAL-42", "entities_id" => 0]); $t = new Ticket(); $tid = $t->add(["name" => "ci-update-ticket", "content" => "Ticket saved by the CI", "entities_id" => 0, "_skip_auto_assign" => true, "items_id" => ["Computer" => [$pcid]]]); $f = new ITILFollowup(); $fid = $f->add(["itemtype" => "Ticket", "items_id" => $tid, "content" => "Followup saved by the CI"]); if (!$pcid || !$tid || !$fid) { fwrite(STDERR, "add failed"); exit(1); } echo json_encode(["computer" => $pcid, "ticket" => $tid]);

*** Keywords ***
Login to cluster-admin
    New Page    https://${NODE_ADDR}/cluster-admin/
    Fill Text    text="Username"    ${ADMIN_USER}
    Click    button >> text="Continue"
    Fill Text    text="Password"    ${ADMIN_PASSWORD}
    Click    button >> text="Log in"
    Wait For Elements State    css=#main-content    visible    timeout=10s

HTTP code
    [Arguments]    ${url}    ${options}=${EMPTY}
    ${code} =    Execute Command    curl -sk ${options} -o /dev/null -w "\%{http_code}" -H "Host: ${TEST_HOST}" ${url}
    RETURN    ${code}

GLPI answers
    ${code} =    HTTP code    https://127.0.0.1/    -L
    Should Be Equal    ${code}    200

Enable the stephdl forge
    # The module is published there, not in the default NS8 repositories
    ${rc} =    Execute Command
    ...    api-cli run add-repository --data '{"name":"stephdl","url":"https://forge.de-labrusse.fr/ns8/updates/","status":true}'
    ...    return_rc=True  return_stdout=False
    Should Be Equal As Integers    ${rc}  0

GLPI php
    [Arguments]    ${code}
    ${output}  ${rc} =    Execute Command    runagent -m ${module_id} ${GLPI_PHP} ${code}'
    ...    return_rc=True
    Should Be Equal As Integers    ${rc}  0
    RETURN    ${output}

Saved data
    [Arguments]    ${pcid}    ${tid}
    ${output} =    GLPI php    $pc = new Computer(); $pc->getFromDB(${pcid}); $t = new Ticket(); $t->getFromDB(${tid}); echo json_encode([$pc->fields["name"], $pc->fields["serial"], $t->fields["name"], strip_tags(html_entity_decode($t->fields["content"])), countElementsInTable("glpi_items_tickets", ["tickets_id" => ${tid}, "itemtype" => "Computer", "items_id" => ${pcid}]), countElementsInTable("glpi_itilfollowups", ["itemtype" => "Ticket", "items_id" => ${tid}])]);
    RETURN    ${output}

Log in to GLPI
    [Arguments]    ${user}    ${password}
    # The first GET sets the session cookie that front/login.php requires
    ${page} =    Execute Command
    ...    jar=$(mktemp); curl -sk -c $jar -b $jar --resolve ${TEST_HOST}:443:127.0.0.1 https://${TEST_HOST}/ -o /dev/null; curl -sk -L -c $jar -b $jar --resolve ${TEST_HOST}:443:127.0.0.1 --data-urlencode 'login_name=${user}' --data-urlencode 'login_password=${password}' https://${TEST_HOST}/front/login.php; rm -f $jar
    RETURN    ${page}

Inventory token
    [Arguments]    ${key}
    ${output} =    Execute Command
    ...    curl -sk --resolve ${TEST_HOST}:443:127.0.0.1 https://${TEST_HOST}/api.php/token -d grant_type=client_credentials -d scope=inventory -d client_id=${key['client_id']} -d client_secret=${key['client_secret']} -w " \%{http_code}"
    RETURN    ${output}

Agent contact
    [Arguments]    ${headers}
    ${output} =    Execute Command
    ...    curl -sk --resolve ${TEST_HOST}:443:127.0.0.1 https://${TEST_HOST}/ ${headers} -H 'Content-Type: application/json' -H 'GLPI-Agent-ID: 3a1c2f9e-0000-4000-8000-000000000001' -d '{"action":"contact","deviceid":"ci-agent-2026","name":"GLPI-Agent_v1.21","installed-tasks":["inventory"],"enabled-tasks":["inventory"]}' -w " \%{http_code}"
    RETURN    ${output}

Inventory settings in GLPI
    ${output} =    GLPI php    echo json_encode(array_intersect_key(Config::getConfigurationValues("inventory"), array_flip(${HAND_INVENTORY})));
    &{settings} =    Evaluate    json.loads($output)    modules=json
    RETURN    ${settings}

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
Check if glpi is installed correctly
    # The update scenario starts from the release published in the stephdl forge,
    # and moves it to the image under test after the first checks
    IF    '${SCENARIO}' == 'update'
        Enable the stephdl forge
        ${image} =    Set Variable    glpi
    ELSE
        ${image} =    Set Variable    ${IMAGE_URL}
    END
    ${output}  ${rc} =    Execute Command    add-module ${image} 1
    ...    return_rc=True
    Should Be Equal As Integers    ${rc}  0
    &{output} =    Evaluate    ${output}
    Set Suite Variable    ${module_id}    ${output.module_id}

Check the fresh configuration
    # A fresh instance only: the install scenario covers it
    Skip If    '${SCENARIO}' == 'update'    the update scenario starts from a configured release
    ${config} =    Run task    module/${module_id}/get-configuration    {}
    Should Not Be True    ${config['admin_password_set']}

Check a missing admin password is rejected
    # A fresh instance only: the install scenario covers it
    Skip If    '${SCENARIO}' == 'update'    the update scenario starts from a configured release
    ${output} =    Run task    module/${module_id}/configure-module    {${BASE_CONFIG}}
    ...    decode_json=${FALSE}    rc_expected=2
    Should Contain    ${output}    admin_password_required

Check if glpi can be configured
    # A new install saves inventory enabled. The update scenario asks for unmanaged, so the update hook keeps the settings made by hand
    IF    '${SCENARIO}' == 'update'
        Run task    module/${module_id}/configure-module    {${BASE_CONFIG},"admin_password":"${GLPI_PASSWORD}","inventory":"unmanaged","deploy":"unmanaged"}
    ELSE
        Run task    module/${module_id}/configure-module    {${BASE_CONFIG},"admin_password":"${GLPI_PASSWORD}"}
    END
    ${config} =    Run task    module/${module_id}/get-configuration    {}
    Should Be Equal    ${config['host']}    ${TEST_HOST}
    Should Be True    ${config['admin_password_set']}
    Should Be True    ${config['route_configured']}

Check if glpi works as expected
    # The first start installs the database, so give it more time than a warm start
    Wait Until Keyword Succeeds    30 times    10 seconds    GLPI answers
    # HTTP to HTTPS redirection is always on
    ${code} =    HTTP code    http://127.0.0.1/
    Should Match Regexp    ${code}    ^30[178]$

Fill glpi with data
    # Install checks the writes on the image under test, update checks they survive it
    ${output} =    GLPI php    ${FILL_DATA}
    &{ids} =    Evaluate    json.loads($output)    modules=json
    Set Suite Variable    ${pcid}    ${ids.computer}
    Set Suite Variable    ${tid}    ${ids.ticket}
    ${data} =    Saved data    ${pcid}    ${tid}
    Set Suite Variable    ${data_before}    ${data}
    ${rc} =    Execute Command    runagent -m ${module_id} podman exec glpi-app sh -c 'echo saved-by-the-ci > /var/glpi/files/ci-update.txt'
    ...    return_rc=True  return_stdout=False
    Should Be Equal As Integers    ${rc}  0
    ${config} =    Run task    module/${module_id}/get-configuration    {}
    Set Suite Variable    ${config_before}    ${config}
    ${image} =    Execute Command    runagent -m ${module_id} printenv GLPI_IMAGE
    Set Suite Variable    ${glpi_image_before}    ${image}

Set the inventory by hand in GLPI
    # An admin may have set the inventory in GLPI on an instance the module leaves unmanaged
    Skip If    '${SCENARIO}' != 'update'    only an unmanaged instance keeps settings made by hand
    GLPI php    Config::setConfigurationValues("inventory", ["enabled_inventory" => 1, "auth_required" => "basic_auth", "basic_auth_login" => "ci-manual", "basic_auth_password" => (new GLPIKey())->encrypt("Ci-Manual-1"), "import_volume" => 0]);
    ${settings} =    Inventory settings in GLPI
    # Robot variable names ignore case: a name apart from ${HAND_INVENTORY}
    Set Suite Variable    ${inventory_before}    ${settings}

Update glpi to the image under test
    Skip If    '${SCENARIO}' != 'update'    scenario is ${SCENARIO}, nothing to update
    ${rc} =    Execute Command
    ...    api-cli run update-module --data '{"force":true,"module_url":"${IMAGE_URL}","instances":["${module_id}"]}'
    ...    return_rc=True  return_stdout=False
    Should Be Equal As Integers    ${rc}  0
    ${image} =    Execute Command    runagent -m ${module_id} printenv IMAGE_URL
    Should Be Equal    ${image}    ${IMAGE_URL}
    # A newer release in the forge than the image under test would downgrade the database schema
    ${glpi_image} =    Execute Command    runagent -m ${module_id} printenv GLPI_IMAGE
    ${newer} =    Evaluate    [int(x) for x in $glpi_image.rsplit(":", 1)[1].split(".")] >= [int(x) for x in $glpi_image_before.rsplit(":", 1)[1].split(".")]
    Should Be True    ${newer}    the stable release runs ${glpi_image_before}, newer than ${glpi_image}
    # The entrypoint migrates the database schema before Apache answers
    Wait Until Keyword Succeeds    30 times    10 seconds    GLPI answers

Check the settings survive the update
    Skip If    '${SCENARIO}' != 'update'    scenario is ${SCENARIO}, nothing to update
    ${config} =    Run task    module/${module_id}/get-configuration    {}
    # Only the keys the stable release had: a new release may add settings
    # Robot variables are not visible inside a comprehension body: map() reads them outside it
    ${changed} =    Evaluate    [k for k, old, new in zip($config_before.keys(), $config_before.values(), map($config.get, $config_before)) if old != new]
    Should Be Empty    ${changed}

Check the inventory set by hand survives the update
    Skip If    '${SCENARIO}' != 'update'    scenario is ${SCENARIO}, nothing to update
    # The instance is unmanaged because the scenario asked for it: the module must not touch what the admin set in GLPI
    ${settings} =    Inventory settings in GLPI
    Should Be Equal    ${settings}    ${inventory_before}
    Should Be Equal    ${settings['auth_required']}    basic_auth
    Should Be Equal    ${settings['basic_auth_login']}    ci-manual

Check the data is still there
    # Right after the writes in the install scenario, after the update in the other one
    ${data} =    Saved data    ${pcid}    ${tid}
    Should Be Equal    ${data}    ${data_before}
    Should Be Equal    ${data}    ["ci-update-pc","CI-SERIAL-42","ci-update-ticket","Ticket saved by the CI",1,1]
    ${output}  ${rc} =    Execute Command    runagent -m ${module_id} podman exec glpi-app cat /var/glpi/files/ci-update.txt
    ...    return_rc=True
    Should Be Equal As Integers    ${rc}  0
    Should Be Equal    ${output}    saved-by-the-ci

Check the database schema matches the new release
    Skip If    '${SCENARIO}' != 'update'    scenario is ${SCENARIO}, nothing to update
    ${output}  ${rc} =    Execute Command    runagent -m ${module_id} podman exec glpi-app php /var/www/glpi/bin/console db:is_up_to_date
    ...    return_rc=True
    Should Be Equal As Integers    ${rc}  0
    Should Contain    ${output}    The database is up to date

Check the automatic actions run from the container cron
    # The container cron runs only the external tasks: none may be left internal when it allows external.
    # watcher stays internal, as GLPI_SYSTEM_CRON does, to notice a stopped cron.
    ${output} =    GLPI php    echo json_encode([countElementsInTable("glpi_crontasks", ["mode" => CronTask::MODE_INTERNAL, "name" => ["!=", "watcher"], "allowmode" => ["&", CronTask::MODE_EXTERNAL]]), countElementsInTable("glpi_crontasks", ["name" => "queuednotification", "mode" => CronTask::MODE_EXTERNAL]), countElementsInTable("glpi_crontasks", ["name" => "watcher", "mode" => CronTask::MODE_INTERNAL])]);
    Should Be Equal    ${output}    [0,1,1]

Check an automatic action put back in internal mode stays so
    GLPI php    global $DB; $DB->update("glpi_crontasks", ["mode" => CronTask::MODE_INTERNAL], ["itemtype" => "CronTask", "name" => "temp"]);
    Run task    module/${module_id}/configure-module    {${BASE_CONFIG}}
    ${output} =    GLPI php    echo countElementsInTable("glpi_crontasks", ["itemtype" => "CronTask", "name" => "temp", "mode" => CronTask::MODE_INTERNAL]);
    GLPI php    global $DB; $DB->update("glpi_crontasks", ["mode" => CronTask::MODE_EXTERNAL], ["itemtype" => "CronTask", "name" => "temp"]);
    Should Be Equal    ${output}    1

Check a weak admin password is rejected
    ${output} =    Run task    module/${module_id}/configure-module    {${BASE_CONFIG},"admin_password":"abcdefgh"}
    ...    decode_json=${FALSE}    rc_expected=2
    Should Contain    ${output}    admin_password_too_weak

Check services are running
    ${status} =    Run task    module/${module_id}/get-status    null
    FOR    ${service}    IN    @{status['services']}
        # A oneshot unit started by its timer is inactive between runs
        IF    $service['name'] == 'glpi-ldap-sync'    CONTINUE
        Should Be True    ${service['active']}    ${service['name']} is not active
    END

Check if the default glpi password is replaced
    ${output} =    GLPI php    $u = new User(); $u->getFromDBbyName("glpi"); echo Auth::checkPassword("glpi", $u->fields["password"]) ? "default" : "changed";
    Should Be Equal    ${output}    changed

Check the admin can log in
    ${page} =    Log in to GLPI    glpi    ${GLPI_PASSWORD}
    # The logout icon is only in the menu of a logged in user
    Should Contain    ${page}    ti-logout

Check the default password cannot log in
    ${page} =    Log in to GLPI    glpi    glpi
    Should Not Contain    ${page}    ti-logout
    Should Contain    ${page}    Incorrect username or password

Check a reconfigure without password is accepted
    Run task    module/${module_id}/configure-module    {${BASE_CONFIG}}
    ${config} =    Run task    module/${module_id}/get-configuration    {}
    Should Be True    ${config['admin_password_set']}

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
    # The update command of the Agents page needs no secret
    ${output}  ${rc} =    Execute Command
    ...    curl -fsSL ${enrollment['scripts_url']}/enroll.sh | sh -s -- --update --version ${AGENT_NEW}
    ...    return_rc=True
    Should Be Equal As Integers    ${rc}  0    ${output}
    Should Contain    ${output}    GLPI Agent updated from ${AGENT_OLD} to ${AGENT_NEW}
    ${after} =    Execute Command    sha256sum /etc/glpi-agent/conf.d/ns8.cfg
    Should Be Equal    ${before}    ${after}
    Agent seen with tag    ci-real    ${AGENT_NEW}
    # A second run finds the version there and does nothing
    ${output} =    Execute Command    curl -fsSL ${enrollment['scripts_url']}/enroll.sh | sh -s -- --update --version ${AGENT_NEW}
    Should Contain    ${output}    GLPI Agent ${AGENT_NEW} is already installed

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

Take screenshots
    [Tags]    ui
    Import Library    Browser
    New Browser    chromium    headless=True
    New Context    ignoreHTTPSErrors=True
    Login to cluster-admin
    Go To    https://${NODE_ADDR}/cluster-admin/#/apps/${module_id}
    Wait For Elements State    iframe >>> h2 >> text="Status"    visible    timeout=10s
    Sleep    5s
    Take Screenshot    filename=${OUTPUT DIR}/browser/screenshot/1._Status.png
    Go To    https://${NODE_ADDR}/cluster-admin/#/apps/${module_id}?page=settings
    Wait For Elements State    iframe >>> h2 >> text="Settings"    visible    timeout=10s
    Sleep    5s
    Take Screenshot    filename=${OUTPUT DIR}/browser/screenshot/2._Settings.png
    Go To    https://${NODE_ADDR}/cluster-admin/#/apps/${module_id}?page=agents
    Wait For Elements State    iframe >>> h2 >> text="Agents"    visible    timeout=10s
    Sleep    5s
    Take Screenshot    filename=${OUTPUT DIR}/browser/screenshot/3._Agents.png
    Go To    https://${NODE_ADDR}/cluster-admin/#/apps/${module_id}?page=enrollment
    Wait For Elements State    iframe >>> h2 >> text="Enrollment"    visible    timeout=10s
    Sleep    5s
    Take Screenshot    filename=${OUTPUT DIR}/browser/screenshot/4._Enrollment.png
    Close Browser

Check if glpi is removed correctly
    ${rc} =    Execute Command    remove-module --no-preserve ${module_id}
    ...    return_rc=True  return_stdout=False
    Should Be Equal As Integers    ${rc}  0
