*** Settings ***
Library    SSHLibrary
Resource    glpi.resource

*** Variables ***
# The inventory settings an admin made by hand in GLPI before this module managed them
${HAND_INVENTORY}    ["enabled_inventory", "auth_required", "basic_auth_login", "import_volume"]
# The rows the tests read back, written as the glpi super-admin through GLPI classes like the UI does
${FILL_DATA}         $u = new User(); $u->getFromDBbyName("glpi"); $_SESSION["glpiID"] = $u->getID(); $_SESSION["glpiname"] = "glpi"; $_SESSION["glpiactive_entity"] = 0; $_SESSION["glpiactiveentities"] = [0]; $_SESSION["glpiactiveentities_string"] = chr(39)."0".chr(39); $_SESSION["glpiactiveprofile"] = ["id" => 4, "interface" => "central"]; $pc = new Computer(); $pcid = $pc->add(["name" => "ci-update-pc", "serial" => "CI-SERIAL-42", "entities_id" => 0]); $t = new Ticket(); $tid = $t->add(["name" => "ci-update-ticket", "content" => "Ticket saved by the CI", "entities_id" => 0, "_skip_auto_assign" => true, "items_id" => ["Computer" => [$pcid]]]); $f = new ITILFollowup(); $fid = $f->add(["itemtype" => "Ticket", "items_id" => $tid, "content" => "Followup saved by the CI"]); if (!$pcid || !$tid || !$fid) { fwrite(STDERR, "add failed"); exit(1); } echo json_encode(["computer" => $pcid, "ticket" => $tid]);

*** Keywords ***
Inventory settings in GLPI
    ${output} =    GLPI php    echo json_encode(array_intersect_key(Config::getConfigurationValues("inventory"), array_flip(${HAND_INVENTORY})));
    &{settings} =    Evaluate    json.loads($output)    modules=json
    RETURN    ${settings}

*** Test Cases ***
# Fill glpi with data and Check the data is still there run in both scenarios, the others only in the update one
Fill glpi with data
    # Install checks the writes on the image under test, update checks they survive it
    ${output} =    GLPI php    ${FILL_DATA}
    &{ids} =    Evaluate    json.loads($output)    modules=json
    Set Global Variable    ${pcid}    ${ids.computer}
    Set Global Variable    ${tid}    ${ids.ticket}
    ${data} =    Saved data    ${pcid}    ${tid}
    Set Global Variable    ${data_before}    ${data}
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
