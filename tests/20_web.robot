*** Settings ***
Library    SSHLibrary
Resource    glpi.resource

*** Test Cases ***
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
