<?php
if (PHP_SAPI !== 'cli') { http_response_code(404); exit; }
require_once __DIR__ . '/../config/environment.php';
require_once __DIR__ . '/../services/CefrMigration.php';
try {
    $migration = new CefrMigration(connectDatabase());
    if (in_array('--apply', $argv, true)) $result = $migration->apply(__DIR__ . '/../storage/backups');
    else {
        $plan = $migration->plan();
        $result = ['dry_run' => true, 'schema_tables' => $plan['schema_tables'], 'classify' => array_map('count', $plan['classify']),
            'insert' => array_map('count', $plan['insert']), 'issues' => $plan['issues'], 'coverage' => $plan['coverage']];
    }
    echo json_encode($result, JSON_PRETTY_PRINT | JSON_UNESCAPED_UNICODE | JSON_THROW_ON_ERROR) . PHP_EOL;
    if (!empty($result['issues'])) exit(1);
} catch (Throwable $e) { fwrite(STDERR, $e->getMessage() . PHP_EOL); exit(1); }
