import { useEffect, useState } from 'react';
import { useNavigate } from 'react-router-dom';
import { fetchFincaDetalle } from '../services/api';

interface AnimalDrawerProps {
  animal: any | null;
  onClose: () => void;
}

/**
 * Ficha Bovina 360°: Panel lateral deslizante con detalle completo de un animal.
 * Muestra historial de salud, biometría zootécnica, KPIs individuales y acceso rápido a la finca.
 */
const AnimalDrawer = ({ animal, onClose }: AnimalDrawerProps) => {
  const navigate = useNavigate();
  const [historial, setHistorial] = useState<any[]>([]);
  const [loadingHistorial, setLoadingHistorial] = useState(false);
  const [alertSemaforo, setAlertSemaforo] = useState<'verde' | 'amarillo' | 'rojo'>('verde');
  const [activeTab, setActiveTab] = useState<'resumen' | 'salud' | 'nutricion'>('resumen');

  // Cargar historial médico del animal a través del detalle de su finca
  useEffect(() => {
    if (!animal) { setHistorial([]); return; }

    const calcSemaforo = () => {
      if (animal.estado === 'Enferma') { setAlertSemaforo('rojo'); return; }
      if (animal.estado === 'En Tratamiento') { setAlertSemaforo('amarillo'); return; }
      setAlertSemaforo('verde');
    };
    calcSemaforo();

    const load = async () => {
      setLoadingHistorial(true);
      try {
        const fincaData = await fetchFincaDetalle(animal.fincaId);
        const registros: any[] = fincaData?.ultimosSalud ?? [];
        // Filtrar registros que correspondan al animal actual
        const propios = registros.filter(
          (r: any) => r.animalIdentificacion === animal.identificacion
        );
        setHistorial(propios);
      } catch (e) {
        setHistorial([]);
      } finally {
        setLoadingHistorial(false);
      }
    };
    load();
  }, [animal]);

  if (!animal) return null;

  const edad = animal.edadMeses >= 12
    ? `${Math.floor(animal.edadMeses / 12)} año${Math.floor(animal.edadMeses / 12) !== 1 ? 's' : ''} ${animal.edadMeses % 12}m`
    : `${animal.edadMeses} meses`;

  const categoriaEdad = animal.edadMeses >= 24 ? 'Adulto' : animal.edadMeses >= 12 ? 'Joven' : 'Cría';
  const ugm = animal.edadMeses >= 24
    ? (animal.sexo === 'Macho' ? 1.2 : 1.0)
    : animal.edadMeses >= 12 ? 0.7 : 0.4;

  const semaforoColor = {
    verde: 'bg-emerald-400 text-white',
    amarillo: 'bg-amber-400 text-white',
    rojo: 'bg-rose-500 text-white',
  }[alertSemaforo];

  const semaforoLabel = {
    verde: 'Estado Óptimo',
    amarillo: 'En Tratamiento (Cuidado)',
    rojo: 'Alerta Clínica Activa',
  }[alertSemaforo];

  // Estimación de requerimientos de Materia Seca (3% de peso vivo base 450kg x UGM)
  const pesoEstimado = animal.ultimoPesoKg || (ugm * 450);
  const requerimientoMS = (pesoEstimado * 0.03).toFixed(1);

  return (
    <>
      {/* Overlay */}
      <div
        className="fixed inset-0 bg-black/40 backdrop-blur-[2px] z-40 animate-fade-in"
        onClick={onClose}
      />

      {/* Panel Lateral */}
      <div className="fixed right-0 top-0 h-full w-full max-w-md bg-white shadow-2xl z-50 flex flex-col animate-slide-in-right overflow-hidden">

        {/* ── Header de la Ficha ───────────────────────────────── */}
        <div className="bg-gradient-to-r from-[#012d1d] via-[#083b27] to-[#0b4d34] px-5 pt-5 pb-4 shrink-0 text-white">
          <div className="flex items-start justify-between mb-3">
            <div>
              <div className="flex items-center gap-2 mb-1">
                <span className="px-2 py-0.5 rounded-md bg-emerald-500/30 text-emerald-300 text-[10px] font-extrabold uppercase tracking-widest border border-emerald-400/20">
                  Ficha Bovina 360°
                </span>
                {animal.sexo === 'Hembra' ? (
                  <span className="inline-flex items-center gap-0.5 text-pink-300 font-bold text-xs">
                    <span className="material-symbols-outlined text-[13px]">female</span> Hembra
                  </span>
                ) : (
                  <span className="inline-flex items-center gap-0.5 text-blue-300 font-bold text-xs">
                    <span className="material-symbols-outlined text-[13px]">male</span> Macho
                  </span>
                )}
              </div>
              <h2 className="text-white text-2xl font-black font-mono tracking-wider" style={{ fontFamily: 'Outfit, monospace' }}>
                {animal.identificacion}
              </h2>
              <p className="text-emerald-100/80 text-xs mt-0.5">{animal.raza} · Finca {animal.finca}</p>
            </div>
            <button
              onClick={onClose}
              className="p-1.5 rounded-xl text-white/60 hover:text-white hover:bg-white/10 transition-colors"
            >
              <span className="material-symbols-outlined text-[22px]">close</span>
            </button>
          </div>

          {/* Semáforo de estado y UGM */}
          <div className="flex items-center justify-between gap-2 pt-1 border-t border-white/10">
            <div className={`inline-flex items-center gap-1.5 px-3 py-1 rounded-full text-xs font-bold ${semaforoColor}`}>
              <span className="material-symbols-outlined text-xs">
                {alertSemaforo === 'verde' ? 'check_circle' : (alertSemaforo === 'amarillo' ? 'warning' : 'cancel')}
              </span>
              {semaforoLabel}
            </div>
            <div className="text-right">
              <span className="text-[11px] font-mono font-black text-emerald-300 bg-emerald-950/60 px-2.5 py-1 rounded-lg border border-emerald-500/30">
                {ugm.toFixed(1)} UGM
              </span>
            </div>
          </div>
        </div>

        {/* ── Pestañas de Navegación Rápida ───────────────────── */}
        <div className="flex border-b border-slate-200 bg-slate-50 px-3 shrink-0">
          <button
            onClick={() => setActiveTab('resumen')}
            className={`flex items-center gap-1.5 py-2.5 px-3 text-xs font-bold border-b-2 transition-all ${
              activeTab === 'resumen' ? 'border-emerald-600 text-emerald-800' : 'border-transparent text-slate-500 hover:text-slate-800'
            }`}
          >
            <span className="material-symbols-outlined text-[16px]">info</span>
            Biometría
          </button>
          <button
            onClick={() => setActiveTab('salud')}
            className={`flex items-center gap-1.5 py-2.5 px-3 text-xs font-bold border-b-2 transition-all ${
              activeTab === 'salud' ? 'border-rose-600 text-rose-800' : 'border-transparent text-slate-500 hover:text-slate-800'
            }`}
          >
            <span className="material-symbols-outlined text-[16px]">medical_services</span>
            Historial Salud ({historial.length})
          </button>
          <button
            onClick={() => setActiveTab('nutricion')}
            className={`flex items-center gap-1.5 py-2.5 px-3 text-xs font-bold border-b-2 transition-all ${
              activeTab === 'nutricion' ? 'border-amber-600 text-amber-800' : 'border-transparent text-slate-500 hover:text-slate-800'
            }`}
          >
            <span className="material-symbols-outlined text-[16px]">grass</span>
            Alimentación
          </button>
        </div>

        {/* ── Contenido scrollable ────────────────────────────── */}
        <div className="flex-1 overflow-y-auto custom-scrollbar p-5 space-y-4">

          {activeTab === 'resumen' && (
            <>
              {/* Tarjetas KPI del animal */}
              <div className="grid grid-cols-3 gap-2 text-center">
                <div className="bg-slate-50 p-3 rounded-2xl border border-slate-100">
                  <span className="material-symbols-outlined text-slate-500 text-[18px]">calendar_today</span>
                  <p className="text-sm font-black text-slate-800 mt-1">{edad}</p>
                  <p className="text-[10px] font-bold text-slate-400 uppercase">Edad</p>
                </div>
                <div className="bg-teal-50 p-3 rounded-2xl border border-teal-100">
                  <span className="material-symbols-outlined text-teal-600 text-[18px]">category</span>
                  <p className="text-sm font-black text-teal-800 mt-1">{categoriaEdad}</p>
                  <p className="text-[10px] font-bold text-teal-500 uppercase">Categoría</p>
                </div>
                <div className="bg-emerald-50 p-3 rounded-2xl border border-emerald-100">
                  <span className="material-symbols-outlined text-emerald-600 text-[18px]">fitness_center</span>
                  <p className="text-sm font-black text-emerald-800 mt-1">{animal.ultimoPesoKg ? `${animal.ultimoPesoKg} kg` : 'Sin pesar'}</p>
                  <p className="text-[10px] font-bold text-emerald-500 uppercase">Peso</p>
                </div>
              </div>

              {/* Finca & Ganadero */}
              <div className="p-4 rounded-2xl bg-slate-50 border border-slate-200">
                <p className="text-[10px] font-bold text-slate-400 uppercase tracking-widest mb-2">Ubicación y Propietario</p>
                <div className="flex items-center justify-between">
                  <div className="flex items-center gap-3">
                    <div className="w-10 h-10 rounded-xl bg-emerald-100 flex items-center justify-center text-emerald-700 font-bold">
                      <span className="material-symbols-outlined text-[22px]">domain</span>
                    </div>
                    <div>
                      <p className="font-bold text-slate-900 text-sm">{animal.finca}</p>
                      <p className="text-xs text-slate-500">{animal.ganadero}</p>
                    </div>
                  </div>
                  <button
                    onClick={() => { navigate(`/farms/${animal.fincaId}`); onClose(); }}
                    className="p-2 rounded-xl bg-white border border-slate-200 text-emerald-700 hover:bg-emerald-50 text-xs font-bold flex items-center gap-1 shadow-xs"
                  >
                    <span>Ver</span>
                    <span className="material-symbols-outlined text-[16px]">arrow_forward</span>
                  </button>
                </div>
              </div>

              {/* Parámetros Zootécnicos */}
              <div className="p-4 rounded-2xl bg-white border border-slate-200 shadow-xs space-y-2.5 text-xs">
                <p className="text-[10px] font-bold text-slate-400 uppercase tracking-widest mb-1">Especificaciones Técnicas</p>
                <div className="flex justify-between py-1 border-b border-slate-100">
                  <span className="text-slate-500">Fecha de Nacimiento:</span>
                  <span className="font-bold text-slate-800">{new Date(animal.fechaNacimiento).toLocaleDateString('es-NI', { dateStyle: 'long' })}</span>
                </div>
                <div className="flex justify-between py-1 border-b border-slate-100">
                  <span className="text-slate-500">Raza Registrada:</span>
                  <span className="font-bold text-slate-800">{animal.raza}</span>
                </div>
                <div className="flex justify-between py-1 border-b border-slate-100">
                  <span className="text-slate-500">Sexo / Aptitud:</span>
                  <span className="font-bold text-slate-800">{animal.sexo} · {animal.sexo === 'Hembra' ? 'Leche / Cría' : 'Reproductor / Ceba'}</span>
                </div>
                <div className="flex justify-between py-1">
                  <span className="text-slate-500">Factor UGM FAO:</span>
                  <span className="font-mono font-bold text-emerald-700">{ugm.toFixed(1)} Unidades</span>
                </div>
              </div>

              {/* Botón rápido a Plan Reproductivo */}
              {animal.sexo === 'Hembra' && (
                <button
                  onClick={() => { navigate('/reproduction'); onClose(); }}
                  className="w-full py-2.5 px-4 rounded-xl bg-violet-50 border border-violet-200 text-violet-700 hover:bg-violet-100 font-bold text-xs flex items-center justify-center gap-2 transition-all shadow-xs"
                >
                  <span className="material-symbols-outlined text-[18px]">event_upcoming</span>
                  <span>Ver Estado en Plan Reproductivo</span>
                </button>
              )}
            </>
          )}

          {activeTab === 'salud' && (
            <div className="space-y-3">
              <p className="text-[10px] font-bold text-slate-400 uppercase tracking-widest">Historial Sanitario del Bovino</p>

              {loadingHistorial ? (
                <div className="space-y-2">
                  {[1, 2, 3].map(i => <div key={i} className="skeleton h-16 rounded-xl"></div>)}
                </div>
              ) : historial.length === 0 ? (
                <div className="flex flex-col items-center justify-center py-10 gap-2 bg-slate-50 rounded-2xl border border-slate-200">
                  <span className="material-symbols-outlined text-emerald-400 text-5xl">health_and_safety</span>
                  <p className="text-slate-600 text-sm font-bold">Animal Clínicamente Sano</p>
                  <p className="text-slate-400 text-xs text-center px-4">No registra episodios infecciosos ni tratamientos activos recientes.</p>
                </div>
              ) : (
                historial.map((rs: any, i: number) => (
                  <div key={i} className="p-3.5 rounded-2xl bg-rose-50/70 border border-rose-200 text-xs space-y-2">
                    <div className="flex items-center justify-between">
                      <span className="font-extrabold text-rose-900 bg-rose-200/70 px-2.5 py-0.5 rounded-full">
                        {rs.enfermedad}
                      </span>
                      <span className="text-slate-500 font-mono text-[11px]">
                        {new Date(rs.fechaDeteccion).toLocaleDateString('es-NI')}
                      </span>
                    </div>

                    {rs.medicamentos?.length > 0 && (
                      <p className="text-slate-700">
                        <span className="font-bold text-slate-900">Medicamentos: </span>
                        {rs.medicamentos.join(', ')}
                      </p>
                    )}

                    {rs.observaciones && (
                      <p className="text-slate-500 italic bg-white/70 p-2 rounded-lg border border-rose-100">
                        "{rs.observaciones}"
                      </p>
                    )}
                  </div>
                ))
              )}
            </div>
          )}

          {activeTab === 'nutricion' && (
            <div className="space-y-3">
              <p className="text-[10px] font-bold text-slate-400 uppercase tracking-widest">Requerimientos Nutricionales Estimados</p>
              
              <div className="p-4 rounded-2xl bg-emerald-50 border border-emerald-200 text-xs space-y-3">
                <div className="flex items-center gap-2 text-emerald-900 font-bold text-sm">
                  <span className="material-symbols-outlined text-emerald-700">grass</span>
                  <span>Consumo Diario de Materia Seca (MS)</span>
                </div>
                <p className="text-slate-600">
                  Basado en la regla zootécnica tropical del 3% del peso vivo para ganado de doble propósito:
                </p>
                <div className="p-3 bg-white rounded-xl border border-emerald-100 flex items-center justify-between">
                  <span className="font-bold text-slate-700">Materia Seca Diaria:</span>
                  <span className="text-base font-black text-emerald-800 font-mono">{requerimientoMS} kg MS/día</span>
                </div>
                <div className="p-3 bg-white rounded-xl border border-emerald-100 flex items-center justify-between">
                  <span className="font-bold text-slate-700">Pasto Verde Equivalente (20% MS):</span>
                  <span className="text-base font-black text-teal-800 font-mono">{(parseFloat(requerimientoMS) * 5).toFixed(1)} kg/día</span>
                </div>
              </div>
            </div>
          )}

        </div>

        {/* ── Footer de Acciones ──────────────────────────────── */}
        <div className="px-5 py-4 border-t border-slate-100 bg-slate-50 shrink-0 flex gap-2">
          <button
            onClick={() => { navigate(`/farms/${animal.fincaId}`); onClose(); }}
            className="flex-1 flex items-center justify-center gap-2 py-2.5 rounded-xl bg-emerald-600 hover:bg-emerald-700 text-white text-xs font-bold transition-all shadow-sm"
          >
            <span className="material-symbols-outlined text-[18px]">domain</span>
            Ver Finca
          </button>
          <button
            onClick={onClose}
            className="px-4 py-2.5 rounded-xl bg-white border border-slate-200 text-slate-600 hover:bg-slate-100 text-xs font-bold transition-all"
          >
            Cerrar
          </button>
        </div>
      </div>
    </>
  );
};

export default AnimalDrawer;
