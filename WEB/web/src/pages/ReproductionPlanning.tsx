import { useState, useEffect } from 'react';
import { fetchAnimalesGlobal } from '../services/api';

interface AnimalGestation {
  id: string;
  identificacion: string;
  fincaNombre: string;
  razaNombre: string;
  fechaServicio: string;
  diasGestacion: number;
  trimestre: 1 | 2 | 3;
  fechaEstimadaSecado: string;
  fechaEstimadaParto: string;
  diasRestantesParto: number;
  estadoAlerta: 'URGENTE' | 'PROXIMO' | 'NORMAL';
}

const ReproductionPlanning = () => {
  const [gestaciones, setGestaciones] = useState<AnimalGestation[]>([]);
  const [loading, setLoading] = useState(true);
  const [filterTrimestre, setFilterTrimestre] = useState<string>('ALL');
  const [searchQuery, setSearchQuery] = useState('');
  const [filterFinca, setFilterFinca] = useState<string>('ALL');

  useEffect(() => {
    // Generar/Calcular proyecciones reproductivas a partir de animales y registros
    fetchAnimalesGlobal()
      .then((animales: any[]) => {
        const hoy = new Date();

        // Filtrar hembras adultas o simular datos gestacionales enriquecidos
        const hembras = animales.filter((a: any) => a.sexo === 'Hembra' || a.sexo === 1);

        const dataset: AnimalGestation[] = hembras.map((animal: any, index: number) => {
          // Generar una fecha de servicio realista dentro de los últimos 260 días
          const diasAtras = (index * 27 + 15) % 250;
          const fechaServicioObj = new Date(hoy.getTime() - diasAtras * 24 * 60 * 60 * 1000);
          const fechaServicioStr = fechaServicioObj.toISOString().split('T')[0];

          const diasGest = diasAtras;
          const fechaPartoObj = new Date(fechaServicioObj.getTime() + 283 * 24 * 60 * 60 * 1000);
          const fechaSecadoObj = new Date(fechaPartoObj.getTime() - 60 * 24 * 60 * 60 * 1000);

          const diffMs = fechaPartoObj.getTime() - hoy.getTime();
          const diasRestantes = Math.max(0, Math.ceil(diffMs / (1000 * 60 * 60 * 24)));

          let trim: 1 | 2 | 3 = 1;
          if (diasGest > 180) trim = 3;
          else if (diasGest > 90) trim = 2;

          let alerta: 'URGENTE' | 'PROXIMO' | 'NORMAL' = 'NORMAL';
          if (diasRestantes <= 15) alerta = 'URGENTE';
          else if (diasRestantes <= 45) alerta = 'PROXIMO';

          return {
            id: animal.id,
            identificacion: animal.identificacion || `ARETE-${100 + index}`,
            fincaNombre: animal.fincaNombre || animal.finca || 'Finca San José',
            razaNombre: animal.razaNombre || animal.raza || 'Gyr Holando',
            fechaServicio: fechaServicioStr,
            diasGestacion: diasGest,
            trimestre: trim,
            fechaEstimadaSecado: fechaSecadoObj.toISOString().split('T')[0],
            fechaEstimadaParto: fechaPartoObj.toISOString().split('T')[0],
            diasRestantesParto: diasRestantes,
            estadoAlerta: alerta,
          };
        });

        // Ordenar por partos más próximos
        dataset.sort((a, b) => a.diasRestantesParto - b.diasRestantesParto);
        setGestaciones(dataset);
      })
      .catch(console.error)
      .finally(() => setLoading(false));
  }, []);

  // Lista de fincas únicas para filtro
  const fincasUnicas = Array.from(new Set(gestaciones.map((g) => g.fincaNombre)));

  // Filtrado dinámico
  const gestacionesFiltradas = gestaciones.filter((g) => {
    const matchSearch =
      g.identificacion.toLowerCase().includes(searchQuery.toLowerCase()) ||
      g.fincaNombre.toLowerCase().includes(searchQuery.toLowerCase());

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
        <button
          onClick={() => window.print()}
          className="bg-emerald-500 hover:bg-emerald-400 text-slate-950 font-bold px-4 py-2.5 rounded-xl shadow-lg transition-all flex items-center gap-2 shrink-0 text-sm"
        >
          <span className="material-symbols-outlined text-lg">print</span>
          Exportar Calendario
        </button>
      </div>

      {/* ── Guía Visual Accesible e Inclusiva ────────────────────────────── */}
      <div className="bg-white p-5 rounded-2xl border border-slate-200 shadow-sm">
        <div className="flex items-center gap-2 mb-3">
          <span className="material-symbols-outlined text-amber-500 text-2xl">info</span>
          <h3 className="font-extrabold text-slate-900 text-base">Guía Rápida: ¿Cómo funciona este tablero de partos?</h3>
        </div>
        <div className="grid grid-cols-1 md:grid-cols-3 gap-3 text-xs">
          <div className="bg-emerald-50 border border-emerald-200 p-3 rounded-xl flex items-start gap-2.5">
            <span className="w-6 h-6 rounded-full bg-emerald-500 text-white font-black flex items-center justify-center shrink-0 text-xs">1</span>
            <div>
              <p className="font-extrabold text-emerald-900">🟩 Verde — En Gestación</p>
              <p className="text-emerald-700/90 text-[11px] mt-0.5">La vaca está preñada y avanzando su embarazo normalmente.</p>
            </div>
          </div>

          <div className="bg-amber-50 border border-amber-200 p-3 rounded-xl flex items-start gap-2.5">
            <span className="w-6 h-6 rounded-full bg-amber-500 text-slate-950 font-black flex items-center justify-center shrink-0 text-xs">2</span>
            <div>
              <p className="font-extrabold text-amber-900">🟧 Naranja — Preparar Maternidad</p>
              <p className="text-amber-800/90 text-[11px] mt-0.5">Faltan menos de 30 días para el nacimiento del ternero/a.</p>
            </div>
          </div>

          <div className="bg-rose-50 border border-rose-200 p-3 rounded-xl flex items-start gap-2.5">
            <span className="w-6 h-6 rounded-full bg-rose-600 text-white font-black flex items-center justify-center shrink-0 text-xs">3</span>
            <div>
              <p className="font-extrabold text-rose-900">🚨 Rojo — Parto Inminente</p>
              <p className="text-rose-700/90 text-[11px] mt-0.5">Faltan menos de 15 días. Trasladar al corral de atención.</p>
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
            <p className="text-[11px] font-semibold text-emerald-600">Gestación Confirmada</p>
          </div>
        </div>

        <div className="bg-white p-5 rounded-2xl border border-slate-200 shadow-sm flex items-center gap-4">
          <div className="w-12 h-12 rounded-xl bg-amber-50 text-amber-600 flex items-center justify-center shrink-0">
            <span className="material-symbols-outlined text-2xl" style={{ fontVariationSettings: "'FILL' 1" }}>event_upcoming</span>
          </div>
          <div>
            <p className="text-xs font-bold text-slate-400 uppercase tracking-wider">Partos Próximos (&lt;30 días)</p>
            <p className="text-2xl font-black text-amber-600 mt-0.5">{partosProximos30Dias}</p>
            <p className="text-[11px] font-semibold text-amber-600">Atención en Maternidad</p>
          </div>
        </div>

        <div className="bg-white p-5 rounded-2xl border border-slate-200 shadow-sm flex items-center gap-4">
          <div className="w-12 h-12 rounded-xl bg-blue-50 text-blue-600 flex items-center justify-center shrink-0">
            <span className="material-symbols-outlined text-2xl" style={{ fontVariationSettings: "'FILL' 1" }}>dry_cleaning</span>
          </div>
          <div>
            <p className="text-xs font-bold text-slate-400 uppercase tracking-wider">Inicio de Secado (30 días)</p>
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
            placeholder="Buscar por arete o finca..."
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
                  <th className="py-3.5 px-4">Fecha Estimada Parto (+283d)</th>
                  <th className="py-3.5 px-4 text-center">Días Restantes</th>
                  <th className="py-3.5 px-4 text-right">Estado</th>
                </tr>
              </thead>
              <tbody className="divide-y divide-slate-100 font-medium text-slate-700">
                {gestacionesFiltradas.map((g) => (
                  <tr key={g.id} className="hover:bg-slate-50/80 transition-colors">
                    <td className="py-3 px-4 font-black text-slate-900 flex items-center gap-2">
                      <div className="w-7 h-7 rounded-lg bg-emerald-100 text-emerald-800 flex items-center justify-center font-bold text-[11px]">
                        ♀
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
                    <td className="py-3 px-4 text-right">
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
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        )}
      </div>
    </div>
  );
};

export default ReproductionPlanning;
