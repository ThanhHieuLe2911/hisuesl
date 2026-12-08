<?php
require_once __DIR__ . '/../models/Question.php';
$model = new Question($db);
// Public endpoint hides correct_answer and unpublished drafts; grading happens on POST /api/quiz/check & /api/quiz/submit.
jsonResponse($model->getByUnit(queryUnitId(), queryLevel(), true));
