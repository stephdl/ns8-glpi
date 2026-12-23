*** Settings ***
Library    SSHLibrary
Resource    glpi.resource

*** Keywords ***
Enable the stephdl forge
    # The module is published there, not in the default NS8 repositories
    ${rc} =    Execute Command
    ...    api-cli run add-repository --data '{"name":"stephdl","url":"https://forge.de-labrusse.fr/ns8/updates/","status":true}'
    ...    return_rc=True  return_stdout=False
    Should Be Equal As Integers    ${rc}  0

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
    Set Global Variable    ${module_id}    ${output.module_id}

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
