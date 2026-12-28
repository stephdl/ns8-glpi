*** Settings ***
Library    SSHLibrary
Library    Collections
Resource    glpi.resource

*** Variables ***
${COPY_HOST}         glpi-copy.ns8-ci.test
${MAIL_FROM}         glpi-ci@ns8-ci.test
${restored}          ${FALSE}
${copy_id}           ${EMPTY}
${clone_id}          ${EMPTY}
${backup_key}        ${None}
${repository_created}    ${FALSE}
${fresh_id}          ${EMPTY}
${fresh_snapshot}    ${EMPTY}
@{backup_ids}
# Document needs a logged in user and an active entity
${DOC_SESSION}       $u = new User(); $u->getFromDBbyName("glpi"); $_SESSION["glpiID"] = $u->getID(); $_SESSION["glpiname"] = "glpi"; $_SESSION["glpiactive_entity"] = 0; $_SESSION["glpiactiveentities"] = [0]; $_SESSION["glpiactiveentities_string"] = chr(39)."0".chr(39); $_SESSION["glpiactiveprofile"] = ["id" => 4, "interface" => "central"];
${DOC_CONTENT}       document-in-the-backup
${MARKER}            ci-left-out.txt
# The folders the backup leaves out, as the GLPI container sees them
@{LEFT_OUT}          /var/glpi/files/_cache    /var/glpi/files/_sessions    /var/glpi/files/_tmp    /var/glpi/logs

*** Keywords ***
Add a backup of
    [Arguments]    ${id}
    # A restore gives the instance a new id, so each backup names the current one.
    # run-backup skips a disabled backup, so enable it on a far schedule.
    ${bid} =    Run task    cluster/add-backup
    ...    {"name":"glpi-test","instances":["${id}"],"repository":"${repository}","schedule":"*-12-31 03:17:00","retention":5,"enabled":true}
    Append To List    ${backup_ids}    ${bid}
    RETURN    ${bid}

Back up the instance
    [Arguments]    ${id}
    ${uuid} =    Execute Command    runagent -m ${id} printenv MODULE_UUID
    ${bid} =    Add a backup of    ${id}
    ${before} =    Run task    cluster/read-backup-snapshots
    ...    {"repository":"${repository}","path":"glpi/${uuid}"}    rc_expected=${None}
    Run task    cluster/run-backup    {"id":${bid}}
    ${snapshots} =    Run task    cluster/read-backup-snapshots
    ...    {"repository":"${repository}","path":"glpi/${uuid}"}
    ${latest} =    Evaluate    max($snapshots, key=lambda s: s['timestamp'])
    ${known} =    Evaluate    [s['id'] for s in $before] if isinstance($before, list) else []
    Should Not Contain    ${known}    ${latest}[id]    the backup made no new snapshot
    RETURN    ${latest}[id]

Restore the snapshot
    [Arguments]    ${snapshot}    ${replace}    ${uuid}=${module_uuid}
    ${out} =    Run task    cluster/restore-module
    ...    {"repository":"${repository}","path":"glpi/${uuid}","snapshot":"${snapshot}","node":1,"replace":${replace}}
    RETURN    ${out}[module_id]    ${out}[module_uuid]

The restore in place has run
    # Without it the checks below would pass against the old instance
    Should Be True    ${restored}    the restore in place did not complete

The copy exists
    Should Not Be Empty    ${copy_id}    the restore next to the source did not complete

The never configured backup exists
    Should Not Be Empty    ${fresh_snapshot}    the never configured instance has no backup

Saved document
    [Arguments]    ${doc}    ${id}=${module_id}
    ${output} =    GLPI php    $d = new Document(); if (!$d->getFromDB(${doc})) { fwrite(STDERR, "no document ${doc}"); exit(1); } echo file_get_contents(GLPI_DOC_DIR . "/" . $d->fields["filepath"]);    ${id}
    RETURN    ${output}

The restored data is complete in
    [Arguments]    ${id}
    ${data} =    Saved data    ${pcid}    ${tid}    ${id}
    Should Be Equal    ${data}    ${data_before}
    ${output}  ${rc} =    Execute Command    runagent -m ${id} podman exec glpi-app cat /var/glpi/files/ci-update.txt
    ...    return_rc=True
    Should Be Equal As Integers    ${rc}  0
    Should Be Equal    ${output}    saved-by-the-ci
    ${content} =    Saved document    ${doc_id}    ${id}
    Should Be Equal    ${content}    ${DOC_CONTENT}
    FOR    ${dir}    IN    @{LEFT_OUT}
        # GLPI does not start without these folders
        ${rc} =    Execute Command    runagent -m ${id} podman exec glpi-app test -d ${dir}
        ...    return_rc=True    return_stdout=False
        Should Be Equal As Integers    ${rc}    0    ${dir} is missing after the restore
        # A failed podman exec gives another code than 1, so it never passes as a missing file
        ${rc} =    Execute Command    runagent -m ${id} podman exec glpi-app test -e ${dir}/${MARKER}
        ...    return_rc=True    return_stdout=False
        Should Be Equal As Integers    ${rc}    1    ${dir}/${MARKER} came back with the restore
    END

Start GLPI again
    Execute Command    runagent -m ${module_id} systemctl --user start glpi.service mariadb-app.service glpi-app.service
    Wait Until Keyword Succeeds    30 times    10 seconds    GLPI answers

*** Test Cases ***
Prepare the data to restore
    # A setting that is not a default shows the settings came back.
    # The instance left by the agent tests is unmanaged: the key needs the inventory on.
    Run task    module/${module_id}/configure-module
    ...    {"host":"${TEST_HOST}","lets_encrypt":false,"user_domain":"","admin_group":"","ldap_sync":false,"mail_from":"${MAIL_FROM}","language":"en_GB","inventory":"enabled","inventory_auth":"client_credentials"}
    ${key} =    Run task    module/${module_id}/add-enrollment-key    {"name":"ci-backup"}
    Set Suite Variable    ${backup_key}    ${key}
    ${output} =    Inventory token    ${key}
    Should End With    ${output}    200
    ${config} =    Run task    module/${module_id}/get-configuration    {}
    Should Be Equal    ${config['mail_from']}    ${MAIL_FROM}
    Set Suite Variable    ${config_before_backup}    ${config}
    ${uuid} =    Execute Command    runagent -m ${module_id} printenv MODULE_UUID
    Should Not Be Empty    ${uuid}
    Set Suite Variable    ${module_uuid}    ${uuid}
    # A document added from _tmp, as a form upload does, must survive without _tmp
    ${rc} =    Execute Command    runagent -m ${module_id} podman exec glpi-app sh -c 'echo ${DOC_CONTENT} > /var/glpi/files/_tmp/ci-backup.txt'
    ...    return_rc=True    return_stdout=False
    Should Be Equal As Integers    ${rc}    0
    ${doc} =    GLPI php    ${DOC_SESSION} $d = new Document(); $id = $d->add(["name" => "ci-backup-document", "entities_id" => 0, "_filename" => ["ci-backup.txt"]]); if (!$id) { fwrite(STDERR, "add failed"); exit(1); } echo $id;
    Set Suite Variable    ${doc_id}    ${doc}
    ${content} =    Saved document    ${doc_id}
    Should Be Equal    ${content}    ${DOC_CONTENT}
    FOR    ${dir}    IN    @{LEFT_OUT}
        ${rc} =    Execute Command    runagent -m ${module_id} podman exec glpi-app sh -c 'echo left-out > ${dir}/${MARKER} && test -f ${dir}/${MARKER}'
        ...    return_rc=True    return_stdout=False
        Should Be Equal As Integers    ${rc}    0    no marker in ${dir}
    END

Use the node local backup repository
    # A repository URL must be unique: reuse the node's one if it exists.
    ${ip} =    Execute Command    redis-cli hget node/1/vpn ip_address
    ${url} =    Set Variable    webdav:http://${ip.strip()}:4694
    ${repos} =    Run task    cluster/list-backup-repositories    {}
    ${found} =    Evaluate    [r['id'] for r in $repos['repositories'] if r['url'] == $url]
    IF    ${found}
        Set Suite Variable    ${repository}    ${found}[0]
    ELSE
        ${out} =    Run task    cluster/add-backup-repository
        ...    {"provider":"cluster","name":"glpi-test","url":"${url}","password":"","parameters":{}}
        Set Suite Variable    ${repository}    ${out}[id]
        Set Suite Variable    ${repository_created}    ${TRUE}
    END

Back up the configured instance
    ${snapshot} =    Back up the instance    ${module_id}
    Set Suite Variable    ${snapshot}

Restore the backup in place
    ${old_id} =    Set Variable    ${module_id}
    ${new_id}    ${new_uuid} =    Restore the snapshot    ${snapshot}    true
    Should Be Equal    ${new_uuid}    ${module_uuid}
    Should Not Be Equal    ${new_id}    ${old_id}
    # At once, so a failure below never leaves the next suites on a removed instance
    Set Global Variable    ${module_id}    ${new_id}
    ${rc} =    Execute Command    runagent -m ${old_id} true
    ...    return_rc=True    return_stdout=False
    Should Not Be Equal As Integers    ${rc}    0    ${old_id} must be gone after a restore in place
    # The host name gives 502 for a few seconds while Traefik loads the new route
    Wait Until Keyword Succeeds    30 times    10 seconds    GLPI answers
    Set Suite Variable    ${restored}    ${TRUE}

Check the restored instance has its data
    [Setup]    The restore in place has run
    The restored data is complete in    ${module_id}

Check the restored instance has its settings
    [Setup]    The restore in place has run
    ${config} =    Run task    module/${module_id}/get-configuration    {}
    Should Be Equal    ${config}    ${config_before_backup}
    Should Not Be True    ${config['lets_encrypt']}

Check the glpi password works after the restore
    [Setup]    The restore in place has run
    ${page} =    Log in to GLPI    glpi    ${GLPI_PASSWORD}
    Should Contain    ${page}    ti-logout

Check an enrollment key works after the restore
    [Setup]    The restore in place has run
    # The secret is encrypted in the database: only the restored GLPI key files can read it
    ${output} =    Inventory token    ${backup_key}
    Should End With    ${output}    200

Restore the backup next to its source
    ${new_id}    ${new_uuid} =    Restore the snapshot    ${snapshot}    false
    Should Not Be Equal    ${new_id}    ${module_id}
    Should Not Be Equal    ${new_uuid}    ${module_uuid}
    Set Suite Variable    ${copy_id}    ${new_id}
    ${rc} =    Execute Command    runagent -m ${module_id} systemctl --user is-active glpi.service
    ...    return_rc=True    return_stdout=False
    Should Be Equal As Integers    ${rc}    0    the source must keep running
    ${config} =    Run task    module/${copy_id}/get-configuration    {}
    Should Be Equal    ${config['host']}    ${TEST_HOST}
    Should Be True    ${config['route_configured']}
    Should Not Be True    ${config['lets_encrypt']}

Check the copy has its data
    [Setup]    The copy exists
    # Two routes share the host name here: reach the copy through its container only
    Wait Until Keyword Succeeds    30 times    10 seconds    Saved data    ${pcid}    ${tid}    ${copy_id}
    The restored data is complete in    ${copy_id}

Give the copy a new host name
    [Setup]    The copy exists
    Run task    module/${copy_id}/configure-module
    ...    {"host":"${COPY_HOST}","lets_encrypt":false,"user_domain":"","admin_group":"","ldap_sync":false,"mail_from":"${MAIL_FROM}","language":"en_GB"}
    ${config} =    Run task    module/${copy_id}/get-configuration    {}
    Should Be Equal    ${config['host']}    ${COPY_HOST}
    Wait Until Keyword Succeeds    30 times    10 seconds    GLPI answers    ${COPY_HOST}
    Wait Until Keyword Succeeds    30 times    10 seconds    GLPI answers

Clone the instance next to its running source
    [Setup]    The copy exists
    ${source} =    Run task    module/${module_id}/get-configuration    {}
    ${out} =    Run task    cluster/clone-module    {"module":"${module_id}","node":1,"replace":false}
    Set Suite Variable    ${clone_id}    ${out}[module_id]
    ${rc} =    Execute Command    runagent -m ${module_id} systemctl --user is-active glpi.service
    ...    return_rc=True    return_stdout=False
    Should Be Equal As Integers    ${rc}    0    the source must keep running
    # Same host name, login and settings, with a route of its own
    ${config} =    Run task    module/${clone_id}/get-configuration    {}
    Should Be Equal    ${config}    ${source}
    Should Be True    ${config['route_configured']}
    Should Not Be True    ${config['lets_encrypt']}
    Wait Until Keyword Succeeds    30 times    10 seconds    Saved data    ${pcid}    ${tid}    ${clone_id}
    ${data} =    Saved data    ${pcid}    ${tid}    ${clone_id}
    Should Be Equal    ${data}    ${data_before}

Remove the clone
    Skip If    '${clone_id}' == ''    no clone was made
    Should Not Be Equal    ${clone_id}    ${module_id}
    ${rc} =    Execute Command    remove-module --no-preserve ${clone_id}
    ...    return_rc=True  return_stdout=False
    Should Be Equal As Integers    ${rc}  0
    Set Suite Variable    ${clone_id}    ${EMPTY}
    Wait Until Keyword Succeeds    30 times    10 seconds    GLPI answers

Check a host name used by another instance is refused
    [Setup]    The copy exists
    ${output} =    Run task    module/${module_id}/configure-module
    ...    {"host":"${COPY_HOST}","lets_encrypt":false,"user_domain":"","admin_group":"","ldap_sync":false,"mail_from":"${MAIL_FROM}","language":"en_GB"}
    ...    decode_json=${FALSE}    rc_expected=2
    Should Contain    ${output}    domain_already_used_in_traefik

Remove the copy
    Skip If    '${copy_id}' == ''    no copy was restored
    Should Not Be Equal    ${copy_id}    ${module_id}
    ${rc} =    Execute Command    remove-module --no-preserve ${copy_id}
    ...    return_rc=True  return_stdout=False
    Should Be Equal As Integers    ${rc}  0
    Set Suite Variable    ${copy_id}    ${EMPTY}
    Wait Until Keyword Succeeds    30 times    10 seconds    GLPI answers

Check a backup fails when MariaDB is stopped
    # A backup without a fresh dump would look good and restore old or no data
    ${uuid} =    Execute Command    runagent -m ${module_id} printenv MODULE_UUID
    ${bid} =    Add a backup of    ${module_id}
    ${before} =    Run task    cluster/read-backup-snapshots
    ...    {"repository":"${repository}","path":"glpi/${uuid}"}    rc_expected=${None}
    ${start} =    Execute Command    date +%s
    # A dump left by an older run must not reach the backup
    ${rc} =    Execute Command    runagent -m ${module_id} sh -c 'echo old-dump > glpi.sql'
    ...    return_rc=True    return_stdout=False
    Should Be Equal As Integers    ${rc}    0
    # The other services are bound to MariaDB, so the whole pod stops
    ${rc} =    Execute Command    runagent -m ${module_id} systemctl --user stop mariadb-app.service
    ...    return_rc=True    return_stdout=False
    Should Be Equal As Integers    ${rc}    0
    Run task    cluster/run-backup    {"id":${bid}}    decode_json=${FALSE}    rc_expected=1
    ${rc} =    Execute Command    journalctl --no-pager --since @${start} | grep -qF 'MariaDB is not running'
    ...    return_rc=True    return_stdout=False
    Should Be Equal As Integers    ${rc}    0    the failure message is not in the journal
    ${rc} =    Execute Command    runagent -m ${module_id} sh -c 'test ! -e glpi.sql && test ! -e glpi.sql.tmp'
    ...    return_rc=True    return_stdout=False
    Should Be Equal As Integers    ${rc}    0    a dump file is left in the state folder
    ${after} =    Run task    cluster/read-backup-snapshots
    ...    {"repository":"${repository}","path":"glpi/${uuid}"}    rc_expected=${None}
    Should Be Equal    ${after}    ${before}    the failed backup changed the snapshots
    [Teardown]    Start GLPI again

Back up a never configured instance
    # A new instance has no database yet: its backup must work without a dump
    ${output}  ${rc} =    Execute Command    add-module ${IMAGE_URL} 1
    ...    return_rc=True
    Should Be Equal As Integers    ${rc}  0
    &{output} =    Evaluate    ${output}
    Set Suite Variable    ${fresh_id}    ${output.module_id}
    ${uuid} =    Execute Command    runagent -m ${fresh_id} printenv MODULE_UUID
    Should Not Be Empty    ${uuid}
    Set Suite Variable    ${fresh_uuid}    ${uuid}
    ${config} =    Run task    module/${fresh_id}/get-configuration    {}
    Set Suite Variable    ${fresh_config}    ${config}
    ${snapshot} =    Back up the instance    ${fresh_id}
    Set Suite Variable    ${fresh_snapshot}    ${snapshot}

Restore the never configured instance
    [Setup]    The never configured backup exists
    ${new_id}    ${new_uuid} =    Restore the snapshot    ${fresh_snapshot}    true    ${fresh_uuid}
    # At once, so the cleanup below removes the instance that exists now
    Set Suite Variable    ${fresh_id}    ${new_id}
    Should Be Equal    ${new_uuid}    ${fresh_uuid}
    # The defaults of a new install must stay, not empty values from the backup
    ${config} =    Run task    module/${fresh_id}/get-configuration    {}
    Should Be Equal    ${config}    ${fresh_config}
    Should Be Empty    ${config['host']}
    ${rc} =    Execute Command    runagent -m ${fresh_id} systemctl --user is-active glpi.service
    ...    return_rc=True    return_stdout=False
    Should Not Be Equal As Integers    ${rc}    0    a never configured instance must not start GLPI

Remove the never configured instance
    Skip If    '${fresh_id}' == ''    no never configured instance was installed
    Should Not Be Equal    ${fresh_id}    ${module_id}
    ${rc} =    Execute Command    remove-module --no-preserve ${fresh_id}
    ...    return_rc=True  return_stdout=False
    Should Be Equal As Integers    ${rc}  0
    Set Suite Variable    ${fresh_id}    ${EMPTY}

Remove the test backup
    IF    $backup_key is not None
        Run task    module/${module_id}/remove-enrollment-key    {"id":${backup_key['id']}}
    END
    FOR    ${bid}    IN    @{backup_ids}
        Run task    cluster/remove-backup    {"id":${bid}}
    END
    IF    ${repository_created}
        Run task    cluster/remove-backup-repository    {"id":"${repository}"}
    END
    Run task    module/${module_id}/configure-module    {${BASE_CONFIG}}
