<?php
require_once __DIR__ . '/../includes/bootstrap.php';
$pageTitle = 'Thêm Vocabulary';
$currentPage = 'vocabularies';
$breadcrumb = ['Dashboard' => adminUrl('index.php'), 'vocabularies' => 'index.php'];
$errors = [];
$success = false;
$values = ['cefr_level' => '', 'word' => '', 'meaning' => '', 'pronunciation' => '', 'type' => 'noun', 'example_sentence' => '', 'unit_id' => ''];
$topics = $db->query('SELECT id, title FROM topics ORDER BY id')->fetchAll();
if ($_SERVER['REQUEST_METHOD'] === 'POST') {
    $values = formValues($values);
    try {
        $content->save('vocabularies', $values);
        $_SESSION['flash_success'] = 'Lưu dữ liệu thành công!';
        header('Location: index.php'); exit;
    } catch (InvalidArgumentException | PDOException $e) { $errors[] = adminError($e); }
}
include __DIR__ . '/../partials/header.php';
?>

<div class="page-header">
    <h1>Thêm Vocabulary</h1>
    <a href="index.php" class="btn btn-secondary"><i class="ri-arrow-left-line"></i> Quay lại</a>
</div>

<?php if ($success): ?>
<div class="alert alert-success">
    <i class="ri-check-line"></i>
    <div>
        <strong>Thêm vocabulary thành công!</strong><br>
        <a href="index.php" style="color:inherit;text-decoration:underline;">Quay lại danh sach</a>
    </div>
</div>
<?php endif; ?>

<?php if (!empty($errors)): ?>
<div class="alert alert-error">
    <i class="ri-error-warning-line"></i>
    <div><?php foreach ($errors as $e) echo htmlspecialchars($e) . '<br>'; ?></div>
</div>
<?php endif; ?>

<div class="card">
    <form method="POST" autocomplete="off">
        <?= csrfField() ?>
        <?php include __DIR__ . '/../partials/cefr_field.php'; ?>
        <div class="form-row">
            <div class="form-group">
                <label>Word <span class="required">*</span></label>
                <input type="text" name="word" class="form-control" placeholder="VD: Hello"
                       value="<?= htmlspecialchars($values['word']) ?>" required autofocus>
            </div>
            <div class="form-group">
                <label>Meaning <span class="required">*</span></label>
                <input type="text" name="meaning" class="form-control" placeholder="VD: Xin chao"
                       value="<?= htmlspecialchars($values['meaning']) ?>" required>
            </div>
        </div>

        <div class="form-row">
            <div class="form-group">
                <label>Pronunciation</label>
                <input type="text" name="pronunciation" class="form-control" placeholder="VD: /həˈloʊ/"
                       value="<?= htmlspecialchars($values['pronunciation']) ?>">
            </div>
            <div class="form-group">
                <label>Type</label>
                <select name="type" class="form-control">
                    <?php
                    $types = ContentRules::VOCAB_TYPES;
                    foreach ($types as $val => $label):
                    ?>
                    <option value="<?= $val ?>" <?= $values['type'] === $val ? 'selected' : '' ?>><?= $label ?></option>
                    <?php endforeach; ?>
                </select>
            </div>
            <div class="form-group">
                <label>Unit (Topic) <span class="required">*</span></label>
                <select name="unit_id" class="form-control" required>
                    <option value="">-- Chọn Unit --</option>
                    <?php foreach ($topics as $t): ?>
                    <option value="<?= $t['id'] ?>" <?= $values['unit_id'] == $t['id'] ? 'selected' : '' ?>>
                        <?= htmlspecialchars($t['title']) ?>
                    </option>
                    <?php endforeach; ?>
                </select>
            </div>
        </div>

        <div class="form-group">
            <label>Example Sentence</label>
            <textarea name="example_sentence" class="form-control" rows="3"
                      placeholder="VD: Hello, how are you?"><?= htmlspecialchars($values['example_sentence']) ?></textarea>
        </div>

        <div style="display:flex;gap:12px;padding-top:8px;">
            <button type="submit" class="btn btn-primary"><i class="ri-save-line"></i> Lưu</button>
            <a href="index.php" class="btn btn-secondary">Hủy</a>
        </div>
    </form>
</div>

<?php include __DIR__ . '/../partials/footer.php'; ?>
