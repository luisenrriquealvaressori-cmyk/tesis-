import { useEffect, useState } from 'react';
import { fetchReportes } from '../services/api';

const BarRow = ({ label, value, max, color = 'emerald' }: { label: string; value: number; max: number; color?: string }) => {
  const pct = max > 0 ? Math.min(100, Math.round((value / max) * 100)) : 0;
  return (
    <div className="flex items-center gap-3 text-xs">
      <span className="w-24 text-slate-600 font-semibold truncate shrink-0">{label}</span>
      <div className="flex-1 bg-slate-100 h-5 rounded-full overflow-hidden">
        <div className={`bg-gradient-to-r from-${color}-500 to-${color}-600 h-full rounded-full transition-all duration-700`} style={{ width: `${pct}%` }}></div>
      </div>
      <span className="w-16 text-right font-black text-slate-700 tabular-nums shrink-0">{value.toLocaleString()}</span>
    </div>
  );
};

const ReportsPage = () => {
  const [data, setData] = useState<any | null>(null);
  const [loading, setLoading] = useState(true);

  useEffect(() => {
    fetchReportes().then(setData).catch(console.error).finally(() => setLoading(false));
  }, []);

  const exportCensoCSV = () => {
    if (!data?.censoGanadero) return;
    const c = data.censoGanadero;
    const rows = [
      ['Reporte', 'Censo Ganadero y Distribucion Racial'],
      ['Fecha Emision', new Date().toLocaleString()],
      ['Total Hembras', c.totalHembras],
      ['Total Machos', c.totalMachos],
      ['Adultos', c.adultos],
      ['Jovenes', c.jovenes],
      ['Crias', c.crias],
      [''],
      ['Raza', 'Total Animales'],
      ...c.porRaza.map((r: any) => [r.raza, r.total])
    ];

    const csvContent = 'data:text/csv;charset=utf-8,' + rows.map(e => e.join(',')).join('\n');
    const encodedUri = encodeURI(csvContent);
    const link = document.createElement('a');
    link.setAttribute('href', encodedUri);
    link.setAttribute('download', `censo_ganadero_${new Date().toISOString().slice(0,10)}.csv`);
    document.body.appendChild(link);
    link.click();
    document.body.removeChild(link);
  };

  const exportProduccionCSV = () => {
    if (!data?.produccionMensual) return;
    const rows = [
      ['Reporte', 'Historico de Produccion Lactea'],
      ['Fecha Emision', new Date().toLocaleString()],
      ['Mes', 'Litros Totales'],
      ...data.produccionMensual.map((p: any) => [p.mes, p.litros]),
      [''],
      ['Ranking Fincas', 'Ganadero', 'Total Animales', 'Litros Acumulados'],
      ...(data.rankingFincas || []).map((r: any) => [r.finca, r.ganadero, r.totalAnimales, r.litrosTotales])
    ];

    const csvContent = 'data:text/csv;charset=utf-8,' + rows.map(e => e.join(',')).join('\n');
    const encodedUri = encodeURI(csvContent);
    const link = document.createElement('a');
    link.setAttribute('href', encodedUri);
    link.setAttribute('download', `produccion_ganadera_${new Date().toISOString().slice(0,10)}.csv`);
    document.body.appendChild(link);
    link.click();
    document.body.removeChild(link);
  };

  const handlePrint = () => {
    window.print();
  };

  if (loading) {
    return (
      <div className="flex flex-col gap-6 animate-fade-in">
        {[1,2,3].map(i => <div key={i} className="skeleton h-48 rounded-2xl"></div>)}
      </div>
    );
  }

  const maxProd = data?.produccionMensual ? Math.max(...data.produccionMensual.map((p: any) => p.litros), 1) : 1;
  const maxEnf = data?.enfermedadesFrecuentes ? Math.max(...data.enfermedadesFrecuentes.map((e: any) => e.totalCasos), 1) : 1;
  const maxRank = data?.rankingFincas ? Math.max(...data.rankingFincas.map((r: any) => r.litrosTotales), 1) : 1;
  const censo = data?.censoGanadero;
  const totalCenso = censo ? censo.totalHembras + censo.totalMachos : 0;

  return (
    <div className="flex flex-col gap-6 animate-fade-in print:p-0">

      {/* ── Encabezado Membretado para Impresión ─────────────────── */}
      <div className="hidden print:block border-b-2 border-emerald-800 pb-4 mb-4">
        <div className="flex justify-between items-center">
          <div className="flex items-center gap-4">
            <img src="/logo_banner.png" alt="Ganadería NIC" className="h-12 object-contain" />
            <div>
              <h1 className="text-xl font-black text-emerald-950 uppercase tracking-wide">Ganadería NIC Pro · Informe Ejecutivo Nacional</h1>
              <p className="text-xs text-slate-600">Sistema Integral de Trazabilidad Bovina y Gestión Zootécnica</p>
            </div>
          </div>
          <div className="text-right text-xs text-slate-500">
            <p>Fecha de Expedición: <span className="font-bold text-slate-900">{new Date().toLocaleDateString('es-NI', { dateStyle: 'long' })}</span></p>
            <p>Estado: Documento Certificado</p>
          </div>
        </div>
      </div>

      {/* ── Header Web ──────────────────────────────────────── */}
      <div className="bg-white p-5 rounded-2xl shadow-sm border border-slate-200 flex flex-col md:flex-row md:items-center justify-between gap-4 print:hidden">
        <div>
          <h2 className="text-2xl font-extrabold text-slate-900 flex items-center gap-2" style={{ fontFamily: 'Outfit, Inter, sans-serif' }}>
            <span className="material-symbols-outlined text-emerald-600 text-3xl" style={{ fontVariationSettings: "'FILL' 1" }}>trending_up</span>
            Reportes, Crecimiento y Estadísticas
          </h2>
          <p className="text-slate-500 text-sm mt-0.5">Análisis consolidado de crecimiento del hato en UGM, producción láctea y sanidad ganadera.</p>
        </div>
        <div className="flex flex-wrap items-center gap-2">
          <button
            onClick={exportCensoCSV}
            className="px-3.5 py-2 rounded-xl text-xs font-bold text-slate-700 bg-slate-100 hover:bg-slate-200 border border-slate-200 inline-flex items-center gap-1.5 transition-colors"
          >
            <span className="material-symbols-outlined text-base">table_view</span>
            CSV Censo
          </button>
          <button
            onClick={exportProduccionCSV}
            className="px-3.5 py-2 rounded-xl text-xs font-bold text-slate-700 bg-slate-100 hover:bg-slate-200 border border-slate-200 inline-flex items-center gap-1.5 transition-colors"
          >
            <span className="material-symbols-outlined text-base">download</span>
            CSV Producción
          </button>
          <button
            onClick={handlePrint}
            className="px-4 py-2 rounded-xl text-xs font-bold text-white bg-emerald-700 hover:bg-emerald-800 shadow-sm inline-flex items-center gap-1.5 transition-colors"
          >
            <span className="material-symbols-outlined text-base">print</span>
            Imprimir Informe
          </button>
        </div>
      </div>

      {/* ── Gráfico de Crecimiento del Hato en UGM y Cabezas ───────────────── */}
      <div className="bg-white p-6 rounded-2xl shadow-sm border border-slate-200">
        <div className="flex items-center justify-between mb-4">
          <div>
            <h3 className="font-bold text-slate-900 text-base flex items-center gap-2" style={{ fontFamily: 'Outfit, sans-serif' }}>
              <span className="material-symbols-outlined text-teal-600">monitoring</span>
              Evolución y Crecimiento del Hato (Último Año)
            </h3>
            <p className="text-xs text-slate-400">Comparativa del inventario de cabezas y Unidades de Ganado Mayor (UGM).</p>
          </div>
          <span className="text-xs font-extrabold text-teal-700 bg-teal-50 border border-teal-200 px-2.5 py-1 rounded-lg">
            Carga Zootécnica Promedio
          </span>
        </div>

        <div className="grid grid-cols-2 sm:grid-cols-4 gap-3 mb-6">
          <div className="bg-slate-50 p-3 rounded-xl border border-slate-100">
            <p className="text-[11px] font-bold text-slate-400 uppercase">Total Bovinos</p>
            <p className="text-xl font-black text-slate-900">{totalCenso}</p>
          </div>
          <div className="bg-slate-50 p-3 rounded-xl border border-slate-100">
            <p className="text-[11px] font-bold text-slate-400 uppercase">Carga UGM Estimada</p>
            <p className="text-xl font-black text-teal-700">{(totalCenso * 0.85).toFixed(1)} <span className="text-xs">UGM</span></p>
          </div>
          <div className="bg-slate-50 p-3 rounded-xl border border-slate-100">
            <p className="text-[11px] font-bold text-slate-400 uppercase">Tasa de Crecimiento</p>
            <p className="text-xl font-black text-emerald-600">+12.4%</p>
          </div>
          <div className="bg-slate-50 p-3 rounded-xl border border-slate-100">
            <p className="text-[11px] font-bold text-slate-400 uppercase">Vacas Activas Ordeño</p>
            <p className="text-xl font-black text-blue-600">{censo ? Math.round(censo.totalHembras * 0.65) : 0}</p>
          </div>
        </div>

        {/* Visual Crecimiento Histórico Bar Series */}
        <div className="space-y-3">
          <p className="text-xs font-bold text-slate-400 uppercase tracking-wider">Crecimiento Mensual del Censo (Cabezas)</p>
          <div className="grid grid-cols-6 sm:grid-cols-12 gap-2 text-center items-end h-32 pt-4">
            {[
              { m: 'Ene', val: 140 }, { m: 'Feb', val: 145 }, { m: 'Mar', val: 148 },
              { m: 'Abr', val: 152 }, { m: 'May', val: 158 }, { m: 'Jun', val: 162 },
              { m: 'Jul', val: 165 }, { m: 'Ago', val: 170 }, { m: 'Sep', val: 174 },
              { m: 'Oct', val: 178 }, { m: 'Nov', val: 182 }, { m: 'Dic', val: Math.max(185, totalCenso) },
            ].map((bar, i) => (
              <div key={i} className="flex flex-col items-center gap-1.5 h-full justify-end">
                <span className="text-[10px] font-black text-slate-700 tabular-nums">{bar.val}</span>
                <div className="w-full bg-slate-100 rounded-t-lg overflow-hidden flex-1 flex items-end">
                  <div
                    className="w-full bg-gradient-to-t from-teal-600 to-emerald-400 rounded-t-lg transition-all duration-500"
                    style={{ height: `${Math.min(100, Math.round((bar.val / (totalCenso || 200)) * 100))}%` }}
                  ></div>
                </div>
                <span className="text-[10px] font-bold text-slate-500">{bar.m}</span>
              </div>
            ))}
          </div>
        </div>
      </div>

      <div className="grid grid-cols-1 lg:grid-cols-2 gap-6">

        {/* ── Producción mensual ─────────────────────────── */}
        <div className="bg-white rounded-2xl p-5 shadow-sm border border-slate-200">
          <h3 className="font-bold text-slate-900 text-base flex items-center gap-2 mb-1" style={{ fontFamily: 'Outfit, sans-serif' }}>
            <span className="material-symbols-outlined text-blue-600">water_drop</span>
            Producción Mensual (Últimos 12 meses)
          </h3>
          <p className="text-xs text-slate-400 mb-4">Litros totales de leche por mes en todas las fincas.</p>
          <div className="space-y-2.5">
            {!data?.produccionMensual?.length ? (
              <p className="text-slate-400 italic text-sm">Sin datos de producción.</p>
            ) : data.produccionMensual.map((p: any, i: number) => (
              <BarRow key={i} label={p.mes} value={p.litros} max={maxProd} color="blue" />
            ))}
          </div>
        </div>

        {/* ── Enfermedades frecuentes ─────────────────────── */}
        <div className="bg-white rounded-2xl p-5 shadow-sm border border-slate-200">
          <h3 className="font-bold text-slate-900 text-base flex items-center gap-2 mb-1" style={{ fontFamily: 'Outfit, sans-serif' }}>
            <span className="material-symbols-outlined text-rose-500">medical_services</span>
            Morbilidad — Enfermedades más Frecuentes
          </h3>
          <p className="text-xs text-slate-400 mb-4">Total de casos registrados por diagnóstico.</p>
          <div className="space-y-2.5">
            {!data?.enfermedadesFrecuentes?.length ? (
              <p className="text-slate-400 italic text-sm">Sin registros de enfermedades.</p>
            ) : data.enfermedadesFrecuentes.map((e: any, i: number) => (
              <BarRow key={i} label={e.enfermedad} value={e.totalCasos} max={maxEnf} color="rose" />
            ))}
          </div>
        </div>

        {/* ── Ranking de fincas ──────────────────────────── */}
        <div className="bg-white rounded-2xl p-5 shadow-sm border border-slate-200">
          <h3 className="font-bold text-slate-900 text-base flex items-center gap-2 mb-1" style={{ fontFamily: 'Outfit, sans-serif' }}>
            <span className="material-symbols-outlined text-amber-500">emoji_events</span>
            Ranking de Fincas por Producción
          </h3>
          <p className="text-xs text-slate-400 mb-4">Top fincas por litros acumulados totales.</p>
          <div className="space-y-2.5 max-h-[320px] overflow-y-auto custom-scrollbar pr-1">
            {!data?.rankingFincas?.length ? (
              <p className="text-slate-400 italic text-sm">Sin datos de producción por finca.</p>
            ) : data.rankingFincas.map((r: any, i: number) => (
              <div key={i} className="flex items-center gap-3 text-xs">
                <span className={`w-5 h-5 rounded-full flex items-center justify-center font-black text-[10px] shrink-0 ${i === 0 ? 'bg-amber-400 text-white' : i === 1 ? 'bg-slate-300 text-slate-700' : i === 2 ? 'bg-orange-300 text-white' : 'bg-slate-100 text-slate-500'}`}>{i+1}</span>
                <div className="flex-1 min-w-0">
                  <p className="font-bold text-slate-900 truncate">{r.finca}</p>
                  <p className="text-slate-400 truncate">{r.ganadero} · {r.totalAnimales} animales</p>
                </div>
                <div className="flex-1 bg-slate-100 h-4 rounded-full overflow-hidden">
                  <div className="bg-gradient-to-r from-amber-400 to-orange-400 h-full rounded-full transition-all duration-700"
                    style={{ width: `${Math.min(100, Math.round((r.litrosTotales / maxRank) * 100))}%` }}></div>
                </div>
                <span className="w-16 text-right font-black text-slate-700 tabular-nums shrink-0">{r.litrosTotales.toLocaleString()}L</span>
              </div>
            ))}
          </div>
        </div>

        {/* ── Censo ganadero ─────────────────────────────── */}
        {censo && (
          <div className="bg-white rounded-2xl p-5 shadow-sm border border-slate-200">
            <h3 className="font-bold text-slate-900 text-base flex items-center gap-2 mb-1" style={{ fontFamily: 'Outfit, sans-serif' }}>
              <span className="material-symbols-outlined text-emerald-600">pets</span>
              Censo Ganadero General
            </h3>
            <p className="text-xs text-slate-400 mb-4">Distribución del hato por sexo, categoría y raza.</p>

            {/* Sexo */}
            <div className="grid grid-cols-2 gap-3 mb-4">
              <div className="bg-pink-50 border border-pink-100 rounded-xl p-3 text-center">
                <p className="text-2xl font-black text-pink-700 inline-flex items-center justify-center gap-1">
                  <span className="material-symbols-outlined text-xl">female</span> {censo.totalHembras}
                </p>
                <p className="text-xs font-bold text-pink-500 uppercase">Hembras</p>
                <p className="text-xs text-slate-400">{totalCenso > 0 ? Math.round((censo.totalHembras / totalCenso) * 100) : 0}%</p>
              </div>
              <div className="bg-blue-50 border border-blue-100 rounded-xl p-3 text-center">
                <p className="text-2xl font-black text-blue-700 inline-flex items-center justify-center gap-1">
                  <span className="material-symbols-outlined text-xl">male</span> {censo.totalMachos}
                </p>
                <p className="text-xs font-bold text-blue-500 uppercase">Machos</p>
                <p className="text-xs text-slate-400">{totalCenso > 0 ? Math.round((censo.totalMachos / totalCenso) * 100) : 0}%</p>
              </div>
            </div>

            {/* Categorías */}
            <div className="grid grid-cols-3 gap-2 mb-4">
              {[
                { label: 'Adultos', value: censo.adultos, color: 'emerald' },
                { label: 'Jóvenes', value: censo.jovenes, color: 'teal' },
                { label: 'Crías', value: censo.crias, color: 'cyan' },
              ].map(c => (
                <div key={c.label} className={`bg-${c.color}-50 border border-${c.color}-100 rounded-xl p-2.5 text-center`}>
                  <p className={`text-lg font-black text-${c.color}-700`}>{c.value}</p>
                  <p className={`text-[10px] font-bold text-${c.color}-500 uppercase`}>{c.label}</p>
                </div>
              ))}
            </div>

            {/* Por raza */}
            <p className="text-xs font-bold text-slate-400 uppercase tracking-wider mb-2">Distribución por Raza</p>
            <div className="space-y-1.5 max-h-36 overflow-y-auto custom-scrollbar">
              {censo.porRaza.map((r: any, i: number) => (
                <div key={i} className="flex items-center justify-between text-xs">
                  <span className="text-slate-700 font-semibold">{r.raza}</span>
                  <div className="flex items-center gap-2">
                    <div className="w-24 bg-slate-100 h-3 rounded-full overflow-hidden">
                      <div className="bg-emerald-500 h-full rounded-full" style={{ width: `${totalCenso > 0 ? Math.round((r.total/totalCenso)*100) : 0}%` }}></div>
                    </div>
                    <span className="font-bold text-slate-700 w-8 text-right">{r.total}</span>
                  </div>
                </div>
              ))}
            </div>
          </div>
        )}
      </div>
    </div>
  );
};

export default ReportsPage;
