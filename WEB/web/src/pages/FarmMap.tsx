import { useEffect, useState, useCallback, useRef } from 'react';
import { fetchMapaFincas, fetchFincaDetalle, getCachedData } from '../services/api';
import { useNavigate } from 'react-router-dom';

// Coordenadas centro de Chinandega, Nicaragua
const CHINANDEGA_CENTER = { lat: 12.63, lng: -87.13 };

// Generador de color para marcadores SVG con diseño semántico
const markerSvg = (alert: boolean) => encodeURIComponent(`
<svg xmlns="http://www.w3.org/2000/svg" width="32" height="40" viewBox="0 0 32 40">
  <path d="M16 0C7.163 0 0 7.163 0 16c0 12 16 24 16 24S32 28 32 16C32 7.163 24.837 0 16 0z" 
    fill="${alert ? '#e11d48' : '#059669'}"/>
  <circle cx="16" cy="16" r="7" fill="white" opacity="0.95"/>
  <circle cx="16" cy="16" r="4" fill="${alert ? '#e11d48' : '#059669'}"/>
</svg>`);

const FarmMap = () => {
  // Carga inicial inmediata desde caché
  const cachedFincas = getCachedData<any[]>('/dashboard/mapa-fincas') || [];

  const [fincas, setFincas] = useState<any[]>(cachedFincas);
  const [loading, setLoading] = useState(cachedFincas.length === 0);
  const [selectedFinca, setSelectedFinca] = useState<any | null>(null);
  const [detalle, setDetalle] = useState<any | null>(null);
  const [searchTerm, setSearchTerm] = useState('');
  const [showPolygons, setShowPolygons] = useState(true);
  const [selectedMuniName, setSelectedMuniName] = useState<string | null>(null);
  
  const mapRef = useRef<any>(null);
  const geojsonLayerRef = useRef<any>(null);
  const markersLayerRef = useRef<any>(null);
  const navigate = useNavigate();

  // 1. Inicialización Inmediata del Mapa Leaflet
  useEffect(() => {
    const L = (window as any).L;
    if (!L) return;

    // Destruir instancia previa si existía
    if (mapRef.current) {
      mapRef.current.remove();
      mapRef.current = null;
    }

    const container = document.getElementById('farm-map');
    if (!container) return;

    const map = L.map('farm-map', {
      center: [CHINANDEGA_CENTER.lat, CHINANDEGA_CENTER.lng],
      zoom: 9,
      zoomControl: true,
    });
    mapRef.current = map;

    // Capa Base OpenStreetMap
    L.tileLayer('https://{s}.tile.openstreetmap.org/{z}/{x}/{y}.png', {
      attribution: '© OpenStreetMap | SIG Chinandega',
      maxZoom: 18,
    }).addTo(map);

    // Capa para marcadores
    markersLayerRef.current = L.layerGroup().addTo(map);

    // Cargar capa GeoJSON de Chinandega (47 KB) de forma inmediata
    fetch('/chinandega_admin.geojson')
      .then((res) => res.json())
      .then((geoData) => {
        if (!mapRef.current) return;

        const geoLayer = L.geoJSON(geoData, {
          style: (feature: any) => {
            const isDept = feature?.properties?.admin_level === 4;
            return {
              color: isDept ? '#064e3b' : '#059669',
              weight: isDept ? 2.5 : 1.5,
              opacity: 0.85,
              fillColor: isDept ? '#10b981' : '#34d399',
              fillOpacity: isDept ? 0.04 : 0.12,
              dashArray: isDept ? '4, 4' : undefined,
            };
          },
          onEachFeature: (feature: any, layer: any) => {
            const p = feature.properties;
            const popupContent = `
              <div style="font-family: sans-serif; font-size: 12px; line-height: 1.4;">
                <b style="color: #064e3b; font-size: 14px;">📍 ${p.name}</b><br/>
                <span style="color: #64748b;">${p.tipo_entidad} (${p.admin_level === 4 ? 'Nivel Departamental' : 'Nivel Municipal'})</span><br/>
                <small style="color: #059669; font-weight: bold;">Clic para filtrar fincas</small>
              </div>
            `;
            layer.bindTooltip(`📍 ${p.name} (${p.tipo_entidad})`, { sticky: true });
            layer.bindPopup(popupContent);

            layer.on({
              mouseover: (e: any) => {
                const l = e.target;
                l.setStyle({
                  weight: 3,
                  color: '#047857',
                  fillOpacity: 0.3,
                  fillColor: '#059669',
                });
                l.bringToFront();
              },
              mouseout: (e: any) => {
                geoLayer.resetStyle(e.target);
              },
              click: (e: any) => {
                const l = e.target;
                map.fitBounds(l.getBounds(), { padding: [30, 30] });
                if (p.admin_level === 6) {
                  setSelectedMuniName(p.name);
                  setSearchTerm(p.name);
                }
              },
            });
          },
        });

        geojsonLayerRef.current = geoLayer;
        geoLayer.addTo(map);
        map.fitBounds(geoLayer.getBounds(), { padding: [20, 20] });
      })
      .catch((err) => console.warn('Error cargando GeoJSON', err));

    // Forzar cálculo de dimensiones de Leaflet para evitar áreas grises
    setTimeout(() => {
      if (mapRef.current) mapRef.current.invalidateSize();
    }, 150);

    return () => {
      if (mapRef.current) {
        mapRef.current.remove();
        mapRef.current = null;
      }
    };
  }, []);

  // 2. Actualizar Marcadores en el Mapa cuando cambian las fincas
  const renderMarkers = useCallback((fincasData: any[]) => {
    const L = (window as any).L;
    if (!L || !markersLayerRef.current || !mapRef.current) return;

    markersLayerRef.current.clearLayers();

    fincasData.forEach((f) => {
      if (!f.latitud || !f.longitud) return;
      const icon = L.divIcon({
        html: `<img src="data:image/svg+xml,${markerSvg(f.tieneAlertasSanitarias)}" style="width:32px;height:40px;filter:drop-shadow(0 2px 4px rgba(0,0,0,0.25))"/>`,
        iconSize: [32, 40],
        iconAnchor: [16, 40],
        className: '',
      });
      const marker = L.marker([f.latitud, f.longitud], { icon });
      marker.bindTooltip(`<b>${f.nombre}</b><br/>${f.municipio || ''}`, { direction: 'top' });
      marker.on('click', () => handleSelectFinca(f));
      markersLayerRef.current.addLayer(marker);
    });
  }, []);

  useEffect(() => {
    if (fincas.length > 0) {
      renderMarkers(fincas);
    }
  }, [fincas, renderMarkers]);

  // 3. Cargar datos frescos en segundo plano (SWR)
  useEffect(() => {
    let isMounted = true;
    const loadFresh = async () => {
      try {
        const data = await fetchMapaFincas();
        if (isMounted && data) {
          setFincas(data);
          renderMarkers(data);
        }
      } catch (e) {
        console.error('Error al sincronizar fincas en mapa', e);
      } finally {
        if (isMounted) setLoading(false);
      }
    };
    loadFresh();
    return () => {
      isMounted = false;
    };
  }, [renderMarkers]);

  const handleSelectFinca = useCallback(async (finca: any) => {
    setSelectedFinca(finca);
    setDetalle(null);
    try {
      const d = await fetchFincaDetalle(finca.id);
      setDetalle(d);
    } catch (e) {
      console.error(e);
    }
  }, []);

  const togglePolygons = () => {
    const map = mapRef.current;
    if (!map || !geojsonLayerRef.current) return;
    if (showPolygons) {
      map.removeLayer(geojsonLayerRef.current);
      setShowPolygons(false);
    } else {
      geojsonLayerRef.current.addTo(map);
      setShowPolygons(true);
    }
  };

  const filtered = fincas.filter(
    (f) =>
      f.nombre?.toLowerCase().includes(searchTerm.toLowerCase()) ||
      f.ganaderoNombre?.toLowerCase().includes(searchTerm.toLowerCase()) ||
      f.municipio?.toLowerCase().includes(searchTerm.toLowerCase())
  );

  return (
    <div className="flex flex-col gap-5 animate-fade-in pb-10">

      {/* ── Header Verde y Blanco con Controles GIS ──────────────────────── */}
      <div className="flex flex-col md:flex-row md:items-center justify-between gap-4 bg-white p-6 rounded-3xl shadow-sm border border-emerald-100">
        <div>
          <div className="inline-flex items-center gap-2 px-3 py-1 rounded-full bg-emerald-100 text-emerald-800 text-xs font-bold mb-1.5">
            <span className="material-symbols-outlined text-[16px]">public</span>
            Capa SIG PostGIS: Departamento y 13 Municipios de Chinandega
          </div>
          <h2 className="text-2xl font-black text-slate-900 flex items-center gap-2" style={{ fontFamily: 'Outfit, sans-serif' }}>
            Mapa Catastral & Trazabilidad Territorial
          </h2>
          <p className="text-slate-500 text-xs mt-0.5">
            {loading ? 'Sincronizando fincas...' : `${fincas.filter((f) => f.latitud && f.longitud).length} de ${fincas.length} fincas georreferenciadas con GPS`}
          </p>
        </div>

        <div className="flex items-center gap-3 flex-wrap">
          {/* Botón Toggle Capa Polígonos */}
          <button
            onClick={togglePolygons}
            className={`px-3.5 py-2 rounded-2xl text-xs font-black transition-all flex items-center gap-1.5 border ${
              showPolygons
                ? 'bg-emerald-600 text-white border-emerald-700 shadow-md shadow-emerald-600/20'
                : 'bg-slate-100 text-slate-600 border-slate-200 hover:bg-slate-200'
            }`}
          >
            <span className="material-symbols-outlined text-[18px]">polyline</span>
            {showPolygons ? 'Polígonos Activos ✓' : 'Mostrar Municipios'}
          </button>

          {/* Semáforo Informativo */}
          <div className="flex items-center gap-2.5 text-xs font-bold bg-slate-50 px-3 py-2 rounded-2xl border border-slate-200">
            <span className="flex items-center gap-1.5 text-emerald-700">
              <span className="w-2.5 h-2.5 rounded-full bg-emerald-600"></span> Óptimo
            </span>
            <span className="flex items-center gap-1.5 text-rose-700">
              <span className="w-2.5 h-2.5 rounded-full bg-rose-600 animate-pulse"></span> Retiro Sanitario
            </span>
          </div>

          {/* Input de Búsqueda */}
          <div className="relative w-64">
            <span className="material-symbols-outlined absolute left-3 top-1/2 -translate-y-1/2 text-slate-400 text-lg">search</span>
            <input
              type="text"
              placeholder="Buscar finca o municipio..."
              value={searchTerm}
              onChange={(e) => {
                setSearchTerm(e.target.value);
                setSelectedMuniName(null);
              }}
              className="w-full pl-9 pr-4 py-2 bg-slate-50 border border-slate-200 rounded-2xl text-xs focus:outline-none focus:ring-2 focus:ring-emerald-500/20 focus:border-emerald-500 font-bold"
            />
            {searchTerm && (
              <button
                onClick={() => {
                  setSearchTerm('');
                  setSelectedMuniName(null);
                }}
                className="absolute right-2.5 top-1/2 -translate-y-1/2 text-slate-400 hover:text-slate-600 text-xs"
              >
                ✕
              </button>
            )}
          </div>
        </div>
      </div>

      {/* ── Layout Principal: Lista Lateral + Visor Leaflet ────────────────── */}
      <div className="grid grid-cols-1 lg:grid-cols-3 gap-5">

        {/* Lista Lateral de Fincas */}
        <div className="bg-white rounded-3xl shadow-sm border border-emerald-100 overflow-hidden flex flex-col" style={{ maxHeight: '72vh' }}>
          <div className="px-5 py-3.5 border-b border-emerald-100 bg-emerald-50/50 flex items-center justify-between">
            <div className="flex items-center gap-2">
              <span className="material-symbols-outlined text-emerald-700 text-sm">home_work</span>
              <span className="text-xs font-black text-slate-800 uppercase tracking-wider">
                {selectedMuniName ? `Fincas en ${selectedMuniName}` : 'Padrón de Fincas'}
              </span>
            </div>
            <span className="text-xs font-black text-emerald-800 bg-emerald-100 px-2.5 py-0.5 rounded-full">
              {filtered.length}
            </span>
          </div>

          <div className="overflow-y-auto custom-scrollbar flex-1 divide-y divide-slate-100">
            {filtered.length === 0 && loading ? (
              <div className="p-4 space-y-3">
                {[1, 2, 3, 4, 5].map((i) => (
                  <div key={i} className="h-14 bg-slate-100 rounded-2xl animate-pulse"></div>
                ))}
              </div>
            ) : filtered.length === 0 ? (
              <div className="p-10 text-center text-slate-400 italic text-xs">
                No se encontraron fincas en este criterio de búsqueda.
              </div>
            ) : (
              filtered.map((f) => (
                <button
                  key={f.id}
                  onClick={() => handleSelectFinca(f)}
                  className={`w-full text-left px-4 py-3.5 hover:bg-emerald-50/60 transition-colors flex items-center gap-3 group ${
                    selectedFinca?.id === f.id ? 'bg-emerald-50 border-l-4 border-l-emerald-600' : ''
                  }`}
                >
                  <div
                    className={`w-10 h-10 rounded-2xl flex items-center justify-center shrink-0 font-bold ${
                      f.tieneAlertasSanitarias
                        ? 'bg-rose-100 text-rose-700 shadow-sm shadow-rose-600/20'
                        : 'bg-emerald-100 text-emerald-800'
                    }`}
                  >
                    <span className="material-symbols-outlined text-lg" style={{ fontVariationSettings: "'FILL' 1" }}>
                      {f.tieneAlertasSanitarias ? 'emergency_home' : 'domain'}
                    </span>
                  </div>
                  <div className="overflow-hidden flex-1">
                    <p className="font-extrabold text-slate-900 text-xs truncate group-hover:text-emerald-800 transition-colors">
                      {f.nombre}
                    </p>
                    <p className="text-[11px] text-slate-500 truncate">
                      {f.ganaderoNombre} · <strong className="text-slate-700">{f.municipio || 'Chinandega'}</strong>
                    </p>
                  </div>
                  <div className="text-right shrink-0">
                    <p className="text-xs font-black text-slate-800 font-mono">{f.totalGanado}</p>
                    <p className="text-[10px] text-slate-400">cab</p>
                  </div>
                </button>
              ))
            )}
          </div>
        </div>

        {/* Visor de Mapa Leaflet */}
        <div
          className="lg:col-span-2 bg-white rounded-3xl shadow-sm border border-emerald-100 overflow-hidden flex flex-col relative"
          style={{ minHeight: '580px', height: '100%' }}
        >
          <div id="farm-map" className="w-full h-full min-h-[580px] z-0"></div>

          {/* Drawer / Tarjeta de Detalle Rápido de Finca Seleccionada */}
          {selectedFinca && (
            <div className="absolute bottom-4 left-4 right-4 bg-white/95 backdrop-blur-md p-5 rounded-3xl shadow-2xl border border-emerald-200 z-10 animate-fade-in max-w-xl">
              <div className="flex items-start justify-between gap-3">
                <div className="flex items-center gap-3">
                  <div
                    className={`w-11 h-11 rounded-2xl flex items-center justify-center font-bold ${
                      selectedFinca.tieneAlertasSanitarias
                        ? 'bg-rose-600 text-white shadow-lg shadow-rose-600/30'
                        : 'bg-emerald-600 text-white shadow-lg shadow-emerald-600/30'
                    }`}
                  >
                    <span className="material-symbols-outlined text-2xl">home_work</span>
                  </div>
                  <div>
                    <h3 className="font-black text-slate-900 text-base" style={{ fontFamily: 'Outfit, sans-serif' }}>
                      {selectedFinca.nombre}
                    </h3>
                    <p className="text-xs text-slate-500">
                      Productor: <strong>{selectedFinca.ganaderoNombre}</strong> · 📍 {selectedFinca.municipio || 'Chinandega'}
                    </p>
                  </div>
                </div>

                <button
                  onClick={() => setSelectedFinca(null)}
                  className="w-7 h-7 rounded-full bg-slate-100 text-slate-400 hover:text-slate-700 flex items-center justify-center"
                >
                  ✕
                </button>
              </div>

              {/* Métricas Rápidas */}
              <div className="grid grid-cols-4 gap-2 mt-4 text-center font-mono">
                <div className="bg-emerald-50 p-2 rounded-2xl border border-emerald-100">
                  <span className="text-[10px] text-emerald-800 font-bold block uppercase">Censo</span>
                  <span className="text-sm font-black text-emerald-950">{detalle?.totalAnimales ?? selectedFinca.totalGanado} cab</span>
                </div>
                <div className="bg-teal-50 p-2 rounded-2xl border border-teal-100">
                  <span className="text-[10px] text-teal-800 font-bold block uppercase">Carga</span>
                  <span className="text-sm font-black text-teal-950">{detalle?.totalUGM ?? selectedFinca.totalUGM} UGM</span>
                </div>
                <div className="bg-blue-50 p-2 rounded-2xl border border-blue-100">
                  <span className="text-[10px] text-blue-800 font-bold block uppercase">Leche Hoy</span>
                  <span className="text-sm font-black text-blue-950">{detalle?.produccionHoyLitros ?? 0} L</span>
                </div>
                <div
                  className={`p-2 rounded-2xl border ${
                    selectedFinca.tieneAlertasSanitarias ? 'bg-rose-50 border-rose-200' : 'bg-slate-50 border-slate-200'
                  }`}
                >
                  <span
                    className={`text-[10px] font-bold block uppercase ${
                      selectedFinca.tieneAlertasSanitarias ? 'text-rose-800' : 'text-slate-600'
                    }`}
                  >
                    Sanidad
                  </span>
                  <span
                    className={`text-xs font-black inline-flex items-center gap-1 ${
                      selectedFinca.tieneAlertasSanitarias ? 'text-rose-700' : 'text-emerald-700'
                    }`}
                  >
                    <span className="material-symbols-outlined text-[13px]">
                      {selectedFinca.tieneAlertasSanitarias ? 'warning' : 'check_circle'}
                    </span>
                    {selectedFinca.tieneAlertasSanitarias ? 'Retiro' : 'Sano'}
                  </span>
                </div>
              </div>

              {/* Botón Ir a la Ficha Completa */}
              <div className="mt-4 flex justify-end gap-2">
                <button
                  onClick={() => navigate(`/farms/${selectedFinca.id}`)}
                  className="px-5 py-2.5 bg-emerald-600 hover:bg-emerald-700 text-white text-xs font-extrabold rounded-xl transition-all shadow-md shadow-emerald-600/20 inline-flex items-center gap-1.5"
                >
                  <span>Ver Ficha Zootécnica Completa</span>
                  <span className="material-symbols-outlined text-[16px]">arrow_forward</span>
                </button>
              </div>
            </div>
          )}
        </div>
      </div>
    </div>
  );
};

export default FarmMap;
