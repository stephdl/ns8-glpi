*** Settings ***
Library    SSHLibrary
Resource    api.resource

*** Variables ***
# Any resolvable-looking name: the schema demands a dot, nothing resolves it.
${TEST_HOST}         glpi.ns8-ci.test
${GLPI_PASSWORD}     Ns8,Glpi-Test1
${BASE_CONFIG}       "host":"${TEST_HOST}","lets_encrypt":false,"user_domain":"","admin_group":"","ldap_sync":false,"mail_from":"","language":"en_GB"
${SCENARIO}          install
# Boots the GLPI kernel in glpi-app, so the tests use its own classes. Single quotes stay out of the PHP code.
${GLPI_PHP}          podman exec glpi-app php -d display_errors=stderr -r 'require "/var/www/glpi/vendor/autoload.php"; (new Glpi\\Kernel\\Kernel())->boot();
# Puts GLPI_PHP code in the session of the glpi super-admin, so the writes run through GLPI classes like the UI does
${AS_GLPI_ADMIN}     $u = new User(); $u->getFromDBbyName("glpi"); $_SESSION["glpiID"] = $u->getID(); $_SESSION["glpiname"] = "glpi"; $_SESSION["glpiactive_entity"] = 0; $_SESSION["glpiactiveentities"] = [0]; $_SESSION["glpiactiveentities_string"] = chr(39)."0".chr(39); $_SESSION["glpiactiveprofile"] = ["id" => 4, "interface" => "central"];

*** Keywords ***
HTTP code
    [Arguments]    ${url}    ${options}=${EMPTY}    ${host}=${TEST_HOST}
    ${code} =    Execute Command    curl -sk ${options} -o /dev/null -w "\%{http_code}" -H "Host: ${host}" ${url}
    RETURN    ${code}

GLPI answers
    [Arguments]    ${host}=${TEST_HOST}
    ${code} =    HTTP code    https://127.0.0.1/    -L    ${host}
    Should Be Equal    ${code}    200

GLPI php
    [Arguments]    ${code}    ${id}=${module_id}
    ${output}  ${rc} =    Execute Command    runagent -m ${id} ${GLPI_PHP} ${code}'
    ...    return_rc=True
    Should Be Equal As Integers    ${rc}  0
    RETURN    ${output}

Saved data
    [Arguments]    ${pcid}    ${tid}    ${id}=${module_id}
    ${output} =    GLPI php    $pc = new Computer(); $pc->getFromDB(${pcid}); $t = new Ticket(); $t->getFromDB(${tid}); echo json_encode([$pc->fields["name"], $pc->fields["serial"], $t->fields["name"], strip_tags(html_entity_decode($t->fields["content"])), countElementsInTable("glpi_items_tickets", ["tickets_id" => ${tid}, "itemtype" => "Computer", "items_id" => ${pcid}]), countElementsInTable("glpi_itilfollowups", ["itemtype" => "Ticket", "items_id" => ${tid}])]);    ${id}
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
