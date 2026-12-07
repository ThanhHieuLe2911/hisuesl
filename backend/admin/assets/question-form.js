'use strict';

// The preview uses the same canonical types and exact answers as the API.
const typeSelect = document.getElementById('typeSelect');
const optionsField = document.getElementById('optionsField');
const answerField = document.getElementById('correctAnswer');
const questionField = document.getElementById('questionText');
const preview = document.getElementById('previewContent');

function addPreviewText(parent, text, className) {
    const element = document.createElement('div');
    element.textContent = text;
    if (className) element.className = className;
    parent.appendChild(element);
    return element;
}

function updatePreview() {
    const type = typeSelect.value;
    const answer = answerField.value.trim();
    document.getElementById('optionsGroup').hidden = type === 'typing';
    optionsField.disabled = type === 'typing';
    preview.replaceChildren();
    addPreviewText(preview, questionField.value || 'Điền câu hỏi để xem preview...');
    addPreviewText(preview, 'Loại: ' + typeSelect.selectedOptions[0].textContent);
    if (type === 'typing') {
        addPreviewText(preview, 'Đáp án: ' + (answer || '-'), 'text-success');
        return;
    }
    let options;
    try {
        const raw = optionsField.value.trim();
        options = raw.startsWith('[') ? JSON.parse(raw) : raw.split(/\r?\n/).map(s => s.trim()).filter(Boolean);
        if (!Array.isArray(options) || !options.every(s => typeof s === 'string')) throw new Error('Options phải là danh sách chuỗi.');
    } catch (error) {
        addPreviewText(preview, 'Options JSON không hợp lệ.', 'text-danger');
        return;
    }
    let markedAnswer = '';
    options.forEach((option, index) => {
        const marked = type !== 'arrange' && option.startsWith('*');
        const label = marked ? option.substring(1).trim() : option.trim();
        if (marked) markedAnswer = label;
        const correct = type !== 'arrange' && label === (answer || markedAnswer);
        addPreviewText(preview, (correct ? '✓ ' : (index + 1) + '. ') + label, correct ? 'text-success' : '');
    });
    if (markedAnswer && answer && markedAnswer !== answer) {
        addPreviewText(preview, 'Dấu * và Correct Answer phải chỉ cùng một đáp án.', 'text-danger');
    }
    if (type === 'arrange') {
        let tokens = answer;
        try { if (answer.startsWith('[')) tokens = JSON.parse(answer).join(' '); } catch (_) {}
        addPreviewText(preview, 'Thứ tự đúng: ' + tokens);
    }
}

[typeSelect, optionsField, answerField, questionField].forEach(field => field.addEventListener('input', updatePreview));
updatePreview();
