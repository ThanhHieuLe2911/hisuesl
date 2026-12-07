<?php
require_once __DIR__ . '/session.php';
if (!isset($_SESSION['admin_id'])) {
    header('Location: ' . adminUrl('login.php'));
    exit;
}
if (($_SERVER['REQUEST_METHOD'] ?? 'GET') === 'POST') verifyCsrf();
