import { useState, useEffect } from 'react';
import { fetchPlanificacionReproductivaGlobal, crearEventoReproductivoApi } from '../services/api';

interface AnimalGestation {
  id: string;
  animalId: string;
  identificacion: string;
  fincaNombre: string;
  fincaId: string;
  razaNombre: string;
  tipoEvento: string;
  fechaServicio: string;
  diasGestacion: number;
  trimestre: 1 | 2 | 3;
  fechaEstimadaSecado: string;
  fechaEstimadaParto: string;
  diasRestantesParto: number;
  estadoAlerta: 'URGENTE' | 'PROXIMO' | 'NORMAL';
  observaciones?: string;
}

const ReproductionPlanning = () => {
  const [gestaciones, setGestaciones] = useState<AnimalGestation[]>([]);
  const [loading, setLoading] = useState(true);
  const [filterTrimestre, setFilterTrimestre] = useState<string>('ALL');
  const [searchQuery, setSearchQuery] = useState('');
  const [filterFinca, setFilterFinca] = useState<string>('ALL');

  // Modal para registrar evento reproductivo
  const [selectedCowForEvent, setSelectedCowForEvent] = useState<AnimalGestation | null>(null);
  const [tipoEventoModal, setTipoEventoModal] = useState<string>('Parto');
  const [fechaEventoModal, setFechaEventoModal] = useState<string>(new Date().toISOString().slice(0, 10));
  const [observacionesModal, setObservacionesModal] = useState<string>('');
  const [savingEvent, setSavingEvent] = useState(false);

  const loadData = async () => {
    try {
      setLoading(true);
      const data = await fetchPlanificacionReproductivaGlobal();
      const formatted: AnimalGestation[] = data.map((d: any) => ({
        id: d.id,
        animalId: d.animalId,
        identificacion: d.identificacion,
        fincaNombre: d.fincaNombre,
        fincaId: d.fincaId,
        razaNombre: d.razaNombre,
        tipoEvento: d.tipoEvento || 'Inseminación',
        fechaServicio: d.fechaServicio ? d.fechaServicio.slice(0, 10) : '—',
        diasGestacion: d.diasGestacion || 0,
        trimestre: (d.trimestre as 1 | 2 | 3) || 1,
        fechaEstimadaSecado: d.fechaEstimadaSecado ? d.fechaEstimadaSecado.slice(0, 10) : '—',
        fechaEstimadaParto: d.fechaEstimadaParto ? d.fechaEstimadaParto.slice(0, 10) : '—',
        diasRestantesParto: d.diasRestantesParto ?? 0,
        estadoAlerta: d.estadoAlerta || 'NORMAL',
        observaciones: d.observaciones,
      }));
      setGestaciones(formatted);
    } catch (error) {
      console.error('Error cargando planificación reproductiva', error);
    } finally {
      setLoading(false);
    }
  };

  useEffect(() => {
    loadData();
  }, []);

  // Lista de fincas únicas para filtro
  const fincasUnicas = Array.from(new Set(gestaciones.map((g) => g.fincaNombre))).filter(Boolean);

  // Filtrado dinámico
  const gestacionesFiltradas = gestaciones.filter((g) => {
    const matchSearch =
      g.identificacion.toLowerCase().includes(searchQuery.toLowerCase()) ||
      g.fincaNombre.toLowerCase().includes(searchQuery.toLowerCase()) ||
      g.razaNombre.toLowerCase().includes(searchQuery.toLowerCase());

    const matchFinca = filterFinca === 'ALL' || g.fincaNombre === filterFinca;

    let matchTrimestre = true;
    if (filterTrimestre === '1') matchTrimestre = g.trimestre === 1;
    if (filterTrimestre === '2') matchTrimestre = g.trimestre === 2;
    if (filterTrimestre === '3') matchTrimestre = g.trimestre === 3;
    if (filterTrimestre === 'URGENT') matchTrimestre = g.diasRestantesParto <= 30;

    return matchSearch && matchFinca && matchTrimestre;
  });

  // KPIs
  const totalPreñadas = gestaciones.length;
  const partosProximos30Dias = gestaciones.filter((g) => g.diasRestantesParto <= 30).length;
  const vacasSecadoMes = gestaciones.filter((g) => {
    const hoy = new Date();
    const secado = new Date(g.fechaEstimadaSecado);
    const diff = (secado.getTime() - hoy.getTime()) / (1000 * 3600 * 24);
    return diff >= 0 && diff <= 30;
  }).length;
  const promedioDiasGestacion = Math.round(
    gestaciones.reduce((acc, curr) => acc + curr.diasGestacion, 0) / (totalPreñadas || 1)
  );

  const handleExportCSV = () => {
    if (gestacionesFiltradas.length === 0) return;
    const rows = [
      ['Arete', 'Finca', 'Raza', 'Evento Base', 'Fecha Servicio', 'Dias Gestacion', 'Trimestre', 'Fecha Secado (-60d)', 'FEP (+283d)', 'Dias Restantes', 'Alerta'],
      ...gestacionesFiltradas.map(g => [
        g.identificacion,
        g.fincaNombre,
        g.razaNombre,
        g.tipoEvento,
        g.fechaServicio,
        g.diasGestacion,
        g.trimestre,
        g.fechaEstimadaSecado,
        g.fechaEstimadaParto,
        g.diasRestantesParto,
        g.estadoAlerta
      ])
    ];
    const csvContent = 'data:text/csv;charset=utf-8,' + rows.map(e => e.join(',')).join('\n');
    const encodedUri = encodeURI(csvContent);
    const link = document.createElement('a');
    link.setAttribute('href', encodedUri);
    link.setAttribute('download', `calendario_reproductivo_${new Date().toISOString().slice(0, 10)}.csv`);
    document.body.appendChild(link);
    link.click();
    document.body.removeChild(link);
  };

  const handleSaveEvento = async () => {
    if (!selectedCowForEvent) return;
    try {
      setSavingEvent(true);
      await crearEventoReproductivoApi({
        animalId: selectedCowForEvent.animalId,
        tipoEvento: tipoEventoModal,
        fechaEvento: new Date(fechaEventoModal).toISOString(),
        observaciones: observacionesModal
      });
      setSelectedCowForEvent(null);
      setObservacionesModal('');
      loadData();
    } catch (e: any) {
      alert(e.message || 'Error al registrar evento reproductivo');
    } finally {
      setSavingEvent(false);
    }
  };

  return (
    <div className="flex flex-col gap-6 animate-fade-in pb-12">
      {/* ── Banner de Encabezado ────────────────────────────────────────── */}
      <div className="bg-gradient-to-r from-emerald-900 via-teal-900 to-slate-900 p-6 rounded-3xl shadow-xl text-white border border-emerald-700/30 flex flex-col md:flex-row items-start md:items-center justify-between gap-4">
        <div>
          <div className="flex items-center gap-2 mb-1">
            <span className="bg-emerald-500/20 text-emerald-300 border border-emerald-400/30 text-xs font-extrabold px-3 py-1 rounded-full uppercase tracking-wider">
              Control Reproductivo Zootécnico
            </span>
          </div>
          <h2 className="text-3xl font-extrabold tracking-tight" style={{ fontFamily: 'Outfit, sans-serif' }}>
            Plan Reproductivo y Calendario de Partos
          </h2>
          <p className="text-emerald-100/80 text-sm mt-1 max-w-2xl">
            Proyección gestacional (FEP = Fecha Inseminación + 283 días), planificación de período seco y alertas de alumbramiento por finca.
          </p>
        </div>
        <div className="flex items-center gap-2">
          <button
            onClick={handleExportCSV}
            className="bg-white/10 hover:bg-white/20 text-white font-bold px-3.5 py-2.5 rounded-xl border border-white/20 transition-all flex items-center gap-1.5 text-xs"
          >
            <span className="material-symbols-outlined text-base">download</span>
            CSV Calendario
          </button>
          <button
            onClick={() => window.print()}
            className="bg-emerald-500 hover:bg-emerald-400 text-slate-950 font-bold px-4 py-2.5 rounded-xl shadow-lg transition-all flex items-center gap-2 shrink-0 text-xs"
          >
            <span className="material-symbols-outlined text-base">print</span>
            Imprimir Informe
          </button>
        </div>
      </div>

      {/* ── Guía Visual de Semáforo ────────────────────────────── */}
      <div className="bg-white p-5 rounded-2xl border border-slate-200 shadow-sm">
        <div className="flex items-center gap-2 mb-3">
          <span className="material-symbols-outlined text-amber-500 text-2xl">info</span>
          <h3 className="font-extrabold text-slate-900 text-base">Guía Zootécnica de Partos &amp; Maternidad</h3>
        </div>
        <div className="grid grid-cols-1 md:grid-cols-3 gap-3 text-xs">
          <div className="bg-emerald-50 border border-emerald-200 p-3 rounded-xl flex items-start gap-2.5">
            <span className="w-6 h-6 rounded-full bg-emerald-500 text-white font-black flex items-center justify-center shrink-0 text-xs">1</span>
            <div>
              <p className="font-extrabold text-emerald-900">🟩 En Gestación Normal</p>
              <p className="text-emerald-700/90 text-[11px] mt-0.5">La vaca avanza su gestación. Monitorear condición corporal.</p>
            </div>
          </div>

          <div className="bg-amber-50 border border-amber-200 p-3 rounded-xl flex items-start gap-2.5">
            <span className="w-6 h-6 rounded-full bg-amber-500 text-slate-950 font-black flex items-center justify-center shrink-0 text-xs">2</span>
            <div>
              <p className="font-extrabold text-amber-900">🟧 Período Seco &amp; Maternidad (≤30-60d)</p>
              <p className="text-amber-800/90 text-[11px] mt-0.5">Suspender ordeño a los 60 días preparto y trasladar a potrero de maternidad.</p>
            </div>
          </div>

          <div className="bg-rose-50 border border-rose-200 p-3 rounded-xl flex items-start gap-2.5">
            <span className="w-6 h-6 rounded-full bg-rose-600 text-white font-black flex items-center justify-center shrink-0 text-xs">3</span>
            <div>
              <p className="font-extrabold text-rose-900 inline-flex items-center gap-1">
                <span className="material-symbols-outlined text-sm">notifications_active</span> Parto Inminente (≤15d)
              </p>
              <p className="text-rose-700/90 text-[11px] mt-0.5">Monitoreo 24/7. Preparar desinfección de ombligo y calostro.</p>
            </div>
          </div>
        </div>
      </div>

      {/* ── Métricas KPI Ejecutivas ────────────────────────────────────── */}
      <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-4 gap-4">
        <div className="bg-white p-5 rounded-2xl border border-slate-200 shadow-sm flex items-center gap-4">
          <div className="w-12 h-12 rounded-xl bg-emerald-50 text-emerald-600 flex items-center justify-center shrink-0">
            <span className="material-symbols-outlined text-2xl" style={{ fontVariationSettings: "'FILL' 1" }}>pets</span>
          </div>
          <div>
            <p className="text-xs font-bold text-slate-400 uppercase tracking-wider">Vacas Preñadas</p>
            <p className="text-2xl font-black text-slate-900 mt-0.5">{totalPreñadas}</p>
            <p className="text-[11px] font-semibold text-emerald-600">Base de Datos Activa</p>
          </div>
        </div>

        <div className="bg-white p-5 rounded-2xl border border-slate-200 shadow-sm flex items-center gap-4">
          <div className="w-12 h-12 rounded-xl bg-amber-50 text-amber-600 flex items-center justify-center shrink-0">
            <span className="material-symbols-outlined text-2xl" style={{ fontVariationSettings: "'FILL' 1" }}>event_upcoming</span>
          </div>
          <div>
            <p className="text-xs font-bold text-slate-400 uppercase tracking-wider">Partos Próximos (≤30 días)</p>
            <p className="text-2xl font-black text-amber-600 mt-0.5">{partosProximos30Dias}</p>
            <p className="text-[11px] font-semibold text-amber-600">Atención en Maternidad</p>
          </div>
        </div>

        <div className="bg-white p-5 rounded-2xl border border-slate-200 shadow-sm flex items-center gap-4">
          <div className="w-12 h-12 rounded-xl bg-blue-50 text-blue-600 flex items-center justify-center shrink-0">
            <span className="material-symbols-outlined text-2xl" style={{ fontVariationSettings: "'FILL' 1" }}>dry_cleaning</span>
          </div>
          <div>
            <p className="text-xs font-bold text-slate-400 uppercase tracking-wider">Inicio Secado (30 días)</p>
            <p className="text-2xl font-black text-blue-700 mt-0.5">{vacasSecadoMes}</p>
            <p className="text-[11px] font-semibold text-blue-600">Suspensión de Ordeño</p>
          </div>
        </div>

        <div className="bg-white p-5 rounded-2xl border border-slate-200 shadow-sm flex items-center gap-4">
          <div className="w-12 h-12 rounded-xl bg-purple-50 text-purple-600 flex items-center justify-center shrink-0">
            <span className="material-symbols-outlined text-2xl" style={{ fontVariationSettings: "'FILL' 1" }}>av_timer</span>
          </div>
          <div>
            <p className="text-xs font-bold text-slate-400 uppercase tracking-wider">Promedio Gestación</p>
            <p className="text-2xl font-black text-purple-700 mt-0.5">{promedioDiasGestacion} <span className="text-xs font-bold text-slate-500">días</span></p>
            <p className="text-[11px] font-semibold text-purple-600">Avance General del Hato</p>
          </div>
        </div>
      </div>

      {/* ── Filtros y Buscador ─────────────────────────────────────────── */}
      <div className="bg-white p-4 rounded-2xl border border-slate-200 shadow-sm flex flex-col md:flex-row items-center justify-between gap-4">
        {/* Buscador */}
        <div className="relative w-full md:w-72">
          <span className="material-symbols-outlined absolute left-3 top-1/2 -translate-y-1/2 text-slate-400">search</span>
          <input
            type="text"
            placeholder="Buscar por arete, finca o raza..."
            value={searchQuery}
            onChange={(e) => setSearchQuery(e.target.value)}
            className="w-full pl-9 pr-4 py-2 bg-slate-50 border border-slate-200 rounded-xl text-xs text-slate-800 placeholder-slate-400 focus:outline-none focus:ring-2 focus:ring-emerald-500 font-medium"
          />
        </div>

        {/* Segmented Filtros Trimestre */}
        <div className="flex flex-wrap items-center gap-2 w-full md:w-auto">
          {[
            { id: 'ALL', label: 'Todos' },
            { id: 'URGENT', label: 'Partos Próximos (≤30d)' },
            { id: '1', label: '1er Trimestre (1-90d)' },
            { id: '2', label: '2do Trimestre (91-180d)' },
            { id: '3', label: '3er Trimestre (181-283d)' },
          ].map((item) => (
            <button
              key={item.id}
              onClick={() => setFilterTrimestre(item.id)}
              className={`px-3 py-1.5 rounded-xl text-xs font-bold transition-all ${
                filterTrimestre === item.id
                  ? 'bg-slate-900 text-white shadow'
                  : 'bg-slate-100 text-slate-600 hover:bg-slate-200'
              }`}
            >
              {item.label}
            </button>
          ))}
        </div>

        {/* Filtro Finca */}
        {fincasUnicas.length > 1 && (
          <select
            value={filterFinca}
            onChange={(e) => setFilterFinca(e.target.value)}
            className="bg-slate-50 border border-slate-200 text-slate-700 text-xs font-bold px-3 py-2 rounded-xl focus:outline-none focus:ring-2 focus:ring-emerald-500"
          >
            <option value="ALL">Todas las Fincas</option>
            {fincasUnicas.map((f) => (
              <option key={f} value={f}>{f}</option>
            ))}
          </select>
        )}
      </div>

      {/* ── Tabla de Monitoreo Gestacional ─────────────────────────────── */}
      <div className="bg-white rounded-2xl border border-slate-200 shadow-sm overflow-hidden">
        {loading ? (
          <div className="p-8 text-center text-slate-400 text-sm animate-pulse">
            Cargando proyecciones gestacionales del hato...
          </div>
        ) : gestacionesFiltradas.length === 0 ? (
          <div className="p-12 text-center">
            <span className="material-symbols-outlined text-4xl text-slate-300 mb-2">event_busy</span>
            <p className="text-slate-600 font-bold text-base">No se encontraron gestaciones con los filtros seleccionados.</p>
            <p className="text-slate-400 text-xs mt-1">Intenta cambiar la búsqueda o seleccionar otro trimestre.</p>
          </div>
        ) : (
          <div className="overflow-x-auto custom-scrollbar">
            <table className="w-full text-left border-collapse text-xs">
              <thead>
                <tr className="bg-slate-50 border-b border-slate-200 text-slate-500 font-extrabold uppercase tracking-wider text-[11px]">
                  <th className="py-3.5 px-4">Bovino / Arete</th>
                  <th className="py-3.5 px-4">Finca</th>
                  <th className="py-3.5 px-4">Raza</th>
                  <th className="py-3.5 px-4">Fecha Servicio</th>
                  <th className="py-3.5 px-4">Trimestre Gestación</th>
                  <th className="py-3.5 px-4">Inicio Secado (-60d)</th>
                  <th className="py-3.5 px-4">FEP Parto (+283d)</th>
                  <th className="py-3.5 px-4 text-center">Días Restantes</th>
                  <th className="py-3.5 px-4 text-center">Estado</th>
                  <th className="py-3.5 px-4 text-right">Acción</th>
                </tr>
              </thead>
              <tbody className="divide-y divide-slate-100 font-medium text-slate-700">
                {gestacionesFiltradas.map((g) => (
                  <tr key={g.id} className="hover:bg-slate-50/80 transition-colors">
                    <td className="py-3 px-4 font-black text-slate-900 flex items-center gap-2">
                      <div className="w-7 h-7 rounded-lg bg-emerald-100 text-emerald-800 flex items-center justify-center font-bold text-[11px]">
                        <span className="material-symbols-outlined text-sm">female</span>
                      </div>
                      {g.identificacion}
                    </td>
                    <td className="py-3 px-4 font-semibold text-slate-600">{g.fincaNombre}</td>
                    <td className="py-3 px-4 text-slate-500">{g.razaNombre}</td>
                    <td className="py-3 px-4 font-mono text-slate-600">{g.fechaServicio}</td>
                    <td className="py-3 px-4">
                      <span className={`inline-flex items-center px-2.5 py-0.5 rounded-full text-[10px] font-black ${
                        g.trimestre === 1 ? 'bg-cyan-100 text-cyan-800' :
                        g.trimestre === 2 ? 'bg-blue-100 text-blue-800' :
                        'bg-purple-100 text-purple-800'
                      }`}>
                        Trimestre {g.trimestre} ({g.diasGestacion}d)
                      </span>
                    </td>
                    <td className="py-3 px-4 font-mono text-slate-600">{g.fechaEstimadaSecado}</td>
                    <td className="py-3 px-4 font-mono font-bold text-slate-900">{g.fechaEstimadaParto}</td>
                    <td className="py-3 px-4 text-center">
                      <span className={`inline-block font-black px-2.5 py-1 rounded-lg text-xs tabular-nums ${
                        g.diasRestantesParto <= 15 ? 'bg-rose-500 text-white animate-pulse' :
                        g.diasRestantesParto <= 30 ? 'bg-amber-400 text-slate-950 font-black' :
                        'bg-slate-100 text-slate-700'
                      }`}>
                        {g.diasRestantesParto} días
                      </span>
                    </td>
                    <td className="py-3 px-4 text-center">
                      {g.estadoAlerta === 'URGENTE' && (
                        <span className="inline-flex items-center gap-1 text-[10px] font-extrabold uppercase px-2 py-0.5 rounded-md bg-rose-100 text-rose-700 border border-rose-200">
                          <span className="w-1.5 h-1.5 rounded-full bg-rose-600 animate-ping"></span>
                          Parto Inminente
                        </span>
                      )}
                      {g.estadoAlerta === 'PROXIMO' && (
                        <span className="inline-flex items-center gap-1 text-[10px] font-extrabold uppercase px-2 py-0.5 rounded-md bg-amber-100 text-amber-800 border border-amber-200">
                          Maternidad
                        </span>
                      )}
                      {g.estadoAlerta === 'NORMAL' && (
                        <span className="inline-flex items-center gap-1 text-[10px] font-extrabold uppercase px-2 py-0.5 rounded-md bg-emerald-50 text-emerald-700 border border-emerald-200">
                          En Gestación
                        </span>
                      )}
                    </td>
                    <td className="py-3 px-4 text-right">
                      <button
                        onClick={() => {
                          setSelectedCowForEvent(g);
                          setTipoEventoModal(g.diasRestantesParto <= 15 ? 'Parto' : 'Preñez');
                        }}
                        className="px-2.5 py-1 text-xs font-bold text-emerald-700 bg-emerald-50 hover:bg-emerald-100 rounded-lg border border-emerald-200 inline-flex items-center gap-1 transition-colors"
                      >
                        <span className="material-symbols-outlined text-[14px]">edit_calendar</span>
                        Registrar Evento
                      </button>
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        )}
      </div>

      {/* ── Modal Registro Evento Reproductivo ── */}
      {selectedCowForEvent && (
        <div className="fixed inset-0 bg-black/50 backdrop-blur-sm z-50 flex items-center justify-center p-4">
          <div className="bg-white rounded-2xl p-6 w-full max-w-md shadow-2xl border border-slate-200 animate-scale-up">
            <div className="flex justify-between items-start mb-4">
              <div>
                <h3 className="text-lg font-black text-slate-900 flex items-center gap-2">
                  <span className="material-symbols-outlined text-emerald-600">event_note</span>
                  Registrar Evento Reproductivo
                </h3>
                <p className="text-xs text-slate-500 mt-0.5">
                  Vaca: <span className="font-bold text-slate-800">{selectedCowForEvent.identificacion}</span> ({selectedCowForEvent.fincaNombre})
                </p>
              </div>
              <button
                onClick={() => setSelectedCowForEvent(null)}
                className="text-slate-400 hover:text-slate-600"
              >
                <span className="material-symbols-outlined">close</span>
              </button>
            </div>

            <div className="flex flex-col gap-4">
              <div>
                <label className="text-xs font-bold text-slate-600">Tipo de Evento *</label>
                <select
                  value={tipoEventoModal}
                  onChange={(e) => setTipoEventoModal(e.target.value)}
                  className="w-full mt-1 px-3 py-2 border border-slate-200 rounded-xl text-xs font-bold text-slate-800 outline-none focus:border-emerald-500"
                >
                  <option value="Parto">Parto / Nacimiento</option>
                  <option value="Inseminación">Inseminación Artificial</option>
                  <option value="Monta">Monta Natural</option>
                  <option value="Preñez">Diagnóstico de Preñez Positivo</option>
                  <option value="Celo">Celo Detectado</option>
                  <option value="Aborto">Aborto</option>
                </select>
              </div>

              <div>
                <label className="text-xs font-bold text-slate-600">Fecha del Evento *</label>
                <input
                  type="date"
                  value={fechaEventoModal}
                  onChange={(e) => setFechaEventoModal(e.target.value)}
                  className="w-full mt-1 px-3 py-2 border border-slate-200 rounded-xl text-xs font-bold text-slate-800 outline-none focus:border-emerald-500"
                />
              </div>

              <div>
                <label className="text-xs font-bold text-slate-600">Observaciones</label>
                <textarea
                  value={observacionesModal}
                  onChange={(e) => setObservacionesModal(e.target.value)}
                  placeholder="Detalles del parto, cría nacida, condición corporal..."
                  rows={3}
                  className="w-full mt-1 p-3 border border-slate-200 rounded-xl text-xs outline-none focus:border-emerald-500 resize-none"
                ></textarea>
              </div>
            </div>

            <div className="flex justify-end gap-3 mt-6">
              <button
                onClick={() => setSelectedCowForEvent(null)}
                className="px-4 py-2 rounded-xl text-slate-600 hover:bg-slate-100 font-bold text-xs"
              >
                Cancelar
              </button>
              <button
                onClick={handleSaveEvento}
                disabled={savingEvent}
                className="px-5 py-2 rounded-xl bg-emerald-700 hover:bg-emerald-800 text-white font-bold text-xs transition-colors shadow-sm disabled:opacity-50 inline-flex items-center gap-1.5"
              >
                {savingEvent ? 'Guardando...' : 'Guardar Evento'}
              </button>
            </div>
          </div>
        </div>
      )}
    </div>
  );
};

export default ReproductionPlanning;
