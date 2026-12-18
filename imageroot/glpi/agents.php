<?php

/*
 * Copyright (C) 2026 Nethesis S.r.l.
 * SPDX-License-Identifier: GPL-3.0-or-later
 *
 * Read and manage GLPI agents and enrollment keys for the NS8 actions.
 * Run inside the glpi-app container: the command and its JSON arguments
 * come from NS8_COMMAND and NS8_ARGS, the JSON result goes to stdout.
 */

// GLPI may print notices while booting: stdout must carry only the JSON result
ob_start();

require '/var/www/glpi/vendor/autoload.php';

$kernel = new \Glpi\Kernel\Kernel();
$kernel->boot();

// Enrollment keys are the GLPI OAuth clients named with this prefix
const NS8_KEY_PREFIX = 'ns8-';
const DEPLOY_PLUGIN = 'glpiinventory';

function fail(string $message): never
{
    ob_end_clean();
    fwrite(STDERR, 'ERROR: ' . $message . PHP_EOL);
    exit(1);
}

// GLPI timestamps are in UTC with no zone: give the UI an epoch it cannot misread
function epoch(string $column): Glpi\DBAL\QueryExpression
{
    global $DB;

    return new Glpi\DBAL\QueryExpression('UNIX_TIMESTAMP(' . $DB->quoteName($column) . ')', $column . '_ts');
}

// Secrets only when asked: the reader role can run get-enrollment, not the credentials command
function list_keys(bool $with_secret = false): array
{
    global $DB;

    $keys = [];
    $key = new GLPIKey();
    $criteria = [
        'SELECT' => ['id', 'name', 'identifier', 'secret', epoch('date_creation')],
        'FROM'  => OAuthClient::getTable(),
        'WHERE' => ['name' => ['LIKE', NS8_KEY_PREFIX . '%']],
        'ORDER' => 'date_creation',
    ];
    foreach ($DB->request($criteria) as $row) {
        $entry = [
            'id'            => (int) $row['id'],
            'name'          => substr($row['name'], strlen(NS8_KEY_PREFIX)),
            'client_id'     => $row['identifier'],
            'date_creation' => (int) $row['date_creation_ts'],
        ];
        if ($with_secret) {
            $entry['client_secret'] = $key->decrypt($row['secret']);
        }
        $keys[] = $entry;
    }
    return $keys;
}

function find_key(int $id): OAuthClient
{
    $client = new OAuthClient();
    if (!$client->getFromDB($id) || !str_starts_with($client->fields['name'], NS8_KEY_PREFIX)) {
        fail("enrollment key $id not found");
    }
    return $client;
}

function deploy_plugin_state(): array
{
    $plugin = new Plugin();
    if (!$plugin->getFromDBbyDir(DEPLOY_PLUGIN)) {
        return ['installed' => false, 'active' => false, 'version' => ''];
    }
    return [
        'installed' => true,
        'active'    => Plugin::isPluginActive(DEPLOY_PLUGIN),
        'version'   => (string) $plugin->fields['version'],
    ];
}

function cmd_get_enrollment(): array
{
    $config = Config::getConfigurationValues('inventory', ['enabled_inventory', 'auth_required']);
    return [
        'inventory_enabled' => (bool) ($config['enabled_inventory'] ?? false),
        'auth_required'     => (string) ($config['auth_required'] ?? ''),
        'keys'              => list_keys(),
        'deploy_plugin'     => deploy_plugin_state(),
    ];
}

function cmd_credentials(array $args): array
{
    if (!empty($args['id'])) {
        foreach (list_keys(true) as $key) {
            if ($key['id'] === (int) $args['id']) {
                return ['client_id' => $key['client_id'], 'client_secret' => $key['client_secret']];
            }
        }
        fail('enrollment key ' . (int) $args['id'] . ' not found');
    }
    $config = Config::getConfigurationValues('inventory', ['auth_required', 'basic_auth_login', 'basic_auth_password']);
    if (($config['auth_required'] ?? '') !== Glpi\Inventory\Conf::BASIC_AUTH) {
        return [];
    }
    return [
        'basic_auth_login'    => (string) $config['basic_auth_login'],
        'basic_auth_password' => (new GLPIKey())->decrypt($config['basic_auth_password'] ?? ''),
    ];
}

function cmd_add_key(array $args): array
{
    $name = trim((string) ($args['name'] ?? ''));
    if ($name === '') {
        fail('missing key name');
    }
    foreach (list_keys() as $existing) {
        if ($existing['name'] === $name) {
            fail("enrollment key $name already exists");
        }
    }
    $client = new OAuthClient();
    $id = $client->add([
        'name'            => NS8_KEY_PREFIX . $name,
        'comment'         => 'Enrollment key managed by NethServer 8, GLPI agents use it to send inventories',
        'grants'          => ['client_credentials'],
        'scopes'          => ['inventory'],
        'is_active'       => 1,
        'is_confidential' => 1,
    ]);
    if (!$id) {
        fail("cannot create enrollment key $name");
    }
    foreach (list_keys(true) as $key) {
        if ($key['id'] === (int) $id) {
            return $key;
        }
    }
    fail("enrollment key $name not found after creation");
}

function cmd_remove_key(array $args): array
{
    $client = find_key((int) ($args['id'] ?? 0));
    // Purge also revokes the access tokens already given to the agents
    if (!$client->delete(['id' => $client->getID()], true)) {
        fail('cannot remove enrollment key ' . $client->getID());
    }
    return ['id' => $client->getID()];
}

function cmd_list_agents(): array
{
    global $DB;

    $agents = [];
    $criteria = [
        'SELECT' => [
            'id', 'name', 'version', epoch('last_contact'), 'tag', 'remote_addr', 'itemtype', 'items_id',
            'use_module_package_deployment', 'use_module_collect_data',
        ],
        'FROM'   => Agent::getTable(),
        'ORDER'  => 'name',
    ];
    foreach ($DB->request($criteria) as $row) {
        $agents[] = [
            'id'           => (int) $row['id'],
            'name'         => (string) $row['name'],
            'version'      => (string) $row['version'],
            'last_contact' => (int) $row['last_contact_ts'],
            'tag'          => (string) $row['tag'],
            'remote_addr'  => (string) $row['remote_addr'],
            'itemtype'     => (string) $row['itemtype'],
            'items_id'     => (int) $row['items_id'],
            'deploy'       => (bool) $row['use_module_package_deployment'],
            'collect'      => (bool) $row['use_module_collect_data'],
        ];
    }
    return ['agents' => $agents];
}

$args = json_decode(getenv('NS8_ARGS') ?: '{}', true) ?? [];
$result = null;
\Session::callAsSystem(function () use ($args, &$result) {
    $result = match (getenv('NS8_COMMAND')) {
        'get-enrollment' => cmd_get_enrollment(),
        'credentials'    => cmd_credentials($args),
        'add-key'        => cmd_add_key($args),
        'remove-key'     => cmd_remove_key($args),
        'list-agents'    => cmd_list_agents(),
        default          => fail('unknown command ' . getenv('NS8_COMMAND')),
    };
});

ob_end_clean();
echo json_encode($result, JSON_UNESCAPED_SLASHES) . PHP_EOL;
