            </div>
        </main>
    </div>
    <script>
    (function () {
        var wrapper = document.getElementById('notifWrapper');
        var btn = document.getElementById('notifBellBtn');
        var dropdown = document.getElementById('notifDropdown');
        if (!wrapper || !btn || !dropdown) return;

        function closeDropdown() {
            dropdown.hidden = true;
            btn.setAttribute('aria-expanded', 'false');
        }

        btn.addEventListener('click', function (e) {
            e.stopPropagation();
            var willOpen = dropdown.hidden;
            dropdown.hidden = !willOpen;
            btn.setAttribute('aria-expanded', willOpen ? 'true' : 'false');
        });

        document.addEventListener('click', function (e) {
            if (!wrapper.contains(e.target)) closeDropdown();
        });

        document.addEventListener('keydown', function (e) {
            if (e.key === 'Escape') closeDropdown();
        });

        var items = dropdown.querySelectorAll('.notif-item[data-unread="1"]');
        items.forEach(function (link) {
            link.addEventListener('click', function () {
                var id = link.getAttribute('data-notif-id');
                var endpoint = wrapper.getAttribute('data-endpoint');
                var csrf = wrapper.getAttribute('data-csrf');
                if (!id || !endpoint || !csrf) return;
                var body = new URLSearchParams();
                body.append('csrf_token', csrf);
                body.append('action', 'mark_read');
                body.append('id', id);
                body.append('ajax', '1');
                if (navigator.sendBeacon) {
                    navigator.sendBeacon(endpoint, body);
                } else if (window.fetch) {
                    fetch(endpoint, { method: 'POST', body: body, keepalive: true }).catch(function () {});
                }
            });
        });
    })();
    </script>
</body>
</html>
