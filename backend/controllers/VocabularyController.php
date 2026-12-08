<?php
require_once __DIR__ . '/../models/Vocabulary.php';
$model = new Vocabulary($db);
if (isset($_GET['ids']) && is_string($_GET['ids']) && trim($_GET['ids']) !== '') {
    try {
        $ids = explode(',', $_GET['ids']);
        jsonResponse($model->getByIds($ids));
    } catch (InvalidArgumentException $e) {
        jsonResponse(['error' => $e->getMessage()], 400);
    }
    return;
}
jsonResponse($model->getByUnit(queryUnitId(), queryLevel()));
