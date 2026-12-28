*** Settings ***
Documentation    Login with a user domain. An OpenLDAP domain made for this suite holds two users:
...              ci-admin, put in "domain admins" by the provisioning, and ci-plain.
Library    SSHLibrary
Resource    glpi.resource
Suite Teardown    Remove the OpenLDAP domain

*** Variables ***
# A domain owned by this suite, so the test never changes users of a real one
${LDAP_DOMAIN}       ldap.glpi-ci.test
${LDAP_PASSWORD}     Ci,Ldap-Pass1
${ADMIN_GROUP}       domain admins
${RENAMED}           CI Admin Renamed
${ldap_id}           ${EMPTY}

*** Keywords ***
Profiles of
    [Arguments]    ${user}
    ${output} =    GLPI php    $u = new User(); $u->getFromDBbyName("${user}"); $n = array_map(fn($p) => Dropdown::getDropdownName("glpi_profiles", $p), array_values(Profile_User::getUserProfiles($u->getID()))); sort($n); echo json_encode($n);
    RETURN    ${output}

User state of
    [Arguments]    ${user}
    ${output} =    GLPI php    $u = new User(); $u->getFromDBbyName("${user}"); echo json_encode([$u->fields["realname"], (int) $u->fields["is_active"]]);
    RETURN    ${output}

Active profile is
    [Arguments]    ${page}    ${profile}
    # The user menu prints the session profile right above the entity. The profile list lower down names every profile.
    Should Match Regexp    ${page}    <div>${profile}</div>\\s*<div class="mt-1 small text-muted-menu"

Domain user answers
    Run task    cluster/get-domain-user    {"domain":"${LDAP_DOMAIN}","user":"ci-admin"}

Domain is listed
    [Arguments]    ${expected}
    ${config} =    Run task    module/${module_id}/get-configuration    {}
    ${listed} =    Evaluate    $LDAP_DOMAIN in $config['user_domains_list']
    Should Be Equal    ${listed}    ${expected}

Remove the OpenLDAP domain
    # Settings first: the domain must leave GLPI before its provider goes
    Run task    module/${module_id}/configure-module    {${BASE_CONFIG}}
    IF    $ldap_id
        ${rc} =    Execute Command    remove-module --no-preserve ${ldap_id}
        ...    return_rc=True  return_stdout=False
        Should Be Equal As Integers    ${rc}  0
        # 40_backup_restore compares the whole configuration, this list included
        Wait Until Keyword Succeeds    30 times    5 seconds    Domain is listed    ${FALSE}
    END

Create the OpenLDAP domain
    ${response} =    Run task    cluster/add-internal-provider    {"image":"openldap","node":1}
    # Saved at once, so the teardown removes the provider even if a later step fails
    Set Suite Variable    ${ldap_id}    ${response['module_id']}
    Run task    module/${ldap_id}/configure-module
    ...    {"domain":"${LDAP_DOMAIN}","admuser":"ci-admin","admpass":"${LDAP_PASSWORD}","provision":"new-domain"}

The domain settings are kept in
    [Arguments]    ${id}
    ${config} =    Run task    module/${id}/get-configuration    {}
    Should Be Equal    ${config['user_domain']}    ${LDAP_DOMAIN}
    Should Be Equal    ${config['admin_group']}    ${ADMIN_GROUP}
    Should Be True    ${config['ldap_sync']}

The domain user logs in
    ${page} =    Log in to GLPI    ci-admin    ${LDAP_PASSWORD}
    Should Contain    ${page}    ti-logout

*** Test Cases ***
Set an OpenLDAP domain in GLPI
    Create the OpenLDAP domain
    Run task    module/${ldap_id}/add-user
    ...    {"user":"ci-plain","display_name":"CI Plain","password":"${LDAP_PASSWORD}"}
    # The domain is listed before the LDAP proxy has a port for it. GLPI would then get no
    # server and turn the LDAP login off without an error. This request uses the same proxy.
    Wait Until Keyword Succeeds    30 times    5 seconds    Domain user answers
    Domain is listed    ${TRUE}
    Run task    module/${module_id}/configure-module
    ...    {"host":"${TEST_HOST}","lets_encrypt":false,"user_domain":"${LDAP_DOMAIN}","admin_group":"${ADMIN_GROUP}","ldap_sync":false,"mail_from":"","language":"en_GB"}
    ${config} =    Run task    module/${module_id}/get-configuration    {}
    Should Be Equal    ${config['user_domain']}    ${LDAP_DOMAIN}

Check an admin group member gets Super-Admin
    ${page} =    Log in to GLPI    ci-admin    ${LDAP_PASSWORD}
    Should Contain    ${page}    ti-logout
    # The default Root rule gives Self-Service to every LDAP user, the module rule adds Super-Admin
    ${profiles} =    Profiles of    ci-admin
    Should Be Equal    ${profiles}    ["Self-Service","Super-Admin"]
    Active profile is    ${page}    Super-Admin

Check a plain user gets Self-Service only
    ${page} =    Log in to GLPI    ci-plain    ${LDAP_PASSWORD}
    Should Contain    ${page}    ti-logout
    ${profiles} =    Profiles of    ci-plain
    Should Be Equal    ${profiles}    ["Self-Service"]
    Active profile is    ${page}    Self-Service

Check a wrong domain password is refused
    ${page} =    Log in to GLPI    ci-plain    Wrong,Pass-123
    Should Not Contain    ${page}    ti-logout
    Should Contain    ${page}    Incorrect username or password

Check the synchronization renames and disables users
    ${state} =    User state of    ci-plain
    Should Be Equal    ${state}    ["CI Plain",1]
    Run task    module/${ldap_id}/alter-user    {"user":"ci-admin","display_name":"${RENAMED}"}
    Run task    module/${ldap_id}/remove-user    {"user":"ci-plain"}
    # A oneshot unit: the command returns when the synchronization is over
    ${output}  ${rc} =    Execute Command    runagent -m ${module_id} systemctl --user start glpi-ldap-sync.service
    ...    return_rc=True  return_stderr=True  return_stdout=False
    Should Be Equal As Integers    ${rc}  0    ${output}
    # The exit code alone proves little: read what the synchronization wrote
    ${state} =    User state of    ci-admin
    Should Be Equal    ${state}    ["${RENAMED}",1]
    ${state} =    User state of    ci-plain
    Should Be Equal    ${state}    ["CI Plain",0]

Check only local accounts log in without a user domain
    # Runs while the provider still exists, so a refusal cannot come from a missing server
    Run task    module/${module_id}/configure-module    {${BASE_CONFIG}}
    ${page} =    Log in to GLPI    ci-admin    ${LDAP_PASSWORD}
    Should Not Contain    ${page}    ti-logout
    Should Contain    ${page}    Incorrect username or password
    ${page} =    Log in to GLPI    glpi    ${GLPI_PASSWORD}
    Should Contain    ${page}    ti-logout

Move the instance without its user domain
    Run task    module/${module_id}/configure-module
    ...    {"host":"${TEST_HOST}","lets_encrypt":false,"user_domain":"${LDAP_DOMAIN}","admin_group":"${ADMIN_GROUP}","ldap_sync":true,"mail_from":"","language":"en_GB"}
    ${rc} =    Execute Command    remove-module --no-preserve ${ldap_id}
    ...    return_rc=True  return_stdout=False
    Should Be Equal As Integers    ${rc}  0
    Set Suite Variable    ${ldap_id}    ${EMPTY}
    Wait Until Keyword Succeeds    30 times    5 seconds    Domain is listed    ${FALSE}
    ${out} =    Run task    cluster/clone-module    {"module":"${module_id}","node":1,"replace":true}
    # At once, so a failure below never leaves the next suites on a removed instance
    Set Global Variable    ${module_id}    ${out}[module_id]
    Wait Until Keyword Succeeds    30 times    10 seconds    GLPI answers
    The domain settings are kept in    ${module_id}
    ${page} =    Log in to GLPI    glpi    ${GLPI_PASSWORD}
    Should Contain    ${page}    ti-logout

Check a save keeps the missing domain and refuses an unknown one
    Run task    module/${module_id}/configure-module
    ...    {"host":"${TEST_HOST}","lets_encrypt":false,"user_domain":"${LDAP_DOMAIN}","admin_group":"${ADMIN_GROUP}","ldap_sync":true,"mail_from":"","language":"fr_FR"}
    The domain settings are kept in    ${module_id}
    ${output} =    Run task    module/${module_id}/configure-module
    ...    {"host":"${TEST_HOST}","lets_encrypt":false,"user_domain":"unknown.glpi-ci.test","admin_group":"","ldap_sync":false,"mail_from":"","language":"en_GB"}
    ...    decode_json=${FALSE}    rc_expected=2
    Should Contain    ${output}    user_domain_not_found

Check the login works again when the domain comes back
    Create the OpenLDAP domain
    # Nothing is saved in Settings: the event of the provider is enough
    Wait Until Keyword Succeeds    30 times    5 seconds    The domain user logs in
    ${bound} =    Execute Command    redis-cli hget cluster/module_domains ${module_id}
    Should Be Equal    ${bound.strip()}    ${LDAP_DOMAIN}
