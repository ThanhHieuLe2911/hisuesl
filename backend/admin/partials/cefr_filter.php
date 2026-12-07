<select name="level" class="form-control" aria-label="Trình độ CEFR">
    <option value="">Tất cả trình độ</option>
    <?php foreach (ContentRules::CEFR_LEVELS as $level): ?>
    <option value="<?= $level ?>" <?= $levelFilter === $level ? 'selected' : '' ?>><?= $level ?></option>
    <?php endforeach; ?>
</select>
