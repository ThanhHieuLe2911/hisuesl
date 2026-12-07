<?php
// Caller authenticates and supplies a fixed table name.
try {
    $id = $table === 'topics' ? ContentRules::positiveId($_GET['id'] ?? '') : ContentRules::contentId($_GET['id'] ?? '');
} catch (InvalidArgumentException $e) {
    $_SESSION['flash_error'] = $e->getMessage();
    header('Location: index.php'); exit;
}
$record = $content->find($table, $id);
if (!$record) {
    $_SESSION['flash_error'] = 'Bản ghi không tồn tại.';
    header('Location: index.php'); exit;
}
if ($_SERVER['REQUEST_METHOD'] === 'POST') {
    try {
        $content->delete($table, $id);
        $_SESSION['flash_success'] = 'Xóa thành công!';
    } catch (InvalidArgumentException | PDOException $e) {
        $_SESSION['flash_error'] = adminError($e);
    }
    header('Location: index.php'); exit;
}
$pageTitle = 'Xóa ' . $label;
$currentPage = $table;
$breadcrumb = ['Dashboard' => adminUrl('index.php'), $label => 'index.php'];
include __DIR__ . '/header.php';
?>
<div class="page-header">
    <h1><?= htmlspecialchars($pageTitle) ?></h1>
    <a href="index.php" class="btn btn-secondary"><i class="ri-arrow-left-line"></i> Quay lại</a>
</div>
<div class="card">
    <div style="text-align:center;padding:32px 16px;">
        <div style="font-size:64px;color:var(--danger);"><i class="ri-error-warning-line"></i></div>
        <h2>Xác nhận xóa?</h2>
        <p><?= htmlspecialchars($record['title'] ?? $record['word'] ?? $record['question_text']) ?></p>
        <p>ID: <?= htmlspecialchars((string) $id) ?></p>
        <?php if ($table === 'topics'): ?>
        <p>Chỉ xóa được chủ đề không còn từ vựng hoặc câu hỏi.</p>
        <?php endif; ?>
        <form method="POST" style="display:inline;">
            <?= csrfField() ?>
            <button type="submit" class="btn btn-danger"><i class="ri-delete-bin-line"></i> Xóa</button>
        </form>
        <a href="index.php" class="btn btn-secondary">Hủy</a>
    </div>
</div>
<?php include __DIR__ . '/footer.php'; ?>
