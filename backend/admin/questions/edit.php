<?php
require_once __DIR__ . '/../includes/bootstrap.php';
$errors = [];
$types = ContentRules::QUESTION_TYPES;
$topics = $db->query('SELECT id, title FROM topics ORDER BY id')->fetchAll();
try { $id = ContentRules::contentId($_GET['id'] ?? ''); } catch (InvalidArgumentException $e) { header('Location: index.php'); exit; }
$question = $content->find('questions', $id);
if (!$question) { $_SESSION['flash_error'] = 'Câu hỏi không tồn tại.'; header('Location: index.php'); exit; }
$values = ['cefr_level' => $question['cefr_level'],
    'unit_id' => $question['unit_id'], 'type' => $question['type'],
    'question_text' => $question['question_text'], 'correct_answer' => $question['correct_answer'],
    'options' => '',
    'explanation' => $question['explanation'] ?? '',
];
try { $values['type'] = ContentRules::questionType($values['type']); } catch (InvalidArgumentException $e) { $errors[] = $e->getMessage(); }
$options = json_decode($question['options'] ?? '[]', true);
$values['options'] = is_array($options) ? implode("\n", $options) : ($question['options'] ?? '');
if ($_SERVER['REQUEST_METHOD'] === 'POST') {
    $errors = [];
    $values = formValues($values);
    try {
        $values['type'] = ContentRules::questionType($values['type']);
        $content->save('questions', $values, $id);
        $_SESSION['flash_success'] = 'Lưu câu hỏi thành công!';
        header('Location: index.php'); exit;
    } catch (InvalidArgumentException | PDOException $e) { $errors[] = adminError($e); }
}
$pageTitle = 'Sửa Question';
$currentPage = 'questions';
$breadcrumb = ['Dashboard' => adminUrl('index.php'), 'Questions' => 'index.php'];
include __DIR__ . '/../partials/header.php';
?>

<div class="page-header">
    <h1>Sửa Question</h1>
    <a href="index.php" class="btn btn-secondary"><i class="ri-arrow-left-line"></i> Quay lại</a>
</div>

<?php if (!empty($errors)): ?>
<div class="alert alert-error">
    <i class="ri-error-warning-line"></i>
    <div><?php foreach ($errors as $e) echo htmlspecialchars($e) . '<br>'; ?></div>
</div>
<?php endif; ?>

<div class="card">
    <div style="display:flex;align-items:center;gap:12px;margin-bottom:24px;padding:14px;background:var(--accent-light);border-radius:8px;">
        <i class="ri-information-line" style="font-size:20px;color:var(--accent);"></i>
        <div>
            <div style="font-weight:700;color:var(--text);">Question ID: <?= htmlspecialchars($id) ?></div>
            <div style="font-size:13px;color:var(--text-muted);">
                Tạo lúc: <?= date('d/m/Y H:i', strtotime($question['created_at'] ?? 'now')) ?>
            </div>
        </div>
    </div>

    <form method="POST" autocomplete="off" id="questionForm">
        <?= csrfField() ?>
        <?php include __DIR__ . '/../partials/cefr_field.php'; ?>
        <div class="form-row">
            <div class="form-group">
                <label>Unit (Topic) <span class="required">*</span></label>
                <select name="unit_id" class="form-control" required id="unitSelect">
                    <option value="">-- Chọn Unit --</option>
                    <?php foreach ($topics as $t): ?>
                    <option value="<?= $t['id'] ?>" <?= $values['unit_id'] == $t['id'] ? 'selected' : '' ?>>
                        <?= htmlspecialchars($t['title']) ?>
                    </option>
                    <?php endforeach; ?>
                </select>
            </div>
            <div class="form-group">
                <label>Loại câu hỏi <span class="required">*</span></label>
                <select name="type" class="form-control" id="typeSelect" required>
                    <?php if (!isset($types[$values['type']])): ?>
                    <option value="" disabled selected>Chọn loại câu hỏi hợp lệ</option>
                    <?php endif; ?>
                    <?php foreach ($types as $val => $label): ?>
                    <option value="<?= $val ?>" <?= $values['type'] === $val ? 'selected' : '' ?>><?= $label ?></option>
                    <?php endforeach; ?>
                </select>
            </div>
        </div>

        <div class="form-group">
            <label>Question Text <span class="required">*</span></label>
            <textarea name="question_text" class="form-control" rows="3" id="questionText" required><?= htmlspecialchars($values['question_text']) ?></textarea>
        </div>

        <div class="form-group">
            <label>Correct Answer <span class="required">*</span></label>
            <input type="text" name="correct_answer" class="form-control" id="correctAnswer"
                   value="<?= htmlspecialchars($values['correct_answer']) ?>" required>
        </div>

        <div class="form-group" id="optionsGroup">
            <label>Options (Các lựa chọn)</label>
            <textarea name="options" class="form-control" rows="4" id="optionsField"><?= htmlspecialchars($values['options']) ?></textarea>
            <p class="form-hint">Mỗi dòng là một option. Trắc nghiệm/nghe: Correct Answer phải trùng một option; dấu * là tùy chọn. Arrange: nhập đáp án theo thứ tự đúng, dạng câu hoặc mảng JSON nếu option gồm nhiều từ. Typing: không lưu options.</p>
        </div>

        <div class="form-group">
            <label>Giải thích đáp án (Explanation — tùy chọn)</label>
            <textarea name="explanation" class="form-control" rows="2"
                      placeholder="Nhập giải thích ngữ pháp/từ vựng hiển thị sau khi học viên trả lời..."><?= htmlspecialchars($values['explanation']) ?></textarea>
        </div>

        <div class="card" style="background:#fafafa;padding:16px;margin-top:8px;" id="previewCard">
            <div style="font-size:13px;font-weight:700;color:var(--text-muted);margin-bottom:12px;text-transform:uppercase;letter-spacing:0.5px;">
                <i class="ri-eye-line"></i> Preview
            </div>
            <div id="previewContent"></div>
        </div>

        <div style="display:flex;gap:12px;padding-top:16px;">
            <button type="submit" class="btn btn-primary"><i class="ri-save-line"></i> Cập nhật</button>
            <a href="index.php" class="btn btn-secondary">Hủy</a>
        </div>
    </form>
</div>

<script src="<?= htmlspecialchars(adminUrl('assets/question-form.js')) ?>" defer></script>

<?php include __DIR__ . '/../partials/footer.php'; ?>
