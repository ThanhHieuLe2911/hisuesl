<div class="form-group">
    <label>Trình độ CEFR <span class="required">*</span></label>
    <select name="cefr_level" class="form-control" required>
        <option value="">-- Chọn trình độ --</option>
        <?php foreach (ContentRules::CEFR_LEVELS as $level): ?>
        <option value="<?= $level ?>" <?= ($values['cefr_level'] ?? '') === $level ? 'selected' : '' ?>><?= $level ?></option>
        <?php endforeach; ?>
    </select>
    <p class="form-hint">Phân loại theo chuẩn Oxford / Cambridge CEFR (A1, A2, B1, B2).</p>
</div>
