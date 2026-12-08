<?php
require_once __DIR__ . '/../includes/bootstrap.php';
$errors = [];
$types = ContentRules::QUESTION_TYPES;
$topics = $db->query('SELECT id, title FROM topics ORDER BY id')->fetchAll();
$values = ['cefr_level' => '', 'unit_id' => '', 'type' => 'multipleChoice', 'question_text' => '', 'correct_answer' => '', 'options' => '', 'explanation' => ''];
if ($_SERVER['REQUEST_METHOD'] === 'POST') {
    $errors = [];
    $values = formValues($values);
    try {
        // Keep the canonical selection even when a later field fails validation.
        $values['type'] = ContentRules::questionType($values['type']);
        $content->save('questions', $values);
        $_SESSION['flash_success'] = 'Lưu câu hỏi thành công!';
        header('Location: index.php'); exit;
    } catch (InvalidArgumentException | PDOException $e) { $errors[] = adminError($e); }
}
$pageTitle = 'Thêm Question';
$currentPage = 'questions';
$breadcrumb = ['Dashboard' => adminUrl('index.php'), 'Questions' => 'index.php'];
include __DIR__ . '/../partials/header.php';
?>

<div class="page-header">
    <h1>Thêm Question</h1>
    <a href="index.php" class="btn btn-secondary"><i class="ri-arrow-left-line"></i> Quay lại</a>
</div>

<?php if (!empty($errors)): ?>
<div class="alert alert-error">
    <i class="ri-error-warning-line"></i>
    <div><?php foreach ($errors as $e) echo htmlspecialchars($e) . '<br>'; ?></div>
</div>
<?php endif; ?>

<div class="card">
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
            <textarea name="question_text" class="form-control" rows="3"
                      placeholder="VD: What is the meaning of 'Hello'?"
                      id="questionText" required><?= htmlspecialchars($values['question_text']) ?></textarea>
        </div>

        <div class="form-group">
            <label>Correct Answer <span class="required">*</span></label>
            <input type="text" name="correct_answer" class="form-control" id="correctAnswer"
                   placeholder="VD: Xin chao"
                   value="<?= htmlspecialchars($values['correct_answer']) ?>" required>
        </div>

        <div class="form-group" id="optionsGroup">
            <label>Options (Các lựa chọn)</label>
            <textarea name="options" class="form-control" rows="4" id="optionsField"
                      placeholder="Dòng đầu tiên là đáp án đúng (thêm * ở đầu dòng)
VD:
*Apple
Banana
Orange"><?= htmlspecialchars($values['options']) ?></textarea>
            <p class="form-hint">Mỗi dòng là một option. Trắc nghiệm/nghe: Correct Answer phải trùng một option; dấu * là tùy chọn. Arrange: nhập đáp án theo thứ tự đúng, dạng câu hoặc mảng JSON nếu option gồm nhiều từ. Typing: không lưu options.</p>
        </div>

        <div class="form-group">
            <label>Giải thích đáp án (Explanation — tùy chọn)</label>
            <textarea name="explanation" class="form-control" rows="2"
                      placeholder="VD: 'Hello' nghĩa là Xin chào, dùng khi gặp mặt lần đầu hoặc chào hỏi thông thường."><?= htmlspecialchars($values['explanation']) ?></textarea>
        </div>

        <!-- Preview -->
        <div class="card" style="background:#fafafa;padding:16px;margin-top:8px;" id="previewCard">
            <div style="font-size:13px;font-weight:700;color:var(--text-muted);margin-bottom:12px;text-transform:uppercase;letter-spacing:0.5px;">
                <i class="ri-eye-line"></i> Preview
            </div>
            <div id="previewContent">
                <p style="font-size:14px;color:var(--text);"><em>Điền vào form để xem preview...</em></p>
            </div>
        </div>

        <div style="display:flex;gap:12px;padding-top:16px;">
            <button type="submit" class="btn btn-primary"><i class="ri-save-line"></i> Lưu Question</button>
            <a href="index.php" class="btn btn-secondary">Hủy</a>
        </div>
    </form>
</div>

<script src="<?= htmlspecialchars(adminUrl('assets/question-form.js')) ?>" defer></script>

<?php include __DIR__ . '/../partials/footer.php'; ?>
