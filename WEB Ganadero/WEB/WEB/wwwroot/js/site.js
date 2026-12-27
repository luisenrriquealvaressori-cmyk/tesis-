// Utilidades globales de UI, accesibilidad (Focus Trap, teclado) y seguridad XSS para Ganaderia NIC
(function (global) {
    'use strict';

    const FOCUSABLE_SELECTOR = [
        'a[href]:not([disabled])',
        'button:not([disabled])',
        'textarea:not([disabled])',
        'input:not([disabled]):not([type="hidden"])',
        'select:not([disabled])',
        '[tabindex]:not([tabindex="-1"])'
    ].join(',');

    const modalOpenerMap = new Map();

    function escapeHtml(value) {
        if (value === null || value === undefined) return '';
        return String(value)
            .replace(/&/g, '&amp;')
            .replace(/</g, '&lt;')
            .replace(/>/g, '&gt;')
            .replace(/"/g, '&quot;')
            .replace(/'/g, '&#39;');
    }

    function getActiveDialog() {
        const cmdk = document.getElementById('cmdk-modal');
        if (cmdk && !cmdk.classList.contains('hidden')) return cmdk;
        const confirmModal = document.getElementById('modal-confirm-exec');
        if (confirmModal && !confirmModal.classList.contains('hidden')) return confirmModal;
        const openModals = Array.from(document.querySelectorAll('[data-modal]:not(.hidden)'));
        if (openModals.length > 0) return openModals[openModals.length - 1];
        const drawer = document.getElementById('dossier-drawer-container');
        if (drawer && drawer.classList.contains('drawer-open')) {
            return drawer.querySelector('.drawer-panel') || drawer;
        }
        return null;
    }

    function syncBodyScrollLock() {
        const hasOpenModal = Array.from(document.querySelectorAll('[data-modal]'))
            .some(el => !el.classList.contains('hidden'));
        const cmdk = document.getElementById('cmdk-modal');
        const hasOpenCmdk = cmdk ? !cmdk.classList.contains('hidden') : false;
        const drawer = document.getElementById('dossier-drawer-container');
        const hasOpenDrawer = drawer ? drawer.classList.contains('drawer-open') : false;
        const sidebar = document.getElementById('sidebar');
        const hasOpenMobileSidebar = sidebar ? sidebar.classList.contains('mobile-open') : false;
        document.body.style.overflow = (hasOpenModal || hasOpenCmdk || hasOpenDrawer || hasOpenMobileSidebar) ? 'hidden' : '';
    }

    function openModal(id) {
        const modal = document.getElementById(id);
        if (!modal) return;
        if (document.activeElement && document.activeElement !== document.body) {
            modalOpenerMap.set(id, document.activeElement);
        }
        modal.classList.remove('hidden');
        modal.setAttribute('aria-hidden', 'false');
        syncBodyScrollLock();
        const firstFocusable = modal.querySelector('input:not([type="hidden"]):not([disabled]), select:not([disabled]), textarea:not([disabled]), button:not([data-modal-close]):not([disabled])')
            || modal.querySelector(FOCUSABLE_SELECTOR);
        if (firstFocusable) {
            setTimeout(() => firstFocusable.focus(), 40);
        }
    }

    function closeModal(id) {
        const modal = document.getElementById(id);
        if (!modal) return;
        modal.classList.add('hidden');
        modal.setAttribute('aria-hidden', 'true');
        syncBodyScrollLock();
        const opener = modalOpenerMap.get(id);
        modalOpenerMap.delete(id);
        if (opener && typeof opener.focus === 'function' && document.contains(opener)) {
            setTimeout(() => opener.focus(), 20);
        }
    }

    function toggleSidebar(forceState) {
        const sidebar = document.getElementById('sidebar');
        const backdrop = document.getElementById('sidebar-backdrop');
        const toggleBtn = document.getElementById('sidebar-toggle');
        if (!sidebar) return;

        const willOpen = typeof forceState === 'boolean'
            ? forceState
            : !sidebar.classList.contains('mobile-open');

        sidebar.classList.toggle('mobile-open', willOpen);
        if (backdrop) {
            backdrop.classList.toggle('hidden', !willOpen);
        }
        if (toggleBtn) {
            toggleBtn.setAttribute('aria-expanded', willOpen ? 'true' : 'false');
        }
        syncBodyScrollLock();
    }

    function togglePasswordField(inputId, btn) {
        const input = document.getElementById(inputId);
        if (!input) return;
        const showing = input.type === 'password';
        input.type = showing ? 'text' : 'password';
        const icon = btn ? btn.querySelector('.material-symbols-outlined') : null;
        if (icon) icon.textContent = showing ? 'visibility_off' : 'visibility';
        if (btn) btn.setAttribute('aria-pressed', showing ? 'true' : 'false');
    }

    document.addEventListener('click', function (e) {
        const target = e.target;
        if (target && target.hasAttribute && target.hasAttribute('data-modal-backdrop')) {
            const modal = target.closest('[data-modal]') || target;
            if (modal && modal.id) closeModal(modal.id);
        }
    });

    document.addEventListener('keydown', function (e) {
        if (e.key === 'Tab') {
            const dialog = getActiveDialog();
            if (!dialog) return;
            const focusables = Array.from(dialog.querySelectorAll(FOCUSABLE_SELECTOR))
                .filter(el => el.offsetParent !== null);
            if (focusables.length === 0) return;
            const first = focusables[0];
            const last = focusables[focusables.length - 1];
            if (e.shiftKey) {
                if (document.activeElement === first || !dialog.contains(document.activeElement)) {
                    e.preventDefault();
                    last.focus();
                }
            } else if (document.activeElement === last || !dialog.contains(document.activeElement)) {
                e.preventDefault();
                first.focus();
            }
            return;
        }

        if ((e.key === 'Enter' || e.key === ' ') && e.target && e.target.getAttribute && e.target.getAttribute('role') === 'button') {
            if (e.target.tagName !== 'BUTTON' && e.target.tagName !== 'A') {
                e.preventDefault();
                e.target.click();
                return;
            }
        }

        if (e.key !== 'Escape') return;

        const openModals = Array.from(document.querySelectorAll('[data-modal]:not(.hidden)'));
        if (openModals.length > 0) {
            closeModal(openModals[openModals.length - 1].id);
            return;
        }

        const drawer = document.getElementById('dossier-drawer-container');
        if (drawer && drawer.classList.contains('drawer-open') && typeof global.closeAnimalDossier === 'function') {
            global.closeAnimalDossier();
            return;
        }

        const sidebar = document.getElementById('sidebar');
        if (sidebar && sidebar.classList.contains('mobile-open')) {
            toggleSidebar(false);
        }
    });

    function updateSidebarToggleIcon(collapsed) {
        const btn = document.getElementById('desktop-sidebar-toggle');
        if (!btn) return;
        btn.setAttribute('aria-pressed', collapsed ? 'true' : 'false');
        const iconSpan = btn.querySelector('.material-symbols-outlined');
        if (iconSpan) iconSpan.textContent = collapsed ? 'dock_to_right' : 'dock_to_left';
    }

    function toggleDesktopSidebar() {
        const container = document.querySelector('.app-container');
        if (!container) return;
        const collapsed = container.classList.toggle('sidebar-collapsed');
        try {
            localStorage.setItem('gnic_sidebar_collapsed', collapsed ? '1' : '0');
        } catch (_) { }
        updateSidebarToggleIcon(collapsed);
        setTimeout(() => global.dispatchEvent(new Event('resize')), 310);
    }

    const ALL_STATIC_MODULES = [
        { label: 'Dashboard Ejecutivo', sub: 'Torre de control e indicadores globales', icon: 'dashboard', url: '/' },
        { label: 'Mapa SIG Chinandega', sub: '13 municipios, fincas y bioseguridad', icon: 'map', url: '/Farms' },
        { label: 'Padrón Bovino', sub: 'Expedientes, biometría y exportación Word', icon: 'agriculture', url: '/Animals' },
        { label: 'Planificación Reproductiva', sub: 'Gestaciones, partos y calendario de secado', icon: 'event_upcoming', url: '/Reproduction' },
        { label: 'Potreros & Pasturas', sub: 'Rotación Voisin, carga animal y descanso', icon: 'grass', url: '/Pastures' },
        { label: 'Finanzas & Margen Neto', sub: 'Simulador de rentabilidad, ingresos y costos', icon: 'payments', url: '/Finance' },
        { label: 'Reportes & Zootecnia', sub: 'Informe oficial consolidado SHA-256', icon: 'analytics', url: '/Reports' },
        { label: 'Directorio de Ganaderos', sub: 'Productores y cuentas móviles', icon: 'badge', url: '/Farmers' },
        { label: 'Catálogos Maestros', sub: 'Razas, patologías y farmacovigilancia', icon: 'category', url: '/Catalogs' },
        { label: 'Auditoría Sync', sub: 'Bitácora móvil offline y cobertura GPS', icon: 'sync_alt', url: '/SyncLogs' },
        { label: 'Usuarios Web & Roles', sub: 'Supervisores y administradores', icon: 'admin_panel_settings', url: '/Settings/Users', adminOnly: true }
    ];
    const isCurrentAdmin = () => (document.body && document.body.dataset.userRole === 'Administrador');

    let cmdkTimer = null;
    let cmdkAbort = null;
    let cmdkOpener = null;
    let cmdkActiveIndex = 0;

    function openCommandPalette() {
        const modal = document.getElementById('cmdk-modal');
        const input = document.getElementById('cmdk-input');
        if (!modal || !input) return;
        if (document.activeElement && document.activeElement !== document.body) {
            cmdkOpener = document.activeElement;
        }
        modal.classList.remove('hidden');
        modal.setAttribute('aria-hidden', 'false');
        syncBodyScrollLock();
        input.value = '';
        cmdkActiveIndex = 0;
        renderCommandResults('', { animals: [], farms: [], farmers: [] });
        setTimeout(() => input.focus(), 30);
    }

    function closeCommandPalette() {
        const modal = document.getElementById('cmdk-modal');
        if (!modal || modal.classList.contains('hidden')) return;
        modal.classList.add('hidden');
        modal.setAttribute('aria-hidden', 'true');
        syncBodyScrollLock();
        if (cmdkAbort) {
            cmdkAbort.abort();
            cmdkAbort = null;
        }
        if (cmdkOpener && typeof cmdkOpener.focus === 'function' && document.contains(cmdkOpener)) {
            setTimeout(() => cmdkOpener.focus(), 20);
        }
    }

    function renderCommandResults(query, remote) {
        const box = document.getElementById('cmdk-results');
        if (!box) return;
        const term = (query || '').trim().toLowerCase();
        const STATIC_MODULES = ALL_STATIC_MODULES.filter(m => !m.adminOnly || isCurrentAdmin());
        const modMatches = STATIC_MODULES.filter(m =>
            !term || m.label.toLowerCase().includes(term) || m.sub.toLowerCase().includes(term)
        ).slice(0, term ? 4 : 6);

        const sections = [];
        if (modMatches.length > 0) {
            sections.push(`<div class="cmdk-group-title">Módulos del Portal</div>` +
                modMatches.map(m => `
                    <a href="${escapeHtml(m.url)}" class="cmdk-item" data-cmdk-item>
                        <span class="flex items-center gap-2.5 min-w-0">
                            <span class="material-symbols-outlined text-base text-blue-700">${escapeHtml(m.icon)}</span>
                            <span class="min-w-0">
                                <strong class="block text-xs font-bold truncate">${escapeHtml(m.label)}</strong>
                                <span class="block text-[11px] text-slate-500 truncate">${escapeHtml(m.sub)}</span>
                            </span>
                        </span>
                        <span class="material-symbols-outlined text-sm text-slate-400">arrow_forward</span>
                    </a>`).join(''));
        }

        const remoteGroups = [
            { title: 'Semovientes (Aretes)', icon: 'agriculture', color: 'text-emerald-700', items: (remote && remote.animals) || [] },
            { title: 'Fincas Productivas', icon: 'cottage', color: 'text-blue-700', items: (remote && remote.farms) || [] },
            { title: 'Ganaderos', icon: 'badge', color: 'text-teal-700', items: (remote && remote.farmers) || [] }
        ];

        remoteGroups.forEach(g => {
            if (!g.items.length) return;
            sections.push(`<div class="cmdk-group-title">${escapeHtml(g.title)}</div>` +
                g.items.map(it => `
                    <a href="${escapeHtml(it.url)}" class="cmdk-item" data-cmdk-item>
                        <span class="flex items-center gap-2.5 min-w-0">
                            <span class="material-symbols-outlined text-base ${g.color}">${g.icon}</span>
                            <span class="min-w-0">
                                <strong class="block text-xs font-bold truncate">${escapeHtml(it.label)}</strong>
                                <span class="block text-[11px] text-slate-500 truncate">${escapeHtml(it.sub)}</span>
                            </span>
                        </span>
                        <span class="material-symbols-outlined text-sm text-slate-400">open_in_new</span>
                    </a>`).join(''));
        });

        box.innerHTML = sections.length
            ? sections.join('')
            : `<div class="p-6 text-center text-xs text-slate-500">Sin resultados para "<strong>${escapeHtml(query)}</strong>".</div>`;

        updateCmdkActiveItem(0);
    }

    function updateCmdkActiveItem(idx) {
        const items = Array.from(document.querySelectorAll('#cmdk-results [data-cmdk-item]'));
        if (!items.length) {
            cmdkActiveIndex = 0;
            return;
        }
        cmdkActiveIndex = (idx + items.length) % items.length;
        items.forEach((el, i) => el.classList.toggle('active', i === cmdkActiveIndex));
        if (items[cmdkActiveIndex] && typeof items[cmdkActiveIndex].scrollIntoView === 'function') {
            items[cmdkActiveIndex].scrollIntoView({ block: 'nearest' });
        }
    }

    function onCommandSearchInput(value) {
        if (cmdkTimer) clearTimeout(cmdkTimer);
        const q = (value || '').trim();
        renderCommandResults(q, { animals: [], farms: [], farmers: [] });
        if (!q) return;

        cmdkTimer = setTimeout(() => {
            if (cmdkAbort) cmdkAbort.abort();
            cmdkAbort = new AbortController();
            fetch('/api/global-search?q=' + encodeURIComponent(q), { signal: cmdkAbort.signal })
                .then(r => r.ok ? r.json() : null)
                .then(data => {
                    if (data) renderCommandResults(q, data);
                })
                .catch(() => { });
        }, 220);
    }

    document.addEventListener('DOMContentLoaded', function () {
        try {
            if (localStorage.getItem('gnic_sidebar_collapsed') === '1') {
                const container = document.querySelector('.app-container');
                if (container) container.classList.add('sidebar-collapsed');
                updateSidebarToggleIcon(true);
            }
        } catch (_) { }

        const cmdkInput = document.getElementById('cmdk-input');
        if (cmdkInput) {
            cmdkInput.addEventListener('input', e => onCommandSearchInput(e.target.value));
            cmdkInput.addEventListener('keydown', e => {
                if (e.key === 'ArrowDown') {
                    e.preventDefault();
                    updateCmdkActiveItem(cmdkActiveIndex + 1);
                } else if (e.key === 'ArrowUp') {
                    e.preventDefault();
                    updateCmdkActiveItem(cmdkActiveIndex - 1);
                } else if (e.key === 'Enter') {
                    const activeEl = document.querySelector('#cmdk-results [data-cmdk-item].active');
                    if (activeEl) {
                        e.preventDefault();
                        global.location.href = activeEl.getAttribute('href');
                    }
                }
            });
        }

        if (document.getElementById('sidebar')) {
            fetch('/api/nav-telemetry')
                .then(r => r.ok ? r.json() : null)
                .then(t => {
                    if (!t) return;
                    const bind = (id, val) => {
                        const el = document.getElementById(id);
                        if (!el) return;
                        if (Number(val) > 0) {
                            el.textContent = String(val);
                            el.classList.remove('hidden');
                        } else {
                            el.classList.add('hidden');
                        }
                    };
                    bind('nav-badge-retiros', t.retirosActivos);
                    bind('nav-badge-repro', t.proximosPartos30d);
                    bind('nav-badge-sync', t.syncHoy);
                })
                .catch(() => { });
        }
    });

    document.addEventListener('keydown', function (e) {
        if ((e.ctrlKey || e.metaKey) && e.key.toLowerCase() === 'k') {
            if (document.getElementById('cmdk-modal')) {
                e.preventDefault();
                const modal = document.getElementById('cmdk-modal');
                if (modal.classList.contains('hidden')) openCommandPalette();
                else closeCommandPalette();
            }
            return;
        }
        if (e.key === 'Escape') {
            const cmdk = document.getElementById('cmdk-modal');
            if (cmdk && !cmdk.classList.contains('hidden')) {
                closeCommandPalette();
                return;
            }
        }
    });

    let pendingConfirmForm = null;

    function confirmFormSubmit(form, message, title) {
        const modal = document.getElementById('modal-confirm-exec');
        if (!modal || !form) return true;
        pendingConfirmForm = form;
        const titleEl = document.getElementById('confirm-exec-title');
        const msgEl = document.getElementById('confirm-exec-message');
        if (titleEl) titleEl.textContent = title || 'Confirmar acción';
        if (msgEl) msgEl.textContent = message || '¿Confirmas ejecutar esta operación?';
        openModal('modal-confirm-exec');
        return false;
    }

    document.addEventListener('click', function (e) {
        const confirmBtn = e.target.closest('#confirm-exec-accept');
        if (confirmBtn && pendingConfirmForm) {
            const targetForm = pendingConfirmForm;
            pendingConfirmForm = null;
            closeModal('modal-confirm-exec');
            targetForm.submit();
        }
    });

    global.escapeHtml = escapeHtml;
    global.openModal = openModal;
    global.closeModal = closeModal;
    global.confirmFormSubmit = confirmFormSubmit;
    global.toggleSidebar = toggleSidebar;
    global.toggleDesktopSidebar = toggleDesktopSidebar;
    global.openCommandPalette = openCommandPalette;
    global.closeCommandPalette = closeCommandPalette;
    global.syncBodyScrollLock = syncBodyScrollLock;
    global.togglePasswordField = togglePasswordField;
})(window);
