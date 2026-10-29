import { useEffect, useState, useCallback, useMemo } from 'react';
import { useNavigate } from 'react-router-dom';
import { useAuth } from '../context/AuthContext';
import { fetchKpis, fetchMapaFincas, fetchProduccionTendencia, fetchReportes, getCachedData } from '../services/api';

// ── Skeletons ─────────────────────────────────────────────────────────────
const KpiSkeleton = () => (
  <div className="bg-white rounded-3xl p-5 shadow-sm border border-emerald-100 flex items-center justify-between animate-pulse">
    <div className="flex flex-col gap-2 flex-1">
      <div className="h-3 bg-slate-200 rounded w-24"></div>
      <div className="h-8 bg-slate-200 rounded w-20"></div>
      <div className="h-2.5 bg-slate-200 rounded w-32"></div>
    </div>
    <div className="w-12 h-12 rounded-2xl bg-slate-200"></div>
  </div>
);

const ChartSkeleton = () => (
  <div className="bg-white rounded-3xl p-6 shadow-sm border border-emerald-100 h-80 animate-pulse flex flex-col justify-between">
    <div className="h-5 bg-slate-200 rounded w-48 mb-4"></div>
    <div className="flex items-end justify-between gap-3 h-48">
      {[40, 70, 55, 90, 65, 80, 45].map((h, i) => (
        <div key={i} className="bg-slate-200 rounded-t-xl flex-1" style={{ height: `${h}%` }}></div>
      ))}
    </div>
    <div className="h-3 bg-slate-200 rounded w-full mt-4"></div>
  </div>
);

// ── Greeting Helper ───────────────────────────────────────────────────────
const getGreeting = (nombre: string | null) => {
  const hour = new Date().getHours();
  const firstName = nombre ? nombre.trim().split(' ')[0] : 'Administrador';
  if (hour >= 5 && hour < 12) return `Buenos días, ${firstName}`;
  if (hour >= 12 && hour < 19) return `Buenas tardes, ${firstName}`;
  return `Buenas noches, ${firstName}`;
};

// ── Main Component ──────────────────────────────────────────────────────────
const Dashboard = () => {
  const { nombre } = useAuth();
  const navigate = useNavigate();

  // Carga inicial ultra-rápida desde caché local
  const cachedKpis = getCachedData<any>('/dashboard/kpis');
  const cachedFincas = getCachedData<any[]>('/dashboard/mapa-fincas');
  const cachedTendencia = getCachedData<any[]>('/dashboard/produccion-tendencia');
  const cachedReportes = getCachedData<any>('/dashboard/reportes');

  // Estados principales inicializados inmediatamente
  const [kpis, setKpis] = useState(cachedKpis || {
    totalFincas: 0,
    totalVacas: 0,
    totalUGM: 0,
    alertasMedicas: 0,
    produccionHoyLitros: 0,
    produccionHoyKg: 0,
    promedioLitrosVaca: 0,
  });
  const [tendencia, setTendencia] = useState<any[]>(cachedTendencia || []);
  const [fincas, setFincas] = useState<any[]>(cachedFincas || []);
  const [reportes, setReportes] = useState<any | null>(cachedReportes || null);

  const [loading, setLoading] = useState(!cachedKpis);
  const [refreshing, setRefreshing] = useState(false);
  const [lastUpdated, setLastUpdated] = useState<Date | null>(new Date());

  // Filtros dinámicos e interactividad de gráficas
  const [selectedMunicipio, setSelectedMunicipio] = useState<string>('TODOS');
  const [tipoMetricaMuni, setTipoMetricaMuni] = useState<'fincas' | 'ganado' | 'ugm'>('ganado');
  const [unidadLeche, setUnidadLeche] = useState<'L' | 'Kg'>('L');
  const [moneda, setMoneda] = useState<'USD' | 'NIO'>('USD');
  const [precioLitro, setPrecioLitro] = useState<number>(0.45);
  const [costoAlimentoPorUgm, setCostoAlimentoPorUgm] = useState<number>(0.85);
  const [showFormulaModal, setShowFormulaModal] = useState(false);

  // Carga de datos unificada
  const loadData = useCallback(async (isRefresh = false) => {
    if (isRefresh) setRefreshing(true);
    else setLoading(true);
    try {
      const [kpiData, fincasData, tendenciaData, reportesData] = await Promise.all([
        fetchKpis(),
        fetchMapaFincas(),
        fetchProduccionTendencia(),
        fetchReportes().catch(() => null),
      ]);
      setKpis(kpiData);
      setFincas(fincasData || []);
      setTendencia(tendenciaData || []);
      setReportes(reportesData);
      setLastUpdated(new Date());
    } catch (error) {
      console.error('Error al cargar datos del dashboard', error);
    } finally {
      setLoading(false);
      setRefreshing(false);
    }
  }, []);

  useEffect(() => {
    loadData();
  }, [loadData]);

  // Constantes Físicas Zootécnicas
  const DENSIDAD_LECHE = 1.032; // kg/L estándar zootécnico a 20°C
  const FACTOR_PESO_UGM = 450; // kg PV por 1.0 UGM
  const TASA_CONSUMO_MS = 0.03; // 3% de materia seca sobre peso vivo

  // Cálculos dinámicos por Municipio
  const municipiosList = useMemo(() => {
    const list = Array.from(new Set(fincas.map((f) => f.municipio || 'Sin Municipio'))).filter(Boolean);
    return ['TODOS', ...list];
  }, [fincas]);

  const fincasFiltradas = useMemo(() => {
    if (selectedMunicipio === 'TODOS') return fincas;
    return fincas.filter((f) => f.municipio === selectedMunicipio);
  }, [fincas, selectedMunicipio]);

  const datosPorMunicipio = useMemo(() => {
    const map: { [key: string]: { nombre: string; fincas: number; ganado: number; ugm: number } } = {};
    fincas.forEach((f) => {
      const m = f.municipio || 'Otros';
      if (!map[m]) map[m] = { nombre: m, fincas: 0, ganado: 0, ugm: 0 };
      map[m].fincas += 1;
      map[m].ganado += f.totalGanado || 0;
      map[m].ugm += f.totalUGM || 0;
    });
    return Object.values(map).sort((a, b) => b[tipoMetricaMuni] - a[tipoMetricaMuni]);
  }, [fincas, tipoMetricaMuni]);

  const maxValMuni = useMemo(() => {
    if (datosPorMunicipio.length === 0) return 10;
    return Math.max(...datosPorMunicipio.map((d) => d[tipoMetricaMuni]), 1);
  }, [datosPorMunicipio, tipoMetricaMuni]);

  // Cálculos de Producción y Financieros
  const maxTendenciaLitros = tendencia.length > 0 ? Math.max(...tendencia.map((t) => t.litros), 10) : 10;
  const maxTendenciaKg = Math.round(maxTendenciaLitros * DENSIDAD_LECHE);
  const totalSemanaLitros = tendencia.reduce((acc, curr) => acc + (curr.litros || 0), 0);
  const totalSemanaKg = Math.round(totalSemanaLitros * DENSIDAD_LECHE);

  const currencySymbol = moneda === 'USD' ? '$' : 'C$';
  const consumoDiarioMS = (kpis.totalUGM * FACTOR_PESO_UGM * TASA_CONSUMO_MS).toFixed(1);
  const ingresoBrutoDiario = (kpis.produccionHoyLitros * precioLitro).toFixed(2);
  const ingresoBrutoMensual = (kpis.produccionHoyLitros * precioLitro * 30).toFixed(2);
  const costoAlimentoDiario = (kpis.totalUGM * costoAlimentoPorUgm).toFixed(2);
  const margenBrutoDiario = (parseFloat(ingresoBrutoDiario) - parseFloat(costoAlimentoDiario)).toFixed(2);
  const perdidaRetiroEstimada = (kpis.alertasMedicas * kpis.promedioLitrosVaca * precioLitro).toFixed(2);

  return (
    <div className="flex flex-col gap-6 animate-fade-in bg-slate-50/50 pb-10">
      
      {/* ── Modal de Fórmulas Zootécnicas ───────────────────────────────────── */}
      {showFormulaModal && (
        <div
          className="fixed inset-0 bg-black/60 backdrop-blur-sm z-50 flex items-center justify-center p-4"
          onClick={() => setShowFormulaModal(false)}
        >
          <div
            className="bg-white rounded-3xl max-w-2xl w-full p-6 sm:p-8 shadow-2xl border border-emerald-100 animate-scale-in max-h-[90vh] overflow-y-auto"
            onClick={(e) => e.stopPropagation()}
          >
            <div className="flex items-center justify-between mb-6 border-b border-emerald-100 pb-4">
              <div className="flex items-center gap-3">
                <div className="w-11 h-11 rounded-2xl bg-emerald-600 text-white flex items-center justify-center font-bold shadow-lg shadow-emerald-600/30">
                  <span className="material-symbols-outlined text-[24px]">functions</span>
                </div>
                <div>
                  <h3 className="font-extrabold text-slate-900 text-xl tracking-tight" style={{ fontFamily: 'Outfit, sans-serif' }}>
                    Fórmulas & Estándares Zootécnicos
                  </h3>
                  <p className="text-xs text-slate-500">
                    Bases metodológicas oficiales según normativas FAO, IICA e IPSA
                  </p>
                </div>
              </div>
              <button
                onClick={() => setShowFormulaModal(false)}
                className="w-8 h-8 rounded-full bg-slate-100 text-slate-400 hover:text-slate-700 flex items-center justify-center transition-colors"
              >
                <span className="material-symbols-outlined text-[18px]">close</span>
              </button>
            </div>

            <div className="space-y-4 text-xs">
              <div className="p-4 rounded-2xl bg-emerald-50 border border-emerald-200">
                <h4 className="font-bold text-emerald-900 text-sm mb-1">1. Unidad de Ganado Mayor (UGM)</h4>
                <p className="text-slate-600 mb-2">Estandarización de carga animal en base a 450 kg de peso vivo (FAO/IICA):</p>
                <div className="grid grid-cols-2 sm:grid-cols-4 gap-2 font-mono text-[11px] text-center">
                  <div className="p-2.5 bg-white rounded-xl border border-emerald-200 font-bold text-emerald-800">
                    Toro: 1.2 UGM
                  </div>
                  <div className="p-2.5 bg-white rounded-xl border border-emerald-200 font-bold text-emerald-800">
                    Vaca: 1.0 UGM
                  </div>
                  <div className="p-2.5 bg-white rounded-xl border border-emerald-200 font-bold text-emerald-800">
                    Novillo: 0.7 UGM
                  </div>
                  <div className="p-2.5 bg-white rounded-xl border border-emerald-200 font-bold text-emerald-800">
                    Ternero: 0.4 UGM
                  </div>
                </div>
              </div>

              <div className="p-4 rounded-2xl bg-blue-50 border border-blue-200">
                <h4 className="font-bold text-blue-900 text-sm mb-1">2. Densidad y Masa Láctea (ρ = 1.032 kg/L)</h4>
                <p className="text-slate-600 font-mono text-[11px]">
                  Masa (kg) = Volumen (Litros) × 1.032 kg/L
                </p>
                <p className="text-[11px] text-slate-500 mt-1">
                  Permite conciliar el volumen entregado en campo con el rendimiento de sólidos en acopio.
                </p>
              </div>

              <div className="p-4 rounded-2xl bg-amber-50 border border-amber-200">
                <h4 className="font-bold text-amber-900 text-sm mb-1">3. Ingesta Diaria de Materia Seca (MS)</h4>
                <p className="text-slate-600 font-mono text-[11px]">
                  Consumo Diario MS = UGM × 450 kg × 0.03 = 13.5 kg MS / UGM / día
                </p>
              </div>
            </div>

            <div className="mt-6 flex justify-end">
              <button
                onClick={() => setShowFormulaModal(false)}
                className="px-6 py-2.5 bg-emerald-700 hover:bg-emerald-800 text-white text-xs font-extrabold rounded-xl transition-all shadow-md shadow-emerald-700/20"
              >
                Entendido
              </button>
            </div>
          </div>
        </div>
      )}

      {/* ── Banner Principal Verde y Blanco ───────────────────────────────────── */}
      <div className="rounded-3xl bg-gradient-to-r from-[#013220] via-[#064e3b] to-[#047857] p-6 sm:p-8 text-white shadow-xl relative overflow-hidden">
        <div className="absolute right-0 top-0 w-96 h-96 bg-emerald-400/10 rounded-full blur-3xl pointer-events-none"></div>
        <div className="absolute -left-12 -bottom-12 w-64 h-64 bg-teal-300/10 rounded-full blur-2xl pointer-events-none"></div>

        <div className="flex flex-col lg:flex-row lg:items-center justify-between gap-6 relative z-10">
          <div className="flex items-start gap-4 sm:gap-5">
            <div className="w-16 h-16 sm:w-20 sm:h-20 rounded-2xl bg-white p-2 shadow-xl shadow-emerald-950/80 shrink-0 ring-4 ring-emerald-400/40 flex items-center justify-center">
              <img src="/logo.png" alt="Ganadería NIC Logo" className="w-full h-full object-contain rounded-xl" />
            </div>
            <div>
              <div className="inline-flex items-center gap-2 px-3 py-1 rounded-full bg-emerald-400/20 border border-emerald-300/30 text-emerald-200 text-xs font-bold mb-2">
                <span className="w-2 h-2 rounded-full bg-emerald-300 animate-pulse"></span>
                Plataforma de Control Zootécnico & Trazabilidad Bovina
              </div>
              <h2 className="text-2xl sm:text-3xl font-black tracking-tight" style={{ fontFamily: 'Outfit, sans-serif' }}>
                {getGreeting(nombre)}
              </h2>
              <p className="text-emerald-100/90 text-xs sm:text-sm mt-1 max-w-xl">
                Monitoreo interactivo de fincas por municipio, producción lechera, censo bovino y bioseguridad.
              </p>
              {lastUpdated && (
                <div className="flex items-center gap-3 mt-3 text-[11px] text-emerald-200/80 font-mono">
                  <span>Actualizado: {lastUpdated.toLocaleTimeString('es-NI')}</span>
                  <span>•</span>
                  <button
                    onClick={() => setShowFormulaModal(true)}
                    className="underline hover:text-white transition-colors"
                  >
                    Ver Fórmulas Zootécnicas
                  </button>
                </div>
              )}
            </div>
          </div>

          {/* Botones y Badges de Acción Semántica en Header */}
          <div className="flex flex-wrap items-center gap-3 self-start lg:self-center">
            <button
              onClick={() => setShowFormulaModal(true)}
              className="px-3.5 py-2.5 rounded-2xl bg-white/10 hover:bg-white/20 border border-white/20 text-white text-xs font-bold transition-all backdrop-blur-md flex items-center gap-1.5"
            >
              <span className="material-symbols-outlined text-[18px]">functions</span>
              Fórmulas
            </button>

            <button
              onClick={() => navigate('/farms')}
              className="px-4 py-2.5 rounded-2xl bg-blue-600 hover:bg-blue-500 text-white text-xs font-extrabold transition-all shadow-lg shadow-blue-600/30 flex items-center gap-1.5"
            >
              <span className="material-symbols-outlined text-[18px]">map</span>
              Mapa GIS
            </button>

            <button
              onClick={() => loadData(true)}
              disabled={refreshing}
              className="px-4 py-2.5 rounded-2xl bg-emerald-400 hover:bg-emerald-300 text-slate-950 text-xs font-black transition-all shadow-lg shadow-emerald-400/30 flex items-center gap-2 disabled:opacity-50"
            >
              <span className={`material-symbols-outlined text-[18px] ${refreshing ? 'animate-spin' : ''}`}>
                sync
              </span>
              {refreshing ? 'Sincronizando...' : 'Actualizar'}
            </button>
          </div>
        </div>
      </div>

      {/* ── Banner Alerta Sanitaria de Retiro Médico (Semáforo Rojo) ─────────── */}
      {!loading && kpis.alertasMedicas > 0 && (
        <div className="bg-rose-50 border-2 border-rose-200 p-4 sm:p-5 rounded-3xl shadow-sm flex flex-col sm:flex-row sm:items-center justify-between gap-4 animate-fade-in">
          <div className="flex items-start sm:items-center gap-3.5">
            <div className="w-12 h-12 rounded-2xl bg-rose-600 text-white flex items-center justify-center shrink-0 shadow-lg shadow-rose-600/30">
              <span className="material-symbols-outlined text-2xl" style={{ fontVariationSettings: "'FILL' 1" }}>
                emergency_home
              </span>
            </div>
            <div>
              <div className="flex items-center gap-2">
                <h4 className="font-black text-rose-900 text-sm">
                  ALERTA DE BIOSEGURIDAD: {kpis.alertasMedicas} BOVINO(S) EN RETIRO SANITARIO
                </h4>
                <span className="px-2.5 py-0.5 bg-rose-200 text-rose-900 text-[10px] font-black rounded-full uppercase">
                  Leche no apta
                </span>
              </div>
              <p className="text-xs text-rose-700 mt-0.5">
                Animales bajo tratamiento con antibióticos en periodo de carencia. La leche debe ser descartada para proteger la inocuidad. (Descarte estimado: -{currencySymbol}{perdidaRetiroEstimada}/día).
              </p>
            </div>
          </div>
          <div className="flex items-center gap-2 shrink-0">
            <button
              onClick={() => navigate('/animals?estado=Enferma')}
              className="w-full sm:w-auto px-4 py-2.5 bg-rose-600 hover:bg-rose-700 text-white font-black text-xs rounded-xl transition-all shadow-md shadow-rose-600/20 inline-flex items-center justify-center gap-1.5"
            >
              <span className="material-symbols-outlined text-[16px]">healing</span>
              Ver {kpis.alertasMedicas} Casos en Cuarentena
            </button>
          </div>
        </div>
      )}

      {/* ── Banner Informativo: Fincas Pendientes de Sincronizar ────────────── */}
      {!loading && kpis.totalFincas === 0 && (
        <div className="bg-blue-50 border-2 border-blue-200 p-5 rounded-3xl shadow-sm flex flex-col md:flex-row md:items-center justify-between gap-4 animate-fade-in">
          <div className="flex items-start gap-4">
            <div className="w-12 h-12 rounded-2xl bg-blue-600 text-white flex items-center justify-center shrink-0 shadow-lg shadow-blue-600/30 font-bold">
              <span className="material-symbols-outlined text-2xl">sync</span>
            </div>
            <div>
              <div className="flex items-center gap-2">
                <h4 className="font-black text-blue-950 text-sm">
                  📲 ¿Ya registraste tu finca en la app móvil? Sincronízala a la nube
                </h4>
                <span className="px-2.5 py-0.5 bg-blue-200 text-blue-900 text-[10px] font-black rounded-full uppercase">
                  Modo Offline
                </span>
              </div>
              <p className="text-xs text-blue-800 mt-1 max-w-2xl">
                La app móvil funciona 100% offline y guarda tus fincas y animales en el teléfono (SQLite). Para visualizarlos aquí en la web central, abre la app en tu teléfono y pulsa el botón <strong>Sincronizar</strong> (ícono de nube en el menú inferior).
              </p>
            </div>
          </div>
          <div className="flex items-center gap-2 shrink-0">
            <button
              onClick={() => loadData(true)}
              className="px-4 py-2.5 bg-blue-600 hover:bg-blue-700 text-white font-black text-xs rounded-xl transition-all shadow-md shadow-blue-600/20 inline-flex items-center gap-1.5"
            >
              <span className="material-symbols-outlined text-[16px]">refresh</span>
              Comprobar Sincronización
            </button>
          </div>
        </div>
      )}

      {/* ── Barra de Filtro Rápido por Municipio ─────────────────────────────── */}
      <div className="bg-white rounded-3xl p-4 shadow-sm border border-emerald-100 flex flex-wrap items-center justify-between gap-3">
        <div className="flex items-center gap-2">
          <div className="w-8 h-8 rounded-xl bg-emerald-100 text-emerald-800 flex items-center justify-center font-bold">
            <span className="material-symbols-outlined text-[18px]">filter_alt</span>
          </div>
          <div>
            <span className="text-xs font-black text-slate-800 uppercase tracking-wider">Filtrar por Territorio:</span>
            <p className="text-[11px] text-slate-500">Ajusta los indicadores y gráficas al municipio seleccionado</p>
          </div>
        </div>

        <div className="flex flex-wrap items-center gap-1.5">
          {municipiosList.map((muni) => (
            <button
              key={muni}
              onClick={() => setSelectedMunicipio(muni)}
              className={`px-3 py-1.5 rounded-xl text-xs font-extrabold transition-all ${
                selectedMunicipio === muni
                  ? 'bg-emerald-600 text-white shadow-md shadow-emerald-600/20'
                  : 'bg-slate-100 text-slate-600 hover:bg-slate-200'
              }`}
            >
              {muni === 'TODOS' ? '🌐 Todos los Municipios' : `📍 ${muni}`}
            </button>
          ))}
        </div>
      </div>

      {/* ── Matriz de 6 KPIs Zootécnicos (Verde y Blanco) ────────────────────── */}
      <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-3 xl:grid-cols-6 gap-4">
        {loading ? (
          [1, 2, 3, 4, 5, 6].map((i) => <KpiSkeleton key={i} />)
        ) : (
          <>
            {/* KPI 1: Censo */}
            <div
              onClick={() => navigate('/animals')}
              className="bg-white rounded-3xl p-5 shadow-sm border border-emerald-100 hover:border-emerald-300 hover:shadow-md transition-all cursor-pointer group flex flex-col justify-between"
            >
              <div className="flex items-start justify-between">
                <div>
                  <span className="text-[10px] font-black uppercase tracking-wider text-emerald-700">Censo Hato</span>
                  <div className="flex items-baseline gap-1 mt-1">
                    <h3 className="text-2xl font-black text-slate-900 group-hover:text-emerald-700 transition-colors font-mono">
                      {kpis.totalVacas}
                    </h3>
                    <span className="text-xs font-bold text-slate-400">cab</span>
                  </div>
                </div>
                <div className="w-10 h-10 rounded-2xl bg-emerald-100 text-emerald-700 flex items-center justify-center font-bold group-hover:scale-110 transition-transform">
                  <span className="material-symbols-outlined text-[20px]" style={{ fontVariationSettings: "'FILL' 1" }}>pets</span>
                </div>
              </div>
              <div className="mt-3 pt-2.5 border-t border-slate-100 text-[11px] text-slate-500 font-medium flex items-center justify-between">
                <span>Total de bovinos</span>
                <span className="text-emerald-700 font-bold">Ver hato →</span>
              </div>
            </div>

            {/* KPI 2: UGM */}
            <div
              onClick={() => setShowFormulaModal(true)}
              className="bg-white rounded-3xl p-5 shadow-sm border border-emerald-100 hover:border-emerald-300 hover:shadow-md transition-all cursor-pointer group flex flex-col justify-between"
            >
              <div className="flex items-start justify-between">
                <div>
                  <span className="text-[10px] font-black uppercase tracking-wider text-teal-700">Carga Animal</span>
                  <div className="flex items-baseline gap-1 mt-1">
                    <h3 className="text-2xl font-black text-slate-900 group-hover:text-teal-700 transition-colors font-mono">
                      {kpis.totalUGM}
                    </h3>
                    <span className="text-xs font-bold text-slate-400">UGM</span>
                  </div>
                </div>
                <div className="w-10 h-10 rounded-2xl bg-teal-100 text-teal-700 flex items-center justify-center font-bold group-hover:scale-110 transition-transform">
                  <span className="material-symbols-outlined text-[20px]" style={{ fontVariationSettings: "'FILL' 1" }}>scale</span>
                </div>
              </div>
              <div className="mt-3 pt-2.5 border-t border-slate-100 text-[11px] text-slate-500 font-medium flex items-center justify-between">
                <span>Norma FAO/IICA</span>
                <span className="text-teal-700 font-bold">1 UGM=450kg</span>
              </div>
            </div>

            {/* KPI 3: Producción Hoy */}
            <div
              onClick={() => navigate('/reports')}
              className="bg-white rounded-3xl p-5 shadow-sm border border-emerald-100 hover:border-emerald-300 hover:shadow-md transition-all cursor-pointer group flex flex-col justify-between"
            >
              <div className="flex items-start justify-between">
                <div>
                  <span className="text-[10px] font-black uppercase tracking-wider text-blue-700">Producción Hoy</span>
                  <div className="flex items-baseline gap-1 mt-1">
                    <h3 className="text-2xl font-black text-slate-900 group-hover:text-blue-700 transition-colors font-mono">
                      {kpis.produccionHoyLitros}
                    </h3>
                    <span className="text-xs font-bold text-slate-400">L</span>
                  </div>
                </div>
                <div className="w-10 h-10 rounded-2xl bg-blue-100 text-blue-700 flex items-center justify-center font-bold group-hover:scale-110 transition-transform">
                  <span className="material-symbols-outlined text-[20px]" style={{ fontVariationSettings: "'FILL' 1" }}>water_drop</span>
                </div>
              </div>
              <div className="mt-3 pt-2.5 border-t border-slate-100 text-[11px] text-slate-500 font-medium flex items-center justify-between">
                <span>{kpis.produccionHoyKg} kg masa</span>
                <span className="text-blue-700 font-bold">ρ=1.032</span>
              </div>
            </div>

            {/* KPI 4: Rendimiento por Vaca */}
            <div
              onClick={() => navigate('/reports')}
              className="bg-white rounded-3xl p-5 shadow-sm border border-emerald-100 hover:border-emerald-300 hover:shadow-md transition-all cursor-pointer group flex flex-col justify-between"
            >
              <div className="flex items-start justify-between">
                <div>
                  <span className="text-[10px] font-black uppercase tracking-wider text-indigo-700">Rendimiento / Vaca</span>
                  <div className="flex items-baseline gap-1 mt-1">
                    <h3 className="text-2xl font-black text-slate-900 group-hover:text-indigo-700 transition-colors font-mono">
                      {kpis.promedioLitrosVaca}
                    </h3>
                    <span className="text-xs font-bold text-slate-400">L/día</span>
                  </div>
                </div>
                <div className="w-10 h-10 rounded-2xl bg-indigo-100 text-indigo-700 flex items-center justify-center font-bold group-hover:scale-110 transition-transform">
                  <span className="material-symbols-outlined text-[20px]" style={{ fontVariationSettings: "'FILL' 1" }}>monitoring</span>
                </div>
              </div>
              <div className="mt-3 pt-2.5 border-t border-slate-100 text-[11px] text-slate-500 font-medium flex items-center justify-between">
                <span>Promedio por vaca</span>
                <span className="text-indigo-700 font-bold">Ordeño</span>
              </div>
            </div>

            {/* KPI 5: Fincas Activas */}
            <div
              onClick={() => navigate('/farms')}
              className="bg-white rounded-3xl p-5 shadow-sm border border-emerald-100 hover:border-emerald-300 hover:shadow-md transition-all cursor-pointer group flex flex-col justify-between"
            >
              <div className="flex items-start justify-between">
                <div>
                  <span className="text-[10px] font-black uppercase tracking-wider text-amber-700">Fincas Activas</span>
                  <div className="flex items-baseline gap-1 mt-1">
                    <h3 className="text-2xl font-black text-slate-900 group-hover:text-amber-700 transition-colors font-mono">
                      {kpis.totalFincas}
                    </h3>
                    <span className="text-xs font-bold text-slate-400">predios</span>
                  </div>
                </div>
                <div className="w-10 h-10 rounded-2xl bg-amber-100 text-amber-700 flex items-center justify-center font-bold group-hover:scale-110 transition-transform">
                  <span className="material-symbols-outlined text-[20px]" style={{ fontVariationSettings: "'FILL' 1" }}>landscape</span>
                </div>
              </div>
              <div className="mt-3 pt-2.5 border-t border-slate-100 text-[11px] text-slate-500 font-medium flex items-center justify-between">
                <span>Georreferenciadas</span>
                <span className="text-amber-700 font-bold">Ver mapa →</span>
              </div>
            </div>

            {/* KPI 6: Alertas Sanitarias (Semáforo Rojo / Verde) */}
            <div
              onClick={() => navigate('/animals?estado=Enferma')}
              className={`rounded-3xl p-5 shadow-sm border transition-all cursor-pointer group flex flex-col justify-between ${
                kpis.alertasMedicas > 0
                  ? 'bg-rose-50 border-rose-200 hover:border-rose-400'
                  : 'bg-white border-emerald-100 hover:border-emerald-300'
              }`}
            >
              <div className="flex items-start justify-between">
                <div>
                  <span className={`text-[10px] font-black uppercase tracking-wider ${kpis.alertasMedicas > 0 ? 'text-rose-700' : 'text-emerald-700'}`}>
                    Bioseguridad
                  </span>
                  <div className="flex items-baseline gap-1 mt-1">
                    <h3 className={`text-2xl font-black font-mono ${kpis.alertasMedicas > 0 ? 'text-rose-600' : 'text-emerald-700'}`}>
                      {kpis.alertasMedicas}
                    </h3>
                    <span className="text-xs font-bold text-slate-400">alertas</span>
                  </div>
                </div>
                <div className={`w-10 h-10 rounded-2xl flex items-center justify-center font-bold group-hover:scale-110 transition-transform ${
                  kpis.alertasMedicas > 0 ? 'bg-rose-600 text-white shadow-md shadow-rose-600/30' : 'bg-emerald-100 text-emerald-700'
                }`}>
                  <span className="material-symbols-outlined text-[20px]" style={{ fontVariationSettings: "'FILL' 1" }}>
                    {kpis.alertasMedicas > 0 ? 'warning' : 'verified_user'}
                  </span>
                </div>
              </div>
              <div className="mt-3 pt-2.5 border-t border-slate-100 text-[11px] font-medium flex items-center justify-between">
                <span className={kpis.alertasMedicas > 0 ? 'text-rose-700 font-bold' : 'text-slate-500'}>
                  {kpis.alertasMedicas > 0 ? 'En retiro médico' : 'Hato 100% sano'}
                </span>
                <span className={kpis.alertasMedicas > 0 ? 'text-rose-700 font-bold' : 'text-emerald-700 font-bold'}>
                  {kpis.alertasMedicas > 0 ? 'Revisar →' : 'Óptimo ✓'}
                </span>
              </div>
            </div>
          </>
        )}
      </div>

      {/* ── 4 GRÁFICAS DINÁMICAS E INTERACTIVAS (VERDE & BLANCO) ──────────────── */}
      <div className="grid grid-cols-1 lg:grid-cols-2 gap-6">

        {/* 📊 GRÁFICA 1: Cantidad de Fincas, Ganado y UGM por Municipio ───────── */}
        <div className="bg-white rounded-3xl p-6 shadow-sm border border-emerald-100 flex flex-col justify-between">
          <div>
            <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-3 mb-4">
              <div className="flex items-center gap-2.5">
                <div className="w-9 h-9 rounded-2xl bg-emerald-100 text-emerald-800 flex items-center justify-center font-bold">
                  <span className="material-symbols-outlined text-[20px]">bar_chart</span>
                </div>
                <div>
                  <h3 className="font-extrabold text-slate-900 text-base tracking-tight" style={{ fontFamily: 'Outfit, sans-serif' }}>
                    Distribución Territorial por Municipio
                  </h3>
                  <p className="text-xs text-slate-500">Comparativa de densidad y carga zootécnica municipal</p>
                </div>
              </div>

              {/* Selector de Métrica con Botones Semánticos */}
              <div className="flex items-center gap-1 bg-slate-100 p-1 rounded-2xl border border-slate-200">
                <button
                  onClick={() => setTipoMetricaMuni('fincas')}
                  className={`px-2.5 py-1 rounded-xl text-[11px] font-extrabold transition-all ${
                    tipoMetricaMuni === 'fincas'
                      ? 'bg-emerald-600 text-white shadow-sm'
                      : 'text-slate-600 hover:text-slate-900'
                  }`}
                >
                  🏡 Fincas
                </button>
                <button
                  onClick={() => setTipoMetricaMuni('ganado')}
                  className={`px-2.5 py-1 rounded-xl text-[11px] font-extrabold transition-all ${
                    tipoMetricaMuni === 'ganado'
                      ? 'bg-emerald-600 text-white shadow-sm'
                      : 'text-slate-600 hover:text-slate-900'
                  }`}
                >
                  🐮 Ganado
                </button>
                <button
                  onClick={() => setTipoMetricaMuni('ugm')}
                  className={`px-2.5 py-1 rounded-xl text-[11px] font-extrabold transition-all ${
                    tipoMetricaMuni === 'ugm'
                      ? 'bg-teal-600 text-white shadow-sm'
                      : 'text-slate-600 hover:text-slate-900'
                  }`}
                >
                  <span className="inline-flex items-center gap-1"><span className="material-symbols-outlined text-[13px]">balance</span> UGM</span>
                </button>
              </div>
            </div>

            {/* Renderizado de Barras Horizontales Dinámicas */}
            <div className="space-y-3.5 mt-6">
              {loading ? (
                <ChartSkeleton />
              ) : datosPorMunicipio.length === 0 ? (
                <div className="text-center py-10 text-slate-400 italic">No hay datos por municipio.</div>
              ) : (
                datosPorMunicipio.map((d, idx) => {
                  const val = d[tipoMetricaMuni];
                  const pct = Math.round((val / maxValMuni) * 100);
                  const isTop = idx === 0;
                  return (
                    <div key={d.nombre} className="group flex flex-col gap-1">
                      <div className="flex justify-between items-center text-xs">
                        <span className="font-bold text-slate-800 flex items-center gap-1.5">
                          <span className={`w-2 h-2 rounded-full ${isTop ? 'bg-emerald-500 ring-2 ring-emerald-300' : 'bg-slate-300'}`}></span>
                          {d.nombre}
                        </span>
                        <div className="flex items-center gap-2 font-mono">
                          <span className="font-black text-slate-900 text-sm">
                            {val} {tipoMetricaMuni === 'fincas' ? 'fincas' : tipoMetricaMuni === 'ugm' ? 'UGM' : 'cab'}
                          </span>
                          <span className="text-[10px] text-slate-400">({pct}%)</span>
                        </div>
                      </div>
                      <div className="w-full bg-slate-100 h-4 rounded-full overflow-hidden p-0.5 border border-slate-200/60">
                        <div
                          className={`h-full rounded-full transition-all duration-700 ease-out ${
                            isTop
                              ? 'bg-gradient-to-r from-emerald-500 to-teal-500'
                              : 'bg-gradient-to-r from-emerald-600/80 to-emerald-500/80'
                          }`}
                          style={{ width: `${Math.max(pct, 4)}%` }}
                        ></div>
                      </div>
                    </div>
                  );
                })
              )}
            </div>
          </div>

          <div className="mt-6 pt-3 border-t border-slate-100 flex items-center justify-between text-xs text-slate-500">
            <span>Total Territorios: <strong className="text-slate-800">{datosPorMunicipio.length} municipios</strong></span>
            <button
              onClick={() => navigate('/farms')}
              className="text-emerald-700 font-extrabold hover:underline inline-flex items-center gap-1"
            >
              Ver mapa satelital →
            </button>
          </div>
        </div>

        {/* 🥛 GRÁFICA 2: Producción Lechera Semanal Dinámica (Litros vs Kg) ───── */}
        <div className="bg-white rounded-3xl p-6 shadow-sm border border-emerald-100 flex flex-col justify-between">
          <div>
            <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-3 mb-4">
              <div className="flex items-center gap-2.5">
                <div className="w-9 h-9 rounded-2xl bg-blue-100 text-blue-800 flex items-center justify-center font-bold">
                  <span className="material-symbols-outlined text-[20px]">show_chart</span>
                </div>
                <div>
                  <h3 className="font-extrabold text-slate-900 text-base tracking-tight" style={{ fontFamily: 'Outfit, sans-serif' }}>
                    Producción Lechera Semanal
                  </h3>
                  <p className="text-xs text-slate-500">Evolución diaria de ordeño consolidado</p>
                </div>
              </div>

              {/* Selector Litros vs Masa Kg */}
              <div className="flex items-center gap-1 bg-slate-100 p-1 rounded-2xl border border-slate-200">
                <button
                  onClick={() => setUnidadLeche('L')}
                  className={`px-3 py-1 rounded-xl text-[11px] font-extrabold transition-all ${
                    unidadLeche === 'L'
                      ? 'bg-blue-600 text-white shadow-sm'
                      : 'text-slate-600 hover:text-slate-900'
                  }`}
                >
                  <span className="inline-flex items-center gap-1"><span className="material-symbols-outlined text-[13px]">water_drop</span> Litros (L)</span>
                </button>
                <button
                  onClick={() => setUnidadLeche('Kg')}
                  className={`px-3 py-1 rounded-xl text-[11px] font-extrabold transition-all ${
                    unidadLeche === 'Kg'
                      ? 'bg-teal-700 text-white shadow-sm'
                      : 'text-slate-600 hover:text-slate-900'
                  }`}
                >
                  <span className="inline-flex items-center gap-1"><span className="material-symbols-outlined text-[13px]">scale</span> Masa (Kg)</span>
                </button>
              </div>
            </div>

            {/* Barras de Producción Semanal */}
            <div className="space-y-3.5 mt-6">
              {loading ? (
                <ChartSkeleton />
              ) : tendencia.length === 0 ? (
                <div className="text-center py-10 text-slate-400 italic">No hay registros de ordeño esta semana.</div>
              ) : (
                tendencia.map((item) => {
                  const valor = unidadLeche === 'L' ? item.litros : item.kg;
                  const maxRef = unidadLeche === 'L' ? maxTendenciaLitros : maxTendenciaKg;
                  const pct = Math.min(100, Math.round((valor / maxRef) * 100));
                  return (
                    <div key={item.fecha} className="flex items-center gap-3 text-xs group">
                      <span className="w-12 text-slate-500 font-bold shrink-0">{item.fecha}</span>
                      <div className="flex-1 bg-slate-100 h-5 rounded-full overflow-hidden p-0.5 border border-slate-200/60">
                        <div
                          className="bg-gradient-to-r from-blue-500 to-teal-500 h-full rounded-full transition-all duration-700 ease-out"
                          style={{ width: `${Math.max(pct, 5)}%` }}
                        ></div>
                      </div>
                      <span className="w-28 text-right font-black text-slate-900 tabular-nums shrink-0 font-mono">
                        {valor} {unidadLeche}
                        <span className="text-slate-400 font-normal ml-1 text-[10px]">
                          ({unidadLeche === 'L' ? `${item.kg} kg` : `${item.litros} L`})
                        </span>
                      </span>
                    </div>
                  );
                })
              )}
            </div>
          </div>

          <div className="mt-6 pt-3 border-t border-slate-100 flex items-center justify-between text-xs text-slate-600">
            <span>Total Semanal Acumulado:</span>
            <span className="text-blue-700 font-black text-sm font-mono">
              {unidadLeche === 'L' ? `${totalSemanaLitros.toFixed(1)} Litros` : `${totalSemanaKg} Kilogramos`}
            </span>
          </div>
        </div>

        {/* 🧬 GRÁFICA 3: Censo por Razas Bovinas & Demografía ─────────────────── */}
        <div className="bg-white rounded-3xl p-6 shadow-sm border border-emerald-100 flex flex-col justify-between">
          <div>
            <div className="flex items-center gap-2.5 mb-4">
              <div className="w-9 h-9 rounded-2xl bg-teal-100 text-teal-800 flex items-center justify-center font-bold">
                <span className="material-symbols-outlined text-[20px]">donut_large</span>
              </div>
              <div>
                <h3 className="font-extrabold text-slate-900 text-base tracking-tight" style={{ fontFamily: 'Outfit, sans-serif' }}>
                  Composición Genética & Razas
                </h3>
                <p className="text-xs text-slate-500">Distribución porcentual del hato bovino</p>
              </div>
            </div>

            <div className="space-y-3 mt-5">
              {reportes?.censoGanadero?.porRaza?.length ? (
                reportes.censoGanadero.porRaza.slice(0, 5).map((r: any) => {
                  const total = reportes.censoGanadero.totalHembras + reportes.censoGanadero.totalMachos;
                  const pct = total > 0 ? Math.round((r.total / total) * 100) : 0;
                  return (
                    <div key={r.raza} className="flex flex-col gap-1 text-xs">
                      <div className="flex justify-between font-bold text-slate-800">
                        <span>{r.raza}</span>
                        <span className="font-mono text-emerald-800">{r.total} cab ({pct}%)</span>
                      </div>
                      <div className="w-full bg-slate-100 h-3 rounded-full overflow-hidden">
                        <div className="bg-emerald-500 h-full rounded-full" style={{ width: `${pct}%` }}></div>
                      </div>
                    </div>
                  );
                })
              ) : (
                <div className="text-center py-6 px-4 text-slate-400 bg-slate-50 rounded-2xl border border-slate-200/60">
                  <span className="material-symbols-outlined text-3xl text-slate-300 mb-1">pets</span>
                  <p className="text-xs font-bold text-slate-600">Sin bovinos registrados en el censo</p>
                  <p className="text-[11px] text-slate-400 mt-0.5">Sincroniza tus animales desde la app móvil para visualizar el censo genético real.</p>
                </div>
              )}
            </div>
          </div>

          <div className="mt-6 pt-3 border-t border-slate-100 flex items-center justify-between text-xs text-slate-600">
            <span>Estructura Demográfica:</span>
            <span className="font-bold text-emerald-800 inline-flex items-center gap-1">
              <span className="material-symbols-outlined text-[13px]">female</span> {reportes?.censoGanadero?.totalHembras || 0} Hembras · <span className="material-symbols-outlined text-[13px]">male</span> {reportes?.censoGanadero?.totalMachos || 0} Machos
            </span>
          </div>
        </div>

        {/* 💵 GRÁFICA 4: Simulador de Rentabilidad & Requerimiento Forrajero ───── */}
        <div className="bg-white rounded-3xl p-6 shadow-sm border border-emerald-100 flex flex-col justify-between">
          <div>
            <div className="flex items-center justify-between mb-4">
              <div className="flex items-center gap-2.5">
                <div className="w-9 h-9 rounded-2xl bg-amber-100 text-amber-800 flex items-center justify-center font-bold">
                  <span className="material-symbols-outlined text-[20px]">calculate</span>
                </div>
                <div>
                  <h3 className="font-extrabold text-slate-900 text-base tracking-tight" style={{ fontFamily: 'Outfit, sans-serif' }}>
                    Simulador Financiero & Forraje
                  </h3>
                  <p className="text-xs text-slate-500">Proyección de ingresos e ingesta de Materia Seca</p>
                </div>
              </div>

              {/* Botón Divisa */}
              <div className="flex items-center gap-1 bg-slate-100 p-0.5 rounded-xl border border-slate-200">
                <button
                  onClick={() => setMoneda('USD')}
                  className={`px-2 py-0.5 rounded-lg text-[10px] font-black ${
                    moneda === 'USD' ? 'bg-emerald-600 text-white' : 'text-slate-500'
                  }`}
                >
                  USD
                </button>
                <button
                  onClick={() => setMoneda('NIO')}
                  className={`px-2 py-0.5 rounded-lg text-[10px] font-black ${
                    moneda === 'NIO' ? 'bg-emerald-600 text-white' : 'text-slate-500'
                  }`}
                >
                  NIO
                </button>
              </div>
            </div>

            {/* Inputs de Simulación */}
            <div className="grid grid-cols-2 gap-3 mb-4">
              <div className="bg-slate-50 p-3 rounded-2xl border border-slate-200">
                <label className="block text-[10px] font-extrabold text-slate-600 uppercase mb-1">
                  Precio Leche ({currencySymbol}/L)
                </label>
                <input
                  type="number"
                  step="0.01"
                  value={precioLitro}
                  onChange={(e) => setPrecioLitro(Math.max(0, parseFloat(e.target.value) || 0))}
                  className="w-full bg-white border border-slate-300 rounded-xl px-3 py-1 text-slate-900 font-black text-sm focus:ring-2 focus:ring-emerald-500 font-mono"
                />
              </div>

              <div className="bg-slate-50 p-3 rounded-2xl border border-slate-200">
                <label className="block text-[10px] font-extrabold text-slate-600 uppercase mb-1">
                  Costo Forraje ({currencySymbol}/UGM)
                </label>
                <input
                  type="number"
                  step="0.05"
                  value={costoAlimentoPorUgm}
                  onChange={(e) => setCostoAlimentoPorUgm(Math.max(0, parseFloat(e.target.value) || 0))}
                  className="w-full bg-white border border-slate-300 rounded-xl px-3 py-1 text-slate-900 font-black text-sm focus:ring-2 focus:ring-emerald-500 font-mono"
                />
              </div>
            </div>

            {/* Métricas Proyectadas */}
            <div className="grid grid-cols-3 gap-2 text-center">
              <div className="bg-emerald-50 p-3 rounded-2xl border border-emerald-200">
                <p className="text-[10px] font-extrabold text-emerald-800 uppercase">Ingreso Día</p>
                <p className="text-base font-black text-emerald-900 font-mono mt-0.5">{currencySymbol}{ingresoBrutoDiario}</p>
              </div>
              <div className="bg-teal-50 p-3 rounded-2xl border border-teal-200">
                <p className="text-[10px] font-extrabold text-teal-800 uppercase">Margen Neto</p>
                <p className="text-base font-black text-teal-900 font-mono mt-0.5">{currencySymbol}{margenBrutoDiario}</p>
              </div>
              <div className="bg-indigo-50 p-3 rounded-2xl border border-indigo-200">
                <p className="text-[10px] font-extrabold text-indigo-800 uppercase">Mes (30d)</p>
                <p className="text-base font-black text-indigo-900 font-mono mt-0.5">{currencySymbol}{ingresoBrutoMensual}</p>
              </div>
            </div>

            {/* Materia Seca Card */}
            <div className="mt-3 p-3 bg-slate-50 rounded-2xl border border-slate-200 flex items-center justify-between text-xs">
              <span className="font-bold text-slate-700">Demanda Diaria Materia Seca (MS):</span>
              <span className="font-black text-emerald-800 font-mono bg-emerald-100 px-2.5 py-0.5 rounded-lg">
                {consumoDiarioMS} kg MS/día
              </span>
            </div>
          </div>

          <div className="mt-4 pt-3 border-t border-slate-100 flex justify-end">
            <span className="text-[11px] text-slate-400">Basado en {kpis.totalUGM} UGM × 450 kg × 3%</span>
          </div>
        </div>
      </div>

      {/* ── Tabla Dinámica de Fincas Filtrada ─────────────────────────────────── */}
      <div className="bg-white rounded-3xl p-6 shadow-sm border border-emerald-100">
        <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-4 mb-5">
          <div className="flex items-center gap-2.5">
            <div className="w-9 h-9 rounded-2xl bg-emerald-100 text-emerald-800 flex items-center justify-center font-bold">
              <span className="material-symbols-outlined text-[20px]">domain</span>
            </div>
            <div>
              <h3 className="font-extrabold text-slate-900 text-base tracking-tight" style={{ fontFamily: 'Outfit, sans-serif' }}>
                Directorio & Padrón Territorial de Fincas
              </h3>
              <p className="text-xs text-slate-500">
                Mostrando {fincasFiltradas.length} predios en {selectedMunicipio === 'TODOS' ? 'todos los municipios' : selectedMunicipio}
              </p>
            </div>
          </div>

          {/* Botones de Acción de Fincas */}
          <div className="flex items-center gap-2">
            <button
              onClick={() => navigate('/farms')}
              className="px-4 py-2 bg-blue-600 hover:bg-blue-700 text-white font-extrabold text-xs rounded-xl transition-all shadow-md shadow-blue-600/20 inline-flex items-center gap-1.5"
            >
              <span className="material-symbols-outlined text-[16px]">pin_drop</span>
              Explorar en Mapa
            </button>
          </div>
        </div>

        <div className="overflow-x-auto">
          <table className="w-full text-left text-xs border-collapse">
            <thead>
              <tr className="border-b border-slate-200 text-slate-400 font-black uppercase tracking-wider text-[10px]">
                <th className="py-3 px-3">Finca & Productor</th>
                <th className="py-3 px-3">Ubicación (Municipio / Comarca)</th>
                <th className="py-3 px-3 text-center">Censo & Carga</th>
                <th className="py-3 px-3 text-center">Semáforo Sanitario</th>
                <th className="py-3 px-3 text-right">Acción</th>
              </tr>
            </thead>
            <tbody className="divide-y divide-slate-100">
              {fincasFiltradas.length === 0 ? (
                <tr>
                  <td colSpan={5} className="py-10 text-center text-slate-400 italic">
                    No se encontraron fincas en este municipio.
                  </td>
                </tr>
              ) : (
                fincasFiltradas.map((finca) => (
                  <tr
                    key={finca.id}
                    className="hover:bg-emerald-50/50 transition-colors group cursor-pointer"
                    onClick={() => navigate(`/farms/${finca.id}`)}
                  >
                    <td className="py-3.5 px-3">
                      <div className="font-extrabold text-slate-900 group-hover:text-emerald-700 transition-colors flex items-center gap-1.5">
                        <span className="material-symbols-outlined text-emerald-600 text-sm">home_work</span>
                        {finca.nombre}
                      </div>
                      <div className="text-[11px] text-slate-500 font-medium">{finca.ganaderoNombre}</div>
                    </td>
                    <td className="py-3.5 px-3 text-slate-600">
                      <span className="font-bold text-slate-800">{finca.municipio || '—'}</span>
                      {finca.comarca && <span className="text-slate-400 block text-[10px]">{finca.comarca}</span>}
                    </td>
                    <td className="py-3.5 px-3 text-center">
                      <span className="font-black text-slate-900 font-mono text-sm">{finca.totalGanado} cab</span>
                      <span className="text-emerald-700 text-[10px] block font-mono font-bold">({finca.totalUGM} UGM)</span>
                    </td>
                    <td className="py-3.5 px-3 text-center">
                      {finca.tieneAlertasSanitarias ? (
                        <span className="inline-flex items-center gap-1.5 px-3 py-1 rounded-full bg-rose-100 text-rose-800 font-black text-[10px] border border-rose-200">
                          <span className="w-2 h-2 rounded-full bg-rose-600 animate-pulse"></span>
                          Retiro Sanitario
                        </span>
                      ) : (
                        <span className="inline-flex items-center gap-1.5 px-3 py-1 rounded-full bg-emerald-100 text-emerald-800 font-black text-[10px] border border-emerald-200">
                          <span className="w-2 h-2 rounded-full bg-emerald-600"></span>
                          Óptimo
                        </span>
                      )}
                    </td>
                    <td className="py-3.5 px-3 text-right">
                      <button
                        onClick={(e) => {
                          e.stopPropagation();
                          navigate(`/farms/${finca.id}`);
                        }}
                        className="px-3 py-1.5 bg-slate-100 hover:bg-emerald-600 hover:text-white text-slate-700 font-bold rounded-xl transition-all text-xs inline-flex items-center gap-1"
                      >
                        <span>Ficha</span>
                        <span className="material-symbols-outlined text-[14px]">arrow_forward</span>
                      </button>
                    </td>
                  </tr>
                ))
              )}
            </tbody>
          </table>
        </div>
      </div>
    </div>
  );
};

export default Dashboard;
