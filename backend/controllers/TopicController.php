<?php
require_once __DIR__ . '/../models/Topic.php';
$topicModel = new Topic($db);
$level = queryLevel();
$includeVocab = isset($_GET['include_vocab']) && $_GET['include_vocab'] === '1';
if (isset($_GET['id'])) {
    $topic = $topicModel->getById(queryUnitId('id'), $level, $includeVocab);
    jsonResponse($topic ?? ['error' => 'Topic not found'], $topic ? 200 : 404);
} else {
    jsonResponse($topicModel->getAll($level, $includeVocab));
}
