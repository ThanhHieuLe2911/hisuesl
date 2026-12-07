<?php
require_once __DIR__ . '/../includes/bootstrap.php';
$pageTitle = 'Sửa Vocabulary';
$currentPage = 'vocabularies';
$breadcrumb = ['Dashboard' => adminUrl('index.php'), 'vocabularies' => 'index.php'];
$errors = [];
$success = false;
try { $id = ContentRules::contentId($_GET['id'] ?? ''); } catch (InvalidArgumentException $e) { header('Location: index.php'); exit; }
$vocab = $content->find('vocabularies', $id);
if (!$vocab) { $_SESSION['flash_error'] = 'Bản ghi không tồn tại.'; header('Location: index.php'); exit; }
$values = ['cefr_level' => $vocab['cefr_level'],
    'word' => $vocab['word'] ?? '',
    'meaning' => $vocab['meaning'] ?? '',
    'pronunciation' => $vocab['pronunciation'] ?? '',
    'type' => $vocab['type'] ?? '',
    'example_sentence' => $vocab['example_sentence'] ?? '',
    'unit_id' => $vocab['unit_id'] ?? ''
];
$values['type'] = ['adjective' => 'adj', 'adverb' => 'adv', 'noun/verb' => 'verb/noun'][$values['type']] ?? $values['type'];
$topics = $db->query('SELECT id, title FROM topics ORDER BY id')->fetchAll();
if ($_SERVER['REQUEST_METHOD'] === 'POST') {
    $values = formValues($values);
    try {
        $content->save('vocabularies', $values, $id);
        $_SESSION['flash_success'] = 'Lưu dữ liệu thành công!';
        header('Location: index.php'); exit;
    } catch (InvalidArgumentException | PDOException $e) { $errors[] = adminError($e); }
}
include __DIR__ . '/../partials/header.php';
?>

<div class="page-header">
    <h1>Sửa Vocabulary</h1>
    <a href="index.php" class="btn btn-secondary"><i class="ri-arrow-left-line"></i> Quay lại</a>
</div>

<?php if ($success): ?>
<div class="alert alert-success">
    <i class="ri-check-line"></i>
    <div>
        <strong>Cập nhật vocabulary thành công!</strong><br>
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
    <div style="display:flex;align-items:center;gap:12px;margin-bottom:24px;padding:14px;background:var(--accent-light);border-radius:8px;">
        <i class="ri-information-line" style="font-size:20px;color:var(--accent);"></i>
        <div>
            <div style="font-weight:700;color:var(--text);">Vocabulary ID: <?= $id ?></div>
            <div style="font-size:13px;color:var(--text-muted);">
                Word hiện tại: <strong><?= htmlspecialchars($vocab['word']) ?></strong>
            </div>
        </div>
    </div>

    <form method="POST" autocomplete="off">
        <?= csrfField() ?>
        <?php include __DIR__ . '/../partials/cefr_field.php'; ?>
        <div class="form-row">
            <div class="form-group">
                <label>Word <span class="required">*</span></label>
                <input type="text" name="word" class="form-control"
                       value="<?= htmlspecialchars($values['word']) ?>" required autofocus>
            </div>
            <div class="form-group">
                <label>Meaning <span class="required">*</span></label>
                <input type="text" name="meaning" class="form-control"
                       value="<?= htmlspecialchars($values['meaning']) ?>" required>
            </div>
        </div>

        <div class="form-row">
            <div class="form-group">
                <label>Pronunciation</label>
                <input type="text" name="pronunciation" class="form-control"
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
                    <option value="">-- Chon Unit --</option>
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
            <textarea name="example_sentence" class="form-control" rows="3"><?= htmlspecialchars($values['example_sentence']) ?></textarea>
        </div>

        <div style="display:flex;gap:12px;padding-top:8px;">
            <button type="submit" class="btn btn-primary"><i class="ri-save-line"></i> Cập nhật</button>
            <a href="index.php" class="btn btn-secondary">Hủy</a>
        </div>
    </form>
</div>

<?php include __DIR__ . '/../partials/footer.php'; ?>
