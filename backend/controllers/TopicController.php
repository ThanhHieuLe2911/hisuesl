<?php
require_once __DIR__ . '/../models/Topic.php';
$topicModel = new Topic($db);
$level = queryLevel();
if (isset($_GET['id'])) {
    $topic = $topicModel->getById(queryUnitId('id'), $level);
    jsonResponse($topic ?? ['error' => 'Topic not found'], $topic ? 200 : 404);
} else {
    jsonResponse($topicModel->getAll($level));
}
