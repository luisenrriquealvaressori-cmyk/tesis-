import { useEffect, useState, useCallback } from 'react';
import { useNavigate } from 'react-router-dom';
import { useAuth } from '../context/AuthContext';
import { fetchKpis, fetchMapaFincas, fetchProduccionTendencia } from '../services/api';

// ── Skeleton Loader ─────────────────────────────────────────────────────────
const KpiSkeleton = () => (
  <div className="bg-white rounded-2xl p-5 shadow-sm border border-slate-100 flex items-center justify-between">
    <div className="flex flex-col gap-2 flex-1">
      <div className="skeleton h-3 w-24 rounded"></div>
      <div className="skeleton h-7 w-16 rounded"></div>
      <div className="skeleton h-2.5 w-32 rounded"></div>
    </div>
    <div className="skeleton w-12 h-12 rounded-xl"></div>
  </div>
);

const RowSkeleton = () => (
  <tr>
    {[1,2,3,4,5].map(i => (
      <td key={i} className="py-3 px-3">
        <div className="skeleton h-3.5 rounded w-full"></div>
      </td>
    ))}
  </tr>
);

const BarSkeleton = () => (
  <div className="flex items-center gap-3">
    <div className="skeleton h-3 w-12 rounded"></div>
    <div className="skeleton h-4 flex-1 rounded-full"></div>
    <div className="skeleton h-3 w-20 rounded"></div>
  </div>
);

// ── Greeting helper ──────────────────────────────────────────────────────────
const getGreeting = (nombre: string | null) => {
  const hour = new Date().getHours();
  const firstName = nombre ? nombre.trim().split(' ')[0] : 'Administrador';
  if (hour >= 5 && hour < 12) return `Buenos días, ${firstName} ☀️`;
  if (hour >= 12 && hour < 19) return `Buenas tardes, ${firstName} 🌞`;
  return `Buenas noches, ${firstName} 🌙`;
};

// ── KPI Card ────────────────────────────────────────────────────────────────
interface KpiCardProps {
  label: string;
  value: string;
  sub: string;
  icon: string;
  colorClass: string;
  borderClass: string;
  bgIconClass: string;
  delay?: string;
  onClick?: () => void;
  badge?: string;
}
const KpiCard = ({ label, value, sub, icon, colorClass, borderClass, bgIconClass, delay = '', onClick, badge }: KpiCardProps) => (
  <div
    onClick={onClick}
    className={`bg-white rounded-2xl p-5 shadow-sm border ${borderClass} flex items-center justify-between hover:shadow-md card-hover-effect animate-slide-up ${delay} ${onClick ? 'cursor-pointer group' : ''}`}
  >
    <div>
      <div className="flex items-center gap-2 mb-1">
        <p className={`text-xs font-bold uppercase tracking-wider ${colorClass}`}>{label}</p>
        {badge && (
          <span className="text-[10px] font-extrabold px-1.5 py-0.5 rounded-full bg-emerald-100 text-emerald-800">
            {badge}
          </span>
        )}
      </div>
      <h3 className={`text-2xl font-black ${colorClass} ${onClick ? 'group-hover:translate-x-1 transition-transform' : ''}`}>{value}</h3>
      <p className={`text-xs font-medium mt-1 ${colorClass} opacity-75 flex items-center gap-1`}>
        {sub}
        {onClick && <span className="material-symbols-outlined text-[14px] opacity-0 group-hover:opacity-100 transition-opacity">arrow_forward</span>}
      </p>
    </div>
    <div className={`w-12 h-12 rounded-xl ${bgIconClass} ${colorClass} flex items-center justify-center shrink-0 shadow-sm ${onClick ? 'group-hover:scale-110 transition-transform' : ''}`}>
      <span className="material-symbols-outlined text-2xl" style={{ fontVariationSettings: "'FILL' 1" }}>{icon}</span>
    </div>
  </div>
);

// ── Main Component ──────────────────────────────────────────────────────────
const Dashboard = () => {
  const { nombre } = useAuth();
  const navigate = useNavigate();
  const [kpis, setKpis] = useState({
    totalFincas: 0, totalVacas: 0, totalUGM: 0, alertasMedicas: 0,
    produccionHoyLitros: 0, produccionHoyKg: 0, promedioLitrosVaca: 0
  });
  const [tendencia, setTendencia] = useState<any[]>([]);
  const [fincas, setFincas] = useState<any[]>([]);
  const [loading, setLoading] = useState(true);
  const [refreshing, setRefreshing] = useState(false);
  const [lastUpdated, setLastUpdated] = useState<Date | null>(null);
  const [precioLitro, setPrecioLitro] = useState<number>(0.45); // USD o Moneda Local por Litro
  const [moneda, setMoneda] = useState<'USD' | 'NIO'>('USD');
  const [showUgmModal, setShowUgmModal] = useState(false);

  const loadData = useCallback(async (isRefresh = false) => {
    if (isRefresh) setRefreshing(true);
    else setLoading(true);
    try {
      const [kpiData, fincasData, tendenciaData] = await Promise.all([
        fetchKpis(), fetchMapaFincas(), fetchProduccionTendencia()
      ]);
      setKpis(kpiData);
      setFincas(fincasData);
      setTendencia(tendenciaData);
      setLastUpdated(new Date());
    } catch (error) {
      console.error('Failed to load dashboard data', error);
    } finally {
      setLoading(false);
      setRefreshing(false);
    }
  }, []);

  useEffect(() => { loadData(); }, [loadData]);

  const maxTendencia = tendencia.length > 0 ? Math.max(...tendencia.map(t => t.litros), 10) : 10;
  const currencySymbol = moneda === 'USD' ? '$' : 'C$';
  const perdidaRetiroEstimada = (kpis.alertasMedicas * kpis.promedioLitrosVaca * precioLitro).toFixed(2);

  return (
    <div className="flex flex-col gap-6">
      
      {/* ── Modal Desglose UGM ──────────────────────────────── */}
      {showUgmModal && (
        <div className="fixed inset-0 bg-black/40 backdrop-blur-sm z-50 flex items-center justify-center p-4 animate-fade-in" onClick={() => setShowUgmModal(false)}>
          <div className="bg-white rounded-2xl max-w-lg w-full p-6 shadow-2xl animate-scale-in" onClick={e => e.stopPropagation()}>
            <div className="flex items-center justify-between mb-4 border-b border-slate-100 pb-3">
              <div className="flex items-center gap-2">
                <div className="w-9 h-9 rounded-xl bg-teal-100 text-teal-800 flex items-center justify-center font-bold">
                  <span className="material-symbols-outlined text-[20px]">scale</span>
                </div>
                <div>
                  <h3 className="font-extrabold text-slate-900 text-lg" style={{ fontFamily: 'Outfit, sans-serif' }}>Desglose de Carga Animal (UGM)</h3>
                  <p className="text-xs text-slate-500">Unidad de Ganado Mayor según norma técnica FAO/IICA</p>
                </div>
              </div>
              <button onClick={() => setShowUgmModal(false)} className="text-slate-400 hover:text-slate-700 p-1">
                <span className="material-symbols-outlined text-[20px]">close</span>
              </button>
            </div>

            <div className="space-y-3 text-xs mb-5">
              <div className="p-3 rounded-xl bg-slate-50 border border-slate-200 flex justify-between items-center">
                <div>
                  <p className="font-bold text-slate-800">Toro Reproductor (&gt;24 meses)</p>
                  <p className="text-[11px] text-slate-500">Factor: 1.2 UGM</p>
                </div>
                <span className="font-mono font-bold text-teal-700 text-sm">1.2 UGM</span>
              </div>
              <div className="p-3 rounded-xl bg-slate-50 border border-slate-200 flex justify-between items-center">
                <div>
                  <p className="font-bold text-slate-800">Vaca Adulta (&gt;24 meses)</p>
                  <p className="text-[11px] text-slate-500">Factor base de referencia estándar</p>
                </div>
                <span className="font-mono font-bold text-teal-700 text-sm">1.0 UGM</span>
              </div>
              <div className="p-3 rounded-xl bg-slate-50 border border-slate-200 flex justify-between items-center">
                <div>
                  <p className="font-bold text-slate-800">Vaquilla / Novillo (12 - 24 meses)</p>
                  <p className="text-[11px] text-slate-500">Ganado en crecimiento</p>
                </div>
                <span className="font-mono font-bold text-teal-700 text-sm">0.7 UGM</span>
              </div>
              <div className="p-3 rounded-xl bg-slate-50 border border-slate-200 flex justify-between items-center">
                <div>
                  <p className="font-bold text-slate-800">Ternero / Cría (&lt;12 meses)</p>
                  <p className="text-[11px] text-slate-500">Lactantes o destetes</p>
                </div>
                <span className="font-mono font-bold text-teal-700 text-sm">0.4 UGM</span>
              </div>
            </div>

            <div className="p-4 rounded-xl bg-emerald-50 border border-emerald-200 flex items-center justify-between">
              <div>
                <p className="text-xs font-bold text-emerald-900">Total UGM Global del Sistema:</p>
                <p className="text-[11px] text-emerald-700">Equivalencia forrajera consolidada</p>
              </div>
              <span className="text-xl font-black text-emerald-800 font-mono">{kpis.totalUGM} UGM</span>
            </div>

            <div className="mt-5 flex justify-end">
              <button
                onClick={() => { setShowUgmModal(false); navigate('/animals'); }}
                className="px-4 py-2 bg-teal-600 hover:bg-teal-700 text-white text-xs font-bold rounded-xl transition-all inline-flex items-center gap-1.5"
              >
                <span>Ver todos los animales</span>
                <span className="material-symbols-outlined text-[16px]">arrow_forward</span>
              </button>
            </div>
          </div>
        </div>
      )}

      {/* ── Banner Principal ─────────────────────────────────────────── */}
      <div className="rounded-2xl bg-gradient-to-r from-[#012d1d] via-[#0b4d34] to-[#125c40] p-6 text-white shadow-xl relative overflow-hidden animate-fade-in">
        <div className="absolute right-0 top-0 w-96 h-96 bg-emerald-400/10 rounded-full blur-3xl pointer-events-none"></div>
        <div className="absolute -left-8 -bottom-8 w-48 h-48 bg-teal-400/5 rounded-full blur-2xl pointer-events-none"></div>
        <div className="flex flex-col md:flex-row md:items-center justify-between gap-4 relative z-10">
          <div className="flex items-start gap-4">
            <div className="hidden sm:flex w-16 h-16 rounded-2xl bg-white p-1.5 shadow-xl shadow-emerald-950/80 shrink-0 ring-2 ring-emerald-400/40">
              <img src="/logo.png" alt="AgroStats Web Logo" className="w-full h-full object-contain rounded-xl" />
            </div>
            <div>
              <div className="inline-flex items-center gap-2 px-3 py-1 rounded-full bg-emerald-500/20 border border-emerald-400/30 text-emerald-300 text-xs font-bold mb-2">
                <span className="w-2 h-2 rounded-full bg-emerald-400 animate-pulse"></span>
                AgroStats Web · Control Zootécnico & Trazabilidad Bovina
              </div>
              <h2 className="text-3xl font-extrabold tracking-tight" style={{ fontFamily: 'Outfit, Inter, sans-serif' }}>
                {getGreeting(nombre)}
              </h2>
              <p className="text-emerald-100/80 text-sm mt-1">
                Centro de control ejecutivo · Producción láctea, censo bovino, pesajes y bioseguridad en tiempo real.
              </p>
              {lastUpdated && (
                <p className="text-emerald-300/50 text-xs mt-2 font-mono">
                  Última actualización: {lastUpdated.toLocaleTimeString('es-NI')}
                </p>
              )}
            </div>
          </div>
          <div className="flex items-center gap-3">
            <div className="bg-emerald-950/60 border border-emerald-700/50 px-4 py-2 rounded-xl text-center shadow-inner">
              <p className="text-[11px] text-emerald-300 uppercase font-bold tracking-wider">Densidad Leche</p>
              <p className="text-lg font-black text-white">1.032 kg/L</p>
            </div>
            <button
              onClick={() => loadData(true)}
              disabled={refreshing}
              className="flex items-center gap-2 px-4 py-2 rounded-xl bg-emerald-500/20 border border-emerald-400/30 text-emerald-300 text-xs font-bold hover:bg-emerald-500/30 transition-all disabled:opacity-50"
              title="Actualizar datos"
            >
              <span className={`material-symbols-outlined text-[18px] ${refreshing ? 'animate-spin' : ''}`}>refresh</span>
              {refreshing ? 'Actualizando...' : 'Actualizar'}
            </button>
          </div>
        </div>
      </div>

      {/* ── Banner Alerta Bioseguridad / Sanitaria ─────────── */}
      {!loading && kpis.alertasMedicas > 0 && (
        <div className="bg-rose-50 border-l-4 border-rose-600 p-4 rounded-xl shadow-sm flex flex-col sm:flex-row sm:items-center justify-between gap-3 animate-fade-in">
          <div className="flex items-center gap-3">
            <div className="w-10 h-10 rounded-xl bg-rose-100 flex items-center justify-center shrink-0">
              <span className="material-symbols-outlined text-rose-600 text-2xl" style={{ fontVariationSettings: "'FILL' 1" }}>emergency</span>
            </div>
            <div>
              <h4 className="font-bold text-rose-900 text-sm">Alerta Sanitaria y de Bioseguridad IPSA Activa</h4>
              <p className="text-xs text-rose-700">Se han detectado {kpis.alertasMedicas} casos clínicos en las últimas 72 horas. Verifique animales en cuarentena o retiro lácteo.</p>
            </div>
          </div>
          <div className="flex items-center gap-2 shrink-0">
            <button
              onClick={() => navigate('/animals?estado=Enferma')}
              className="px-4 py-2 bg-rose-600 hover:bg-rose-700 text-white font-bold text-xs rounded-xl transition-colors shadow-sm inline-flex items-center gap-1.5"
            >
              <span className="material-symbols-outlined text-[16px]">healing</span>
              Ver {kpis.alertasMedicas} Casos Activos
            </button>
          </div>
        </div>
      )}

      {/* ── KPI Grid con Drill-Down Interactivo ────────────────── */}
      <div className="grid grid-cols-1 md:grid-cols-2 lg:grid-cols-4 gap-4">
        {loading ? (
          [1,2,3,4].map(i => <KpiSkeleton key={i} />)
        ) : (
          <>
            <KpiCard
              label="Total Fincas"
              value={String(kpis.totalFincas)}
              sub="Ver mapa de propiedades"
              icon="landscape"
              colorClass="text-emerald-800"
              borderClass="border-emerald-100 hover:border-emerald-300"
              bgIconClass="bg-emerald-100"
              delay="delay-75"
              onClick={() => navigate('/farms')}
              badge="GPS"
            />
            <KpiCard
              label="Censo / UGM"
              value={`${kpis.totalVacas} cab`}
              sub={`${kpis.totalUGM} UGM · Ver desglose`}
              icon="pets"
              colorClass="text-teal-700"
              borderClass="border-teal-100 hover:border-teal-300"
              bgIconClass="bg-teal-100"
              delay="delay-150"
              onClick={() => setShowUgmModal(true)}
              badge="FAO"
            />
            <KpiCard
              label="Producción Hoy"
              value={`${kpis.produccionHoyLitros} L`}
              sub={`${kpis.produccionHoyKg} kg · ${kpis.promedioLitrosVaca} L/vaca`}
              icon="water_drop"
              colorClass="text-blue-700"
              borderClass="border-blue-100 hover:border-blue-300"
              bgIconClass="bg-blue-100"
              delay="delay-225"
              onClick={() => navigate('/reports')}
              badge="Ordeño"
            />
            <div
              onClick={() => navigate('/animals?estado=Enferma')}
              className={`bg-white rounded-2xl p-5 shadow-sm border ${kpis.alertasMedicas > 0 ? 'border-rose-200 ring-2 ring-rose-100 hover:border-rose-300' : 'border-slate-100 hover:border-slate-300'} flex items-center justify-between hover:shadow-md card-hover-effect animate-slide-up delay-300 cursor-pointer group`}
            >
              <div>
                <p className="text-xs font-bold text-rose-700 uppercase tracking-wider mb-1">Alertas Médicas</p>
                <h3 className={`text-2xl font-black ${kpis.alertasMedicas > 0 ? 'text-rose-600' : 'text-slate-400'} group-hover:translate-x-1 transition-transform`}>
                  {kpis.alertasMedicas}
                </h3>
                <p className="text-xs text-rose-600 font-medium mt-1 flex items-center gap-1">
                  Filtrar en panel de ganado
                  <span className="material-symbols-outlined text-[14px] opacity-0 group-hover:opacity-100 transition-opacity">arrow_forward</span>
                </p>
              </div>
              <div className={`w-12 h-12 rounded-xl ${kpis.alertasMedicas > 0 ? 'bg-rose-100' : 'bg-slate-100'} flex items-center justify-center group-hover:scale-110 transition-transform`}>
                <span className={`material-symbols-outlined text-2xl ${kpis.alertasMedicas > 0 ? 'text-rose-600' : 'text-slate-400'}`} style={{ fontVariationSettings: "'FILL' 1" }}>
                  {kpis.alertasMedicas > 0 ? 'warning' : 'check_circle'}
                </span>
              </div>
            </div>
          </>
        )}
      </div>

      {/* ── Tendencia + Simulador Financiero ─────────────────────── */}
      <div className="grid grid-cols-1 lg:grid-cols-3 gap-6">

        {/* Tendencia semanal */}
        <div className="bg-white rounded-2xl p-6 shadow-sm border border-slate-200 flex flex-col justify-between animate-slide-up delay-150">
          <div>
            <div className="flex items-center justify-between mb-4">
              <h3 className="font-bold text-slate-900 text-lg flex items-center gap-2" style={{ fontFamily: 'Outfit, Inter, sans-serif' }}>
                <span className="material-symbols-outlined text-emerald-600">show_chart</span>
                Tendencia Semanal
              </h3>
              <span className="text-xs font-semibold px-2.5 py-1 bg-emerald-100 text-emerald-800 rounded-full">Últimos 7 días</span>
            </div>
            <p className="text-xs text-slate-500 mb-5">Volumen diario consolidado de leche entregada por las fincas.</p>

            <div className="space-y-3.5">
              {loading ? (
                [1,2,3,4,5,6,7].map(i => <BarSkeleton key={i} />)
              ) : tendencia.length === 0 ? (
                <div className="text-center py-6">
                  <span className="material-symbols-outlined text-slate-300 text-5xl">bar_chart</span>
                  <p className="text-sm text-slate-400 italic mt-2">No hay datos de ordeño esta semana.</p>
                </div>
              ) : (
                tendencia.map((item, idx) => {
                  const pct = Math.min(100, Math.round((item.litros / maxTendencia) * 100));
                  return (
                    <div key={idx} className="flex items-center gap-3 text-xs group">
                      <span className="w-12 text-slate-500 font-bold shrink-0">{item.fecha}</span>
                      <div className="flex-1 bg-slate-100 h-5 rounded-full overflow-hidden">
                        <div
                          className="bg-gradient-to-r from-emerald-500 to-teal-600 h-full rounded-full transition-all duration-700 ease-out"
                          style={{ width: `${pct}%` }}
                        ></div>
                      </div>
                      <span className="w-24 text-right font-black text-slate-700 tabular-nums shrink-0">
                        {item.litros}L
                        <span className="text-slate-400 font-normal ml-0.5 text-[10px]">({item.kg}kg)</span>
                      </span>
                    </div>
                  );
                })
              )}
            </div>
          </div>

          <div className="mt-6 pt-4 border-t border-slate-100 flex items-center justify-between text-xs font-semibold text-slate-600">
            <span>Promedio por Vaca:</span>
            <span className="text-emerald-700 font-bold text-sm">
              {loading ? <span className="skeleton inline-block w-20 h-4 rounded"></span> : `${kpis.promedioLitrosVaca} L/vaca/día`}
            </span>
          </div>
        </div>

        {/* ── Simulador Financiero y Calculadora Zootécnica ────────────────────────────── */}
        <div className="bg-gradient-to-br from-slate-900 via-emerald-950 to-teal-950 text-white rounded-2xl p-6 shadow-xl border border-emerald-500/20 flex flex-col justify-between animate-slide-up delay-200">
          <div>
            <div className="flex items-center justify-between mb-4">
              <div className="flex items-center gap-2">
                <span className="material-symbols-outlined text-emerald-400 text-2xl" style={{ fontVariationSettings: "'FILL' 1" }}>
                  calculate
                </span>
                <h3 className="font-bold text-lg text-white" style={{ fontFamily: 'Outfit, sans-serif' }}>
                  Simulador de Rentabilidad
                </h3>
              </div>
              <div className="flex items-center gap-1 bg-white/10 p-0.5 rounded-lg border border-white/15">
                <button
                  onClick={() => setMoneda('USD')}
                  className={`px-2 py-0.5 rounded text-[10px] font-bold ${moneda === 'USD' ? 'bg-emerald-500 text-white' : 'text-emerald-300/70 hover:text-white'}`}
                >
                  USD
                </button>
                <button
                  onClick={() => setMoneda('NIO')}
                  className={`px-2 py-0.5 rounded text-[10px] font-bold ${moneda === 'NIO' ? 'bg-emerald-500 text-white' : 'text-emerald-300/70 hover:text-white'}`}
                >
                  NIO
                </button>
              </div>
            </div>

            <p className="text-xs text-emerald-100/70 mb-4">
              Proyección de ingresos brutos por venta de leche y requerimientos diarios de Materia Seca (MS) para la carga animal UGM.
            </p>

            {/* Input Precio por Litro */}
            <div className="bg-white/10 backdrop-blur-md p-3.5 rounded-xl border border-white/15 mb-4">
              <label className="block text-[11px] font-extrabold text-emerald-300 uppercase tracking-wider mb-1">
                Precio de Leche ({currencySymbol} / Litro)
              </label>
              <div className="flex items-center gap-2">
                <span className="text-lg font-extrabold text-emerald-400">{currencySymbol}</span>
                <input
                  type="number"
                  step="0.01"
                  value={precioLitro}
                  onChange={(e) => setPrecioLitro(Math.max(0, parseFloat(e.target.value) || 0))}
                  className="w-full bg-slate-950/60 border border-emerald-500/30 rounded-lg px-3 py-1.5 text-white font-extrabold text-sm focus:outline-none focus:ring-2 focus:ring-emerald-400"
                />
              </div>
            </div>

            {/* Proyecciones */}
            <div className="grid grid-cols-2 gap-3 text-xs">
              <div className="bg-slate-950/40 p-3 rounded-xl border border-white/10">
                <p className="text-[10px] font-bold text-slate-400 uppercase">Ingreso Diario Leche</p>
                <p className="text-xl font-black text-emerald-400 mt-1">
                  {currencySymbol}{(kpis.produccionHoyLitros * precioLitro).toFixed(2)}
                </p>
                <p className="text-[10px] text-emerald-200/60 mt-0.5">{kpis.produccionHoyLitros} L recolectados</p>
              </div>

              <div className="bg-slate-950/40 p-3 rounded-xl border border-white/10">
                <p className="text-[10px] font-bold text-slate-400 uppercase">Ingreso Mensual (30d)</p>
                <p className="text-xl font-black text-teal-300 mt-1">
                  {currencySymbol}{(kpis.produccionHoyLitros * precioLitro * 30).toFixed(2)}
                </p>
                <p className="text-[10px] text-teal-200/60 mt-0.5">Proyección sostenida</p>
              </div>
            </div>

            {/* Impacto por Retiro de Medicamento */}
            {kpis.alertasMedicas > 0 && (
              <div className="mt-3 p-2.5 bg-rose-500/20 border border-rose-500/30 rounded-xl text-xs flex items-center justify-between">
                <div>
                  <p className="text-[11px] font-bold text-rose-300">Descarte Sanitario Estimado (Día):</p>
                  <p className="text-[10px] text-rose-200/70">{kpis.alertasMedicas} vaca(s) bajo tratamiento</p>
                </div>
                <span className="font-mono font-bold text-rose-300">
                  -{currencySymbol}{perdidaRetiroEstimada}
                </span>
              </div>
            )}

            {/* Requerimiento de Materia Seca */}
            <div className="mt-3 p-3 bg-emerald-500/10 rounded-xl border border-emerald-400/20 flex items-center justify-between text-xs">
              <div>
                <p className="font-bold text-emerald-200">Consumo Diario Materia Seca (MS):</p>
                <p className="text-[11px] text-emerald-300/70">Calculado al 3% peso vivo por UGM</p>
              </div>
              <span className="text-base font-black text-emerald-300 bg-emerald-950/80 px-3 py-1 rounded-lg border border-emerald-400/30">
                {(kpis.totalUGM * 450 * 0.03).toFixed(1)} kg MS/día
              </span>
            </div>
          </div>
        </div>

        {/* Tabla de fincas */}
        <div className="lg:col-span-2 bg-white rounded-2xl p-6 shadow-sm border border-slate-200 flex flex-col animate-slide-up delay-225">
          <div className="flex items-center justify-between mb-4">
            <h3 className="font-bold text-slate-900 text-lg flex items-center gap-2" style={{ fontFamily: 'Outfit, Inter, sans-serif' }}>
              <span className="material-symbols-outlined text-teal-600" style={{ fontVariationSettings: "'FILL' 1" }}>map</span>
              Resumen Geográfico de Fincas &amp; Hato
            </h3>
            <span className="text-xs font-semibold px-2.5 py-1 bg-slate-100 text-slate-600 rounded-full">
              {loading ? '…' : `${fincas.length} fincas activas`}
            </span>
          </div>

          <div className="overflow-x-auto flex-1">
            <table className="w-full text-left text-xs border-collapse">
              <thead>
                <tr className="border-b border-slate-200 text-slate-400 font-bold uppercase tracking-wider">
                  <th className="py-2.5 px-3">Finca</th>
                  <th className="py-2.5 px-3">Ganadero</th>
                  <th className="py-2.5 px-3">Municipio / Comarca</th>
                  <th className="py-2.5 px-3 text-center">Ganado / UGM</th>
                  <th className="py-2.5 px-3 text-center">Estado Sanitario</th>
                </tr>
              </thead>
              <tbody className="divide-y divide-slate-100">
                {loading ? (
                  [1,2,3,4].map(i => <RowSkeleton key={i} />)
                ) : fincas.length === 0 ? (
                  <tr>
                    <td colSpan={5} className="py-12 text-center">
                      <span className="material-symbols-outlined text-slate-300 text-5xl block mb-2">domain_disabled</span>
                      <p className="text-slate-400 italic text-sm">No hay fincas registradas aún.</p>
                      <p className="text-slate-300 text-xs mt-1">Los ganaderos deben sincronizar la app móvil.</p>
                    </td>
                  </tr>
                ) : (
                  fincas.map((finca) => (
                    <tr
                      key={finca.id}
                      className="hover:bg-emerald-50/60 transition-colors group cursor-pointer"
                      onClick={() => navigate(`/farms/${finca.id}`)}
                      title={`Ver detalle de ${finca.nombre}`}
                    >
                      <td className="py-3 px-3 font-bold text-slate-900">
                        <div className="flex items-center gap-2">
                          <span className="material-symbols-outlined text-emerald-600 text-base group-hover:scale-110 transition-transform" style={{ fontVariationSettings: "'FILL' 1" }}>domain</span>
                          {finca.nombre}
                        </div>
                      </td>
                      <td className="py-3 px-3 text-slate-700 font-medium">{finca.ganaderoNombre}</td>
                      <td className="py-3 px-3 text-slate-500">{finca.municipio}{finca.comarca ? ` · ${finca.comarca}` : ''}</td>
                      <td className="py-3 px-3 text-center">
                        <span className="font-bold text-slate-800">{finca.totalGanado} cab</span>
                        <span className="text-slate-400 text-[10px] ml-1">({finca.totalUGM} UGM)</span>
                      </td>
                      <td className="py-3 px-3 text-center">
                        {finca.tieneAlertasSanitarias ? (
                          <span className="inline-flex items-center gap-1.5 px-2.5 py-1 rounded-full bg-rose-100 text-rose-700 font-bold text-[10px]">
                            <span className="w-1.5 h-1.5 rounded-full bg-rose-500 animate-pulse"></span>
                            {finca.ultimaAlerta || 'Alerta Sanitaria'}
                          </span>
                        ) : (
                          <span className="inline-flex items-center gap-1.5 px-2.5 py-1 rounded-full bg-emerald-100 text-emerald-800 font-bold text-[10px]">
                            <span className="w-1.5 h-1.5 rounded-full bg-emerald-500"></span>
                            Sin novedades
                          </span>
                        )}
                      </td>
                    </tr>
                  ))
                )}
              </tbody>
            </table>
          </div>
        </div>
      </div>
    </div>
  );
};

export default Dashboard;
