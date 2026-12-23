*** Settings ***
Library    SSHLibrary

*** Keywords ***
Run task
    [Arguments]    ${action}    ${input}    ${decode_json}=${TRUE}    ${rc_expected}=0
    ${stdout}    ${stderr}    ${rc} =     Execute Command    api-cli run ${action} --data '${input}'    return_stdout=True    return_stderr=True    return_rc=True
    # rc_expected=${None} accepts any exit code, for a read that may find nothing yet
    IF    $rc_expected is not None
        Should Be Equal As Integers    ${rc_expected}    ${rc}    Run task ${action} failed!${\n}${stderr}
    END
    # A failed read may print nothing or plain text: give it back as it is
    IF    $decode_json and len($stdout) > 0 and $rc == 0
        ${response} =    Evaluate    json.loads($stdout)    modules=json
    ELSE
        ${response} =    Set Variable    ${stdout}
    END
    RETURN    ${response}
