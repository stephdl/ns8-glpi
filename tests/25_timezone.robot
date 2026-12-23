*** Settings ***
Library    SSHLibrary
Resource    glpi.resource
Suite Setup       Use a node zone other than UTC
Suite Teardown    Put the node zone back

*** Variables ***
# No summer time and not a whole hour from UTC, so a wrong zone cannot match by chance
${TEST_ZONE}        Asia/Kolkata
${GLOBAL_ZONE}      America/New_York
${USER_ZONE}        Asia/Tokyo
${zone_changed}     ${FALSE}
${glpi_zones}       ${None}

*** Keywords ***
Use a node zone other than UTC
    # The ticket of 15_update.robot, read before GLPI moves to another zone
    ${ticket} =    Ticket moment and date    ${tid}
    Set Suite Variable    ${moment_before}    ${ticket}[0]
    ${zone} =    Execute Command    timedatectl show -p Timezone --value
    Set Suite Variable    ${saved_zone}    ${zone}
    # A node in UTC would hide the change. The zone of any other node is left alone.
    IF    $zone in ('UTC', 'Etc/UTC')
        ${rc} =    Execute Command    timedatectl set-timezone ${TEST_ZONE}
        ...    return_rc=True    return_stdout=False
        Should Be Equal As Integers    ${rc}    0
        Set Suite Variable    ${zone_changed}    ${TRUE}
        ${zone} =    Set Variable    ${TEST_ZONE}
    END
    Set Suite Variable    ${node_zone}    ${zone}

Put the node zone back
    IF    ${zone_changed}
        ${rc} =    Execute Command    timedatectl set-timezone ${saved_zone}
        ...    return_rc=True    return_stdout=False
        Should Be Equal As Integers    ${rc}    0
        # The next suites expect GLPI in the zone the node had
        Restart the module
    END

Restart the module
    ${node_id} =    Execute Command    runagent -m ${module_id} printenv NODE_ID
    Run task    node/${node_id}/restart-module    {"module_id":"${module_id}"}    decode_json=${FALSE}
    Wait Until Keyword Succeeds    30 times    10 seconds    GLPI answers

Ticket moment and date
    [Arguments]    ${id}
    # The date columns are TIMESTAMP, so UNIX_TIMESTAMP gives the same moment in any session zone
    ${output} =    GLPI php    global $DB; $t = new Ticket(); $t->getFromDB(${id}); echo json_encode([(int) $DB->doQuery("SELECT UNIX_TIMESTAMP(date) FROM glpi_tickets WHERE id = ${id}")->fetch_row()[0], $t->fields["date"]]);
    ${ticket} =    Evaluate    json.loads($output)    modules=json
    RETURN    ${ticket}

Zones of PHP and MariaDB
    ${output} =    GLPI php    global $DB; echo json_encode([date_default_timezone_get(), $DB->doQuery("SELECT @@session.time_zone")->fetch_row()[0]], JSON_UNESCAPED_SLASHES);
    RETURN    ${output}

UTC offsets now and in six months
    [Arguments]    ${zone}=${None}
    # Six months away is in the other season of a zone with summer time
    ${offsets} =    Set Variable    t=$(($(date +%s) + 15724800)); echo "$(date +%z) $(date -d @$t +%z)"
    # An empty TZ means UTC, so the node zone is read without it
    IF    $zone is not None
        ${offsets} =    Set Variable    export TZ=${zone}; ${offsets}
    END
    ${output} =    Execute Command    ${offsets}
    RETURN    ${output}

Moment in zone
    [Arguments]    ${zone}    ${moment}    ${format}=%Y-%m-%d %H:%M:%S
    ${output} =    Execute Command    TZ=${zone} date -d @${moment} '+${format}'
    RETURN    ${output}

Ticket list seen by glpi
    # The first GET sets the session cookie that front/login.php requires
    ${page} =    Execute Command
    ...    jar=$(mktemp); curl -sk -c $jar -b $jar --resolve ${TEST_HOST}:443:127.0.0.1 https://${TEST_HOST}/ -o /dev/null; curl -sk -L -c $jar -b $jar --resolve ${TEST_HOST}:443:127.0.0.1 --data-urlencode 'login_name=glpi' --data-urlencode 'login_password=${GLPI_PASSWORD}' https://${TEST_HOST}/front/login.php -o /dev/null; curl -sk -L -c $jar -b $jar --resolve ${TEST_HOST}:443:127.0.0.1 https://${TEST_HOST}/front/ticket.php; rm -f $jar
    RETURN    ${page}

Put back the zones of GLPI
    IF    $glpi_zones is None    RETURN
    ${global} =    Evaluate    json.dumps($glpi_zones[0])    modules=json
    ${user} =    Evaluate    json.dumps($glpi_zones[1])    modules=json
    GLPI php    global $DB; Config::setConfigurationValues("core", ["timezone" => ${global}]); $DB->update("glpi_users", ["timezone" => ${user}], ["name" => "glpi"]);

*** Test Cases ***
Check a restart applies the zone of the node
    Restart the module
    ${ini} =    Execute Command    runagent -m ${module_id} cat php-timezone.ini
    ${zone} =    Evaluate    $ini.partition("=")[2].strip()
    Should Not Be Empty    ${zone}
    ${zones} =    Zones of PHP and MariaDB
    Should Be Equal    ${zones}    ["${zone}","${zone}"]
    # An alias such as Europe/Amsterdam is written as the zone it links to, so only the test zone has a known name
    IF    ${zone_changed}
        Should Be Equal    ${zone}    ${node_zone}
    ELSE
        ${expected} =    UTC offsets now and in six months
        ${offsets} =    UTC offsets now and in six months    ${zone}
        Should Be Equal    ${offsets}    ${expected}    ${zone} does not follow the clock of the node
    END

Check a new ticket shows the local time
    ${output} =    GLPI php    ${AS_GLPI_ADMIN} $t = new Ticket(); $id = $t->add(["name" => "ci-timezone-ticket", "content" => "Ticket saved in the node zone", "entities_id" => 0, "_skip_auto_assign" => true]); if (!$id) { fwrite(STDERR, "add failed"); exit(1); } $t->getFromDB($id); echo $t->fields["date"];
    # date reads the shown time in the zone of the node
    ${shown} =    Execute Command    date -d '${output}' +%s
    ${now} =    Execute Command    date +%s
    ${gap} =    Evaluate    abs(int($now) - int($shown))
    Should Be True    ${gap} <= 120    the ticket shows ${output}, ${gap} seconds away from the time of the node

Check an older ticket shows the same moment
    ${ticket} =    Ticket moment and date    ${tid}
    Should Be Equal As Integers    ${ticket}[0]    ${moment_before}
    ${expected} =    Moment in zone    ${node_zone}    ${moment_before}
    Should Be Equal    ${ticket}[1]    ${expected}

Check a zone chosen in GLPI wins
    ${output} =    GLPI php    $u = new User(); $u->getFromDBbyName("glpi"); echo json_encode([Config::getConfigurationValues("core", ["timezone"])["timezone"] ?? null, $u->fields["timezone"]]);
    ${zones} =    Evaluate    json.loads($output)    modules=json
    Set Test Variable    ${glpi_zones}    ${zones}
    GLPI php    Config::setConfigurationValues("core", ["timezone" => "${GLOBAL_ZONE}"]);
    ${page} =    Ticket list seen by glpi
    ${expected} =    Moment in zone    ${GLOBAL_ZONE}    ${moment_before}    %Y-%m-%d %H:%M
    Should Contain    ${page}    >${expected}<    the global zone of GLPI is not applied
    # The zone of the user wins over the global one
    GLPI php    global $DB; $DB->update("glpi_users", ["timezone" => "${USER_ZONE}"], ["name" => "glpi"]);
    ${page} =    Ticket list seen by glpi
    ${expected} =    Moment in zone    ${USER_ZONE}    ${moment_before}    %Y-%m-%d %H:%M
    Should Contain    ${page}    >${expected}<    the zone of the user is not applied
    [Teardown]    Put back the zones of GLPI

Check GLPI starts in UTC without a node zone
    Skip If    not ${zone_changed}    the setup left the zone of this node alone, so its file stays in place
    ${rc} =    Execute Command    mv /etc/localtime /etc/localtime.ci-moved
    ...    return_rc=True    return_stdout=False
    Should Be Equal As Integers    ${rc}    0
    Restart the module
    ${ini} =    Execute Command    runagent -m ${module_id} cat php-timezone.ini
    Should Be Equal    ${ini}    date.timezone = UTC
    ${zones} =    Zones of PHP and MariaDB
    Should Be Equal    ${zones}    ["UTC","UTC"]
    [Teardown]    Execute Command    test ! -e /etc/localtime.ci-moved || mv /etc/localtime.ci-moved /etc/localtime
