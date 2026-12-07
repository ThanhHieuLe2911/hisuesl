<div class="form-group">
    <label>Trình độ CEFR <span class="required">*</span></label>
    <select name="cefr_level" class="form-control" required>
        <option value="">-- Chọn trình độ --</option>
        <option value="unclassified" <?= array_key_exists('cefr_level', $values) && ($values['cefr_level'] === null || $values['cefr_level'] === 'unclassified') ? 'selected' : '' ?>>Chờ đối chiếu / ngoài A1–B2 (ẩn khỏi bài học)</option>
        <?php foreach (ContentRules::CEFR_LEVELS as $level): ?>
        <option value="<?= $level ?>" <?= ($values['cefr_level'] ?? '') === $level ? 'selected' : '' ?>><?= $level ?></option>
        <?php endforeach; ?>
    </select>
    <p class="form-hint">Từ vựng: xét từ loại và nghĩa. Câu hỏi: xét cả cấu trúc và ngữ cảnh.</p>
</div>
