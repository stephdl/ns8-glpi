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

// Secrets only right after they are made: get-enrollment, open to the reader role, never has them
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

// A secret is shown once, when it is made. Lost, it is replaced: agents with the old one stop working
function cmd_regenerate(array $args): array
{
    if (!empty($args['id'])) {
        $client = find_key((int) $args['id']);
        $redirect_uri = $client->fields['redirect_uri'] ?? [];
        // GLPI decodes it when it loads the client, keep both forms safe
        if (is_string($redirect_uri)) {
            $redirect_uri = json_decode($redirect_uri, true) ?: [];
        }
        // update() would otherwise reset the redirect URIs
        if (!$client->update(['id' => $client->getID(), 'secret' => OAuthClient::getNewIDOrSecret(), 'redirect_uri' => $redirect_uri])) {
            fail('cannot regenerate enrollment key ' . $client->getID());
        }
        // Tokens already given with the old secret stay valid up to one hour otherwise
        $identifier = $client->fields['identifier'];
        (new Glpi\OAuth\AccessTokenRepository())->revokeByClient($identifier);
        (new Glpi\OAuth\RefreshTokenRepository())->revokeByClient($identifier);
        foreach (list_keys(true) as $key) {
            if ($key['id'] === $client->getID()) {
                return $key;
            }
        }
        fail('enrollment key ' . $client->getID() . ' not found after regeneration');
    }

    $config = Config::getConfigurationValues('inventory', ['auth_required', 'basic_auth_login']);
    if (($config['auth_required'] ?? '') !== Glpi\Inventory\Conf::BASIC_AUTH) {
        fail('agents do not use basic authentication');
    }
    $login = (string) ($config['basic_auth_login'] ?: 'ns8-agent');
    $password = bin2hex(random_bytes(24));
    Config::setConfigurationValues('inventory', [
        'basic_auth_login'    => $login,
        'basic_auth_password' => (new GLPIKey())->encrypt($password),
    ]);
    return ['basic_auth_login' => $login, 'basic_auth_password' => $password];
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
    // Revoked here as for a regeneration, not left to the purge: a token already given must stop now
    $identifier = $client->fields['identifier'];
    (new Glpi\OAuth\AccessTokenRepository())->revokeByClient($identifier);
    (new Glpi\OAuth\RefreshTokenRepository())->revokeByClient($identifier);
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

// Light counters for the Status page: one query each, no secret
function cmd_health(): array
{
    global $DB;

    $count = fn(string $table, array $where = []) => (int) $DB->request([
        'COUNT' => 'cpt',
        'FROM'  => $table,
        'WHERE' => $where,
    ])->current()['cpt'];
    // Compared in SQL: PHP and the database session may not share a time zone
    $since = fn(int $days) => new Glpi\DBAL\QueryExpression('NOW() - INTERVAL ' . $days . ' DAY');

    $config = Config::getConfigurationValues('inventory', ['enabled_inventory', 'auth_required']);

    // The container runs front/cron.php every minute: it launches the external tasks
    $last_run = $DB->request([
        'SELECT' => [new Glpi\DBAL\QueryExpression('UNIX_TIMESTAMP(MAX(' . $DB->quoteName('lastrun') . '))', 'last_run')],
        'FROM'   => CronTask::getTable(),
        'WHERE'  => ['mode' => CronTask::MODE_EXTERNAL],
    ])->current()['last_run'];
    $failed_tasks = [];
    foreach ($DB->request(['SELECT' => ['itemtype', 'name'], 'FROM' => CronTask::getTable(), 'WHERE' => ['state' => CronTask::STATE_ERROR]]) as $row) {
        $failed_tasks[] = $row['name'];
    }

    return [
        'agents' => [
            'total'     => $count(Agent::getTable()),
            'active_1d' => $count(Agent::getTable(), ['last_contact' => ['>=', $since(1)]]),
            'silent_7d' => $count(Agent::getTable(), ['OR' => [['last_contact' => null], ['last_contact' => ['<', $since(7)]]]]),
        ],
        // The UI knows the version of its install commands, it tells which agents are behind
        // An object even when empty: json_encode gives [] for an empty array
        'agent_versions' => (object) iterator_to_array((function () use ($DB) {
            foreach ($DB->request(['SELECT' => ['version'], 'COUNT' => 'cpt', 'FROM' => Agent::getTable(), 'GROUPBY' => 'version']) as $row) {
                yield (string) $row['version'] => (int) $row['cpt'];
            }
        })()),
        'inventory_enabled' => (bool) ($config['enabled_inventory'] ?? false),
        'auth_required'     => (string) ($config['auth_required'] ?? ''),
        'deploy_plugin'     => deploy_plugin_state(),
        'notifications' => [
            'queued'  => $count(QueuedNotification::getTable(), ['is_deleted' => 0, 'sent_time' => null]),
            'failing' => $count(QueuedNotification::getTable(), ['is_deleted' => 0, 'sent_time' => null, 'sent_try' => ['>', 0]]),
        ],
        'cron' => [
            'last_run'     => (int) $last_run,
            'failed_tasks' => $failed_tasks,
        ],
    ];
}

$args = json_decode(getenv('NS8_ARGS') ?: '{}', true) ?? [];
$result = null;
\Session::callAsSystem(function () use ($args, &$result) {
    $result = match (getenv('NS8_COMMAND')) {
        'get-enrollment' => cmd_get_enrollment(),
        'regenerate'     => cmd_regenerate($args),
        'add-key'        => cmd_add_key($args),
        'remove-key'     => cmd_remove_key($args),
        'list-agents'    => cmd_list_agents(),
        'health'         => cmd_health(),
        'count-agents'   => ['count' => countElementsInTable(Agent::getTable())],
        default          => fail('unknown command ' . getenv('NS8_COMMAND')),
    };
});

ob_end_clean();
echo json_encode($result, JSON_UNESCAPED_SLASHES) . PHP_EOL;
