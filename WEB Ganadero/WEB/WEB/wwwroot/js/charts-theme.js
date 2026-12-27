// Motor visual compartido para gráficas Chart.js de Ganadería NIC (Paleta Mate)
(function (global) {
    'use strict';

    const PALETTE = {
        blue: '#294e70',
        blueDark: '#294e70',
        blueMid: '#35628b',
        blueSoft: '#6e99c3',
        blueTint: 'rgba(53, 98, 139, 0.14)',
        greenDark: '#2f5c47',
        green: '#3c7359',
        greenMid: '#4e8a6e',
        greenTint: 'rgba(60, 115, 89, 0.14)',
        teal: '#3d6974',
        tealTint: 'rgba(61, 105, 116, 0.14)',
        amber: '#996b2b',
        amberTint: 'rgba(153, 107, 43, 0.16)',
        crimson: '#9e414d',
        danger: '#9e414d',
        dangerTint: 'rgba(158, 65, 77, 0.15)',
        indigo: '#4a5a8a',
        slate: '#64748b',
        grid: '#edf2f6',
        border: '#dfe6ed'
    };

    const SERIES_COLORS = [
        '#294e70',
        '#3c7359',
        '#3d6974',
        '#b5843a',
        '#4c7ca8',
        '#4e8a6e',
        '#9e414d',
        '#4a5a8a'
    ];

    const emptyStatePlugin = {
        id: 'ganaderiaEmptyState',
        afterDraw(chart) {
            const datasets = (chart.data && chart.data.datasets) || [];
            const hasData = datasets.some(ds =>
                (ds.data || []).some(pt => {
                    if (pt == null) return false;
                    if (typeof pt === 'object') return pt.x != null || pt.y != null;
                    return Number(pt) !== 0;
                })
            );
            if (hasData) return;

            const { ctx, width, height } = chart;
            ctx.save();
            ctx.fillStyle = 'rgba(255, 255, 255, 0.78)';
            ctx.fillRect(0, 0, width, height);
            ctx.textAlign = 'center';
            ctx.textBaseline = 'middle';
            ctx.fillStyle = PALETTE.slate;
            ctx.font = "600 12px 'Plus Jakarta Sans', sans-serif";
            const msg = (chart.options && chart.options.plugins && chart.options.plugins.emptyText)
                || 'Sin datos registrados para el filtro actual';
            ctx.fillText(msg, width / 2, height / 2);
            ctx.restore();
        }
    };

    const registry = new Map();

    function applyDefaults() {
        if (typeof global.Chart === 'undefined') return;
        global.Chart.defaults.font.family = "'Plus Jakarta Sans', -apple-system, BlinkMacSystemFont, sans-serif";
        global.Chart.defaults.color = '#465a6e';
        global.Chart.defaults.plugins.tooltip.backgroundColor = '#1b3249';
        global.Chart.defaults.plugins.tooltip.titleColor = '#ffffff';
        global.Chart.defaults.plugins.tooltip.bodyColor = '#e0ebf5';
        global.Chart.defaults.plugins.tooltip.borderColor = PALETTE.blueMid;
        global.Chart.defaults.plugins.tooltip.borderWidth = 1;
        global.Chart.defaults.plugins.tooltip.padding = 10;
        global.Chart.defaults.plugins.tooltip.cornerRadius = 10;
    }

    function destroy(canvasId) {
        const existing = registry.get(canvasId);
        if (existing) {
            existing.destroy();
            registry.delete(canvasId);
        }
    }

    function render(canvasId, config) {
        if (typeof global.Chart === 'undefined') return null;
        const canvas = document.getElementById(canvasId);
        if (!canvas) return null;

        applyDefaults();
        destroy(canvasId);

        const plugins = Array.isArray(config.plugins) ? config.plugins.slice() : [];
        if (!plugins.some(p => p && p.id === 'ganaderiaEmptyState')) {
            plugins.push(emptyStatePlugin);
        }

        const mergedConfig = Object.assign({}, config, {
            plugins,
            options: Object.assign(
                {
                    responsive: true,
                    maintainAspectRatio: false
                },
                config.options || {}
            )
        });

        const instance = new global.Chart(canvas.getContext('2d'), mergedConfig);
        registry.set(canvasId, instance);
        return instance;
    }

    function get(canvasId) {
        return registry.get(canvasId) || null;
    }

    function downloadPng(canvasId, filename) {
        const canvas = document.getElementById(canvasId);
        if (!canvas) return;
        const exportCanvas = document.createElement('canvas');
        exportCanvas.width = canvas.width;
        exportCanvas.height = canvas.height;
        const ectx = exportCanvas.getContext('2d');
        ectx.fillStyle = '#ffffff';
        ectx.fillRect(0, 0, exportCanvas.width, exportCanvas.height);
        ectx.drawImage(canvas, 0, 0);
        const link = document.createElement('a');
        link.download = filename || (canvasId + '.png');
        link.href = exportCanvas.toDataURL('image/png', 1.0);
        link.click();
    }

    global.GanaderiaCharts = {
        PALETTE,
        SERIES_COLORS,
        emptyStatePlugin,
        render,
        destroy,
        get,
        downloadPng
    };
})(window);
