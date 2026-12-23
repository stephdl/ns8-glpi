*** Settings ***
Library    SSHLibrary
Resource    glpi.resource
Suite Setup       Save the smarthost and start a mail server
Suite Teardown    Put the smarthost back and stop the mail server

*** Variables ***
${MAIL_FROM}         glpi-ci@ns8-ci.test
${MAIL_TO}           glpi-ci-admin@ns8-ci.test
${SINK_PORT}         10587
${SINK_USER}         glpi-ci
${SINK_PASSWORD}     Ci-Smtp-2026
${SINK_UNIT}         glpi-ci-smtp
# The cluster smarthost of the node, kept on the node so its password never reaches the test log
${SAVED_SMARTHOST}   /root/glpi-ci-smarthost.json
${SINK_SCRIPT}       /root/glpi-ci-smtp/smtp_sink.py
${SINK_OUTPUT}       /root/glpi-ci-smtp/mail.txt
${followed}          ${FALSE}

*** Keywords ***
Save the smarthost and start a mail server
    # A copy left by a killed run holds the real smarthost only while the node still has the test one.
    # Any other smarthost is newer than the copy, so it is saved again.
    # set-smarthost refuses an empty host even when disabled, and localhost disabled means no smarthost too
    ${rc} =    Execute Command
    ...    if test -e ${SAVED_SMARTHOST} && api-cli run cluster/get-smarthost --data '{}' 2> /dev/null | jq -e '.host == "127.0.0.1" and .port == ${SINK_PORT}' > /dev/null 2>&1; then true; else (set -o pipefail; umask 077; api-cli run cluster/get-smarthost --data '{}' | jq 'if .host == "" then .host = "localhost" | .enabled = false else . end' > ${SAVED_SMARTHOST}.tmp && mv ${SAVED_SMARTHOST}.tmp ${SAVED_SMARTHOST}); fi
    ...    return_rc=True  return_stdout=False
    Should Be Equal As Integers    ${rc}  0    the cluster smarthost could not be saved
    Run task    module/${module_id}/configure-module
    ...    {"host":"${TEST_HOST}","lets_encrypt":false,"user_domain":"","admin_group":"","ldap_sync":false,"mail_from":"${MAIL_FROM}","language":"en_GB"}
    Execute Command    systemctl stop ${SINK_UNIT}.service
    Execute Command    mkdir -p -m 0700 /root/glpi-ci-smtp && rm -f /root/glpi-ci-smtp/mail.txt
    Put File    ${CURDIR}/smtp_sink.py    ${SINK_SCRIPT}
    ${rc} =    Execute Command
    ...    systemd-run --unit=${SINK_UNIT} --collect /usr/bin/python3 ${SINK_SCRIPT} ${SINK_PORT} ${SINK_USER} ${SINK_PASSWORD} ${SINK_OUTPUT}
    ...    return_rc=True  return_stdout=False
    Should Be Equal As Integers    ${rc}  0
    # set-smarthost logs in to the server to validate it
    Wait Until Keyword Succeeds    10 times    1 second    The mail server listens

The mail server listens
    ${rc} =    Execute Command    ss -ltn | grep -q ':${SINK_PORT} '
    ...    return_rc=True  return_stdout=False
    Should Be Equal As Integers    ${rc}  0

Put the smarthost back and stop the mail server
    # Before the restore, so the event of the restore is the last one to apply the mail settings
    Run Keyword And Continue On Failure    Run task    module/${module_id}/configure-module    {${BASE_CONFIG}}
    # set-smarthost logs in to an enabled server first, and a busy server may refuse it for a while.
    # Output and errors may carry the saved password: only the exit code is read.
    ${rc} =    Execute Command
    ...    test ! -e ${SAVED_SMARTHOST} || (for try in 1 2 3; do if api-cli run cluster/set-smarthost --data - < ${SAVED_SMARTHOST} > /dev/null 2>&1; then rm -f /root/glpi-ci-smarthost.json; exit 0; fi; sleep 10; done; exit 1)
    ...    return_rc=True  return_stdout=False
    Should Be Equal As Integers    ${rc}  0
    ...    the smarthost was not put back: on the node, run "api-cli run cluster/set-smarthost --data - < ${SAVED_SMARTHOST}", then delete ${SAVED_SMARTHOST}
    Execute Command    systemctl stop ${SINK_UNIT}.service
    Execute Command    rm -f /root/glpi-ci-smtp/smtp_sink.py /root/glpi-ci-smtp/mail.txt /root/glpi-ci-smarthost.json.tmp && rmdir /root/glpi-ci-smtp

Set the test smarthost
    [Arguments]    ${enabled}
    Run task    cluster/set-smarthost
    ...    {"host":"127.0.0.1","port":${SINK_PORT},"username":"${SINK_USER}","password":"${SINK_PASSWORD}","enabled":${enabled},"encrypt_smtp":"none","tls_verify":false}

GLPI mail settings
    # smtp_passwd stays out: GLPI stores it encrypted and it is not needed here
    ${output} =    GLPI php    echo json_encode(Config::getConfigurationValues("core", ["smtp_host", "smtp_port", "smtp_username", "use_notifications", "notifications_mailing"]));
    ${settings} =    Evaluate    json.loads($output)    modules=json
    RETURN    ${settings}

GLPI mail settings are
    [Arguments]    ${notifications}    ${host}=${None}
    ${settings} =    GLPI mail settings
    Should Be Equal As Strings    ${settings['use_notifications']}    ${notifications}
    Should Be Equal As Strings    ${settings['notifications_mailing']}    ${notifications}
    IF    $host is not None
        Should Be Equal    ${settings['smtp_host']}    ${host}
        Should Be Equal As Strings    ${settings['smtp_port']}    ${SINK_PORT}
        Should Be Equal    ${settings['smtp_username']}    ${SINK_USER}
    END

GLPI follows the test smarthost
    # Without it, GLPI may still hold the real smarthost, and the cases below would prove nothing or use it
    Should Be True    ${followed}    GLPI did not follow the test smarthost

*** Test Cases ***
Check GLPI follows a new smarthost
    # A reused node may already hold the test server, and the check below would pass without the event
    ${settings} =    GLPI mail settings
    Should Not Be True    $settings['smtp_host'] == '10.0.2.2' and str($settings['smtp_port']) == $SINK_PORT
    ...    GLPI already uses the test server before the change
    Set the test smarthost    true
    # Only the smarthost-changed event reaches the module, and it runs after the task ends.
    # From inside the pod, 10.0.2.2 is the node loopback.
    Wait Until Keyword Succeeds    24 times    5 seconds    GLPI mail settings are    1    10.0.2.2
    Set Suite Variable    ${followed}    ${TRUE}

Check a GLPI notification reaches the mail server
    [Setup]    GLPI follows the test smarthost
    # The admin address is changed for this process only, the database keeps its value
    ${output} =    GLPI php    $CFG_GLPI["admin_email"] = "${MAIL_TO}"; $r = NotificationMailing::testNotification(); echo json_encode(["success" => $r["success"], "error" => $r["error"]]);
    ${result} =    Evaluate    json.loads($output)    modules=json
    Should Be True    ${result['success']}    ${result['error']}
    # The server stores a message only after a good login, so the user and the password reached GLPI
    ${mail} =    Execute Command    cat ${SINK_OUTPUT}
    Should Contain    ${mail}    MAIL FROM:<${MAIL_FROM}>    ignore_case=True
    Should Contain    ${mail}    RCPT TO:<${MAIL_TO}>    ignore_case=True
    Should Match Regexp    ${mail}    (?m)^From:.*${MAIL_FROM}

Check a disabled smarthost turns the notifications off
    [Setup]    GLPI follows the test smarthost
    Set the test smarthost    false
    Wait Until Keyword Succeeds    24 times    5 seconds    GLPI mail settings are    0
