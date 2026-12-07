<?php
require_once __DIR__ . '/../models/Vocabulary.php';
$model = new Vocabulary($db);
jsonResponse($model->getByUnit(queryUnitId(), queryLevel()));
