<?php
// Authenticate before opening the database or handling any mutation/output.
require_once __DIR__ . '/auth_check.php';
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../services/ContentService.php';
$content = new ContentService($db);
