<?php
require_once __DIR__ . '/../includes/bootstrap.php';
$pageTitle = 'Sửa Topic';
$currentPage = 'topics';
$breadcrumb = ['Dashboard' => adminUrl('index.php'), 'topics' => 'index.php'];
$errors = [];
$success = false;
try { $id = ContentRules::positiveId($_GET['id'] ?? ''); } catch (InvalidArgumentException $e) { header('Location: index.php'); exit; }
$topic = $content->find('topics', $id);
if (!$topic) { $_SESSION['flash_error'] = 'Bản ghi không tồn tại.'; header('Location: index.php'); exit; }
$values = [
    'title' => $topic['title'] ?? '',
    'description' => $topic['description'] ?? '',
    'image_path' => $topic['image_path'] ?? '',
    'color' => $topic['color'] ?? ''
];
if ($_SERVER['REQUEST_METHOD'] === 'POST') {
    $values = formValues($values);
    try {
        $content->save('topics', $values, $id);
        $_SESSION['flash_success'] = 'Lưu dữ liệu thành công!';
        header('Location: index.php'); exit;
    } catch (InvalidArgumentException | PDOException $e) { $errors[] = adminError($e); }
}
include __DIR__ . '/../partials/header.php';
?>

<div class="page-header">
    <h1>Sửa Topic</h1>
    <a href="index.php" class="btn btn-secondary"><i class="ri-arrow-left-line"></i> Quay lại</a>
</div>

<?php if ($success): ?>
<div class="alert alert-success">
    <i class="ri-check-line"></i>
    <div>
        <strong>Cập nhật topic thành công!</strong><br>
        <a href="index.php" style="color:inherit;text-decoration:underline;">Quay lại danh sach</a>
    </div>
</div>
<?php endif; ?>

<?php if (!empty($errors)): ?>
<div class="alert alert-error">
    <i class="ri-error-warning-line"></i>
    <div>
        <?php foreach ($errors as $e): ?>
            <?= htmlspecialchars($e) ?><br>
        <?php endforeach; ?>
    </div>
</div>
<?php endif; ?>

<div class="card">
    <div style="display:flex;align-items:center;gap:12px;margin-bottom:24px;padding:14px;background:var(--accent-light);border-radius:8px;">
        <i class="ri-information-line" style="font-size:20px;color:var(--accent);"></i>
        <div>
            <div style="font-weight:700;color:var(--text);">Topic ID: <?= $id ?></div>
            <div style="font-size:13px;color:var(--text-muted);">Tạo lúc: <?= date('d/m/Y H:i', strtotime($topic['created_at'] ?? 'now')) ?></div>
        </div>
    </div>

    <form method="POST" autocomplete="off">
        <?= csrfField() ?>
        <div class="form-row">
            <div class="form-group">
                <label>Title <span class="required">*</span></label>
                <input type="text" name="title" class="form-control"
                       value="<?= htmlspecialchars($values['title']) ?>" required autofocus>
            </div>
            <div class="form-group">
                <label>Mau sac (HEX) <span class="required">*</span></label>
                <div style="display:flex;gap:10px;align-items:center;">
                    <input type="color" id="colorPicker" value="<?= htmlspecialchars($values['color']) ?>"
                           style="width:52px;height:44px;padding:4px;border:2px solid var(--border);border-radius:8px;cursor:pointer;">
                    <input type="text" name="color" id="colorHex" class="form-control" style="flex:1;"
                           value="<?= htmlspecialchars($values['color']) ?>">
                </div>
                <?php if (!empty($errors['color'])): ?>
                <small style="color:var(--danger);"><?= htmlspecialchars($errors['color']) ?></small>
                <?php endif; ?>
            </div>
        </div>

        <div class="form-group">
            <label>Description</label>
            <textarea name="description" class="form-control" rows="3"><?= htmlspecialchars($values['description']) ?></textarea>
        </div>

        <div class="form-group">
            <label>Image Path</label>
            <input type="text" name="image_path" class="form-control"
                   value="<?= htmlspecialchars($values['image_path']) ?>">
            <p class="form-hint">Đường dẫn tuyệt đối đến hình ảnh của topic.</p>
        </div>

        <div style="display:flex;gap:12px;padding-top:8px;">
            <button type="submit" class="btn btn-primary"><i class="ri-save-line"></i> Cập nhật</button>
            <a href="index.php" class="btn btn-secondary">Hủy</a>
        </div>
    </form>
</div>

<script>
document.getElementById('colorPicker').addEventListener('input', function() {
    document.getElementById('colorHex').value = this.value.toUpperCase();
});
document.getElementById('colorHex').addEventListener('input', function() {
    if (/^#[0-9A-Fa-f]{6}$/.test(this.value)) {
        document.getElementById('colorPicker').value = this.value;
    }
});
</script>

<?php include __DIR__ . '/../partials/footer.php'; ?>
