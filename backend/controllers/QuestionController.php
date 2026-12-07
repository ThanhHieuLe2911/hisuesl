<?php
require_once __DIR__ . '/../models/Question.php';
$model = new Question($db);
jsonResponse($model->getByUnit(queryUnitId(), queryLevel()));
