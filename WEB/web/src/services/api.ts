const API_BASE_URL = import.meta.env.VITE_API_URL || (import.meta.env.PROD ? 'https://tesis-api-t5zw.onrender.com/api' : '/api');

export const getCachedData = <T>(endpoint: string): T | null => {
    try {
        const cached = localStorage.getItem(`agro_cache_${endpoint}`);
        return cached ? JSON.parse(cached) : null;
    } catch (_) {
        return null;
    }
};

/** Elimina toda la caché offline (datos potencialmente personales) del navegador. */
export const clearCachedData = () => {
    try {
        Object.keys(localStorage)
            .filter(k => k.startsWith('agro_cache_'))
            .forEach(k => localStorage.removeItem(k));
    } catch (_) { /* almacenamiento no disponible */ }
};

// Helper para adjuntar el token automáticamente a todas las peticiones con timeout y SWR Cache
const fetchWithAuth = async (endpoint: string, options: RequestInit = {}) => {
    const token = localStorage.getItem('agro_token');
    const headers = new Headers(options.headers || {});
    if (token) headers.set('Authorization', `Bearer ${token}`);

    const isGet = !options.method || options.method.toUpperCase() === 'GET';

    // Timeout de 15 segundos para evitar cuelgues por cold-start de Render
    const controller = new AbortController();
    const timeoutId = setTimeout(() => controller.abort(), 15000);

    try {
        const response = await fetch(`${API_BASE_URL}${endpoint}`, {
            ...options,
            headers,
            signal: options.signal || controller.signal,
        });
        clearTimeout(timeoutId);

        if (response.status === 401) {
            localStorage.removeItem('agro_token');
            localStorage.removeItem('agro_userid');
            localStorage.removeItem('agro_nombre');
            localStorage.removeItem('agro_rol');
            clearCachedData();
            window.location.href = '/login';
            throw new Error('Sesión expirada');
        }

        if (!response.ok) {
            let errorMessage = 'Error en la petición';
            try {
                const errorData = await response.json();
                errorMessage = errorData.error || errorMessage;
            } catch (_) { /* no JSON */ }
            throw new Error(errorMessage);
        }

        const data = await response.json();
        if (isGet) {
            try {
                localStorage.setItem(`agro_cache_${endpoint}`, JSON.stringify(data));
            } catch (_) {}
        }
        return data;
    } catch (err: any) {
        clearTimeout(timeoutId);
        // Si falló por timeout o red y es GET, intentar resolver con la caché local
        if (isGet) {
            const cached = getCachedData(endpoint);
            if (cached) {
                console.warn(`[Offline Cache] Usando datos cacheados para ${endpoint}`);
                return cached;
            }
        }
        throw err;
    }
};

// ── Autenticación ────────────────────────────────────────────────────────────
export const loginApi = async (email: string, clave: string) => {
    const response = await fetch(`${API_BASE_URL}/web-auth/login`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ email, clave })
    });
    if (!response.ok) {
        let msg = 'Credenciales incorrectas';
        try { msg = (await response.json()).error || msg; } catch (_) {}
        throw new Error(msg);
    }
    return response.json();
};

export const registerWebUserApi = async (email: string, nombre: string, clave: string, rol?: number, cargo?: string) => {
    const token = localStorage.getItem('agro_token');
    const response = await fetch(`${API_BASE_URL}/web-auth/register`, {
        method: 'POST',
        headers: {
            'Content-Type': 'application/json',
            ...(token ? { 'Authorization': `Bearer ${token}` } : {})
        },
        body: JSON.stringify({ email, nombre, clave, rol, cargo })
    });
    if (!response.ok) {
        let msg = 'Error al registrar usuario';
        try { msg = (await response.json()).error || msg; } catch (_) {}
        throw new Error(msg);
    }
    return response.json();
};

// ── Dashboard ─────────────────────────────────────────────────────────────────
export const fetchKpis = async () =>
    fetchWithAuth('/dashboard/kpis');

export const fetchProduccionTendencia = async () =>
    fetchWithAuth('/dashboard/produccion-tendencia');

export const fetchMapaFincas = async () =>
    fetchWithAuth('/dashboard/mapa-fincas');

// ── Módulo: Detalle de Finca ──────────────────────────────────────────────────
export const fetchFincaDetalle = async (id: string) =>
    fetchWithAuth(`/dashboard/finca/${id}`);

export const fetchRegistrosReproductivosFinca = async (fincaId: string) =>
    fetchWithAuth(`/reproduccion/finca/${fincaId}`);

// ── Módulo: Animales Global ────────────────────────────────────────────────────
export const fetchAnimalesGlobal = async () =>
    fetchWithAuth('/dashboard/animales');

// ── Módulo: Reportes ──────────────────────────────────────────────────────────
export const fetchReportes = async () =>
    fetchWithAuth('/dashboard/reportes');

// ── Módulo: Alertas/Notificaciones ────────────────────────────────────────────
export const fetchAlertas = async () =>
    fetchWithAuth('/dashboard/alertas');

// ── Módulo: Ganaderos ─────────────────────────────────────────────────────────
export const fetchGanaderos = async () =>
    fetchWithAuth('/web-auth/ganaderos');

// ── Módulo: Auditoría Sync ────────────────────────────────────────────────────
export const fetchAuditoriaSync = async () =>
    fetchWithAuth('/web-auth/auditoria-sync');

// ── Módulo: Usuarios Web (Admin only) ─────────────────────────────────────────
export const fetchUsuariosWeb = async () =>
    fetchWithAuth('/web-auth/usuarios-web');

// Cambiar la propia contraseña (usuario autenticado, requiere clave actual)
export const cambiarClaveApi = async (claveActual: string, claveNueva: string) =>
    fetchWithAuth('/web-auth/cambiar-clave', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ claveActual, claveNueva })
    });

// Resetear la contraseña de cualquier usuario web (solo Administrador)
export const resetClaveApi = async (userId: string, claveNueva: string) =>
    fetchWithAuth(`/web-auth/reset-clave/${userId}`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ claveNueva })
    });

// Resetear la contraseña de un usuario móvil/Ganadero (solo Administrador)
export const resetClaveAppApi = async (userId: string, claveNueva: string) =>
    fetchWithAuth(`/web-auth/reset-clave-app/${userId}`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ claveNueva })
    });

// ── Catálogos ─────────────────────────────────────────────────────────────────
export const fetchEnfermedades = async () =>
    fetchWithAuth('/catalogos/enfermedades');

export const createEnfermedad = async (enfermedad: any) =>
    fetchWithAuth('/catalogos/enfermedades', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify(enfermedad)
    });

export const updateEnfermedad = async (id: string, enfermedad: any) =>
    fetchWithAuth(`/catalogos/enfermedades/${id}`, {
        method: 'PUT',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify(enfermedad)
    });

export const fetchMedicamentos = async () =>
    fetchWithAuth('/catalogos/medicamentos');

export const createMedicamento = async (medicamento: any) =>
    fetchWithAuth('/catalogos/medicamentos', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify(medicamento)
    });

export const updateMedicamento = async (id: string, medicamento: any) =>
    fetchWithAuth(`/catalogos/medicamentos/${id}`, {
        method: 'PUT',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify(medicamento)
    });

export const fetchRazas = async () =>
    fetchWithAuth('/catalogos/razas');

export const updateRaza = async (id: string, raza: any) =>
    fetchWithAuth(`/catalogos/razas/${id}`, {
        method: 'PUT',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify(raza)
    });

// ── Reproducción y Gestación ───────────────────────────────────────────────────
export const fetchPlanificacionReproductivaGlobal = async () =>
    fetchWithAuth('/reproduccion/planificacion-global');

export const fetchReproduccionFinca = async (fincaId: string) =>
    fetchWithAuth(`/reproduccion/finca/${fincaId}`);

export const crearEventoReproductivoApi = async (data: { animalId: string; tipoEvento: string; fechaEvento: string; toroId?: string; observaciones?: string }) =>
    fetchWithAuth('/reproduccion/evento', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify(data)
    });


