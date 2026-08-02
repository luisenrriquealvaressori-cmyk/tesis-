import { useState } from 'react';
import { useNavigate } from 'react-router-dom';
import { useAuth } from '../context/AuthContext';
import { loginApi } from '../services/api';

const Login = () => {
  const [email, setEmail] = useState('');
  const [clave, setClave] = useState('');
  const [showPassword, setShowPassword] = useState(false);
  const [error, setError] = useState('');
  const [emailError, setEmailError] = useState('');
  const [claveError, setClaveError] = useState('');
  const [isLoading, setIsLoading] = useState(false);
  const [success, setSuccess] = useState(false);
  const { login } = useAuth();
  const navigate = useNavigate();

  const validate = () => {
    let valid = true;
    setEmailError('');
    setClaveError('');

    if (!email) {
      setEmailError('El correo electrónico es requerido.');
      valid = false;
    } else if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) {
      setEmailError('Ingresa un correo electrónico válido.');
      valid = false;
    }
    if (!clave) {
      setClaveError('La contraseña es requerida.');
      valid = false;
    } else if (clave.length < 6) {
      setClaveError('La contraseña debe tener al menos 6 caracteres.');
      valid = false;
    }
    return valid;
  };

  const handleSubmit = async (e: React.FormEvent) => {
    e.preventDefault();
    setError('');
    if (!validate()) return;

    setIsLoading(true);
    try {
      const data = await loginApi(email, clave);
      login(data.token, data.usuarioId, data.nombre, data.rol);
      setSuccess(true);
      setTimeout(() => navigate('/'), 700);
    } catch (err: any) {
      setError(err.message || 'Credenciales incorrectas. Verifica tu correo y contraseña.');
    } finally {
      setIsLoading(false);
    }
  };

  // Autocompletar demo
  const handleQuickDemo = (demoEmail: string, demoClave: string) => {
    setEmail(demoEmail);
    setClave(demoClave);
    setEmailError('');
    setClaveError('');
    setError('');
  };

  return (
    <div className="min-h-screen flex items-center justify-center relative overflow-hidden bg-gradient-to-br from-[#011c12] via-[#083020] to-[#041a11] text-slate-100 font-sans">
      
      {/* ── Luces Ambientales Orgánicas (Descanso Visual) ────────────────────── */}
      <div className="absolute -top-32 -left-32 w-[500px] h-[500px] bg-emerald-500/10 rounded-full blur-[140px] pointer-events-none"></div>
      <div className="absolute -bottom-32 -right-32 w-[600px] h-[600px] bg-teal-500/10 rounded-full blur-[160px] pointer-events-none"></div>
      <div className="absolute top-1/2 left-1/2 -translate-x-1/2 -translate-y-1/2 w-[800px] h-[800px] bg-emerald-600/5 rounded-full blur-[180px] pointer-events-none"></div>

      {/* ── Tarjeta Principal de Login Elegante ─────────────────────────────── */}
      <div className="relative z-10 w-full max-w-md mx-4 p-8 sm:p-10 bg-[#092b1f]/80 backdrop-blur-2xl rounded-3xl shadow-2xl border border-emerald-500/20 animate-scale-in">
        
        {/* Encabezado e Icono Principal */}
        <div className="text-center mb-8">
          <div className="inline-flex items-center justify-center w-16 h-16 rounded-2xl bg-gradient-to-br from-emerald-400 via-teal-500 to-emerald-700 mb-4 shadow-xl shadow-emerald-950/60 ring-4 ring-emerald-400/20">
            <span className="material-symbols-outlined text-slate-950 text-3xl font-black" style={{ fontVariationSettings: "'FILL' 1" }}>
              agriculture
            </span>
          </div>
          <h1 className="text-3xl font-black text-white tracking-tight" style={{ fontFamily: 'Outfit, Inter, sans-serif' }}>
            AgroControl
          </h1>
          <p className="text-emerald-200/80 text-xs sm:text-sm mt-1 font-medium">
            Plataforma de Control Zootécnico & Logístico
          </p>
          <div className="inline-flex items-center gap-2 mt-3 px-3 py-1 rounded-full bg-emerald-950/80 border border-emerald-500/30">
            <span className="w-2 h-2 rounded-full bg-emerald-400 animate-pulse"></span>
            <span className="text-emerald-300 text-xs font-bold tracking-wide uppercase">Servidor Seguro Activo</span>
          </div>
        </div>

        {/* Alerta de Error */}
        {error && (
          <div className="mb-5 p-4 rounded-2xl bg-rose-950/60 text-rose-200 text-xs font-semibold flex items-center gap-3 border border-rose-500/40 animate-slide-up shadow-lg">
            <span className="material-symbols-outlined text-rose-400 text-xl shrink-0">error</span>
            <span>{error}</span>
          </div>
        )}

        {/* Alerta de Éxito */}
        {success && (
          <div className="mb-5 p-4 rounded-2xl bg-emerald-950/80 text-emerald-200 text-xs font-bold flex items-center gap-3 border border-emerald-400/40 animate-scale-in shadow-lg">
            <span className="material-symbols-outlined text-emerald-400 text-xl shrink-0" style={{ fontVariationSettings: "'FILL' 1" }}>
              check_circle
            </span>
            <span>Acceso autorizado. Cargando tablero...</span>
          </div>
        )}

        {/* Formulario de Inicio de Sesión */}
        <form onSubmit={handleSubmit} className="space-y-5">
          {/* Correo Electrónico */}
          <div>
            <label className="block text-xs font-bold text-emerald-100/90 uppercase tracking-wider mb-2" htmlFor="email">
              Correo Electrónico
            </label>
            <div className="relative">
              <span className="absolute inset-y-0 left-0 flex items-center pl-3.5 text-emerald-400/80 pointer-events-none">
                <span className="material-symbols-outlined text-xl">mail</span>
              </span>
              <input
                id="email"
                type="email"
                value={email}
                onChange={(e) => { setEmail(e.target.value); setEmailError(''); }}
                className={`w-full pl-11 pr-4 py-3.5 bg-slate-950/50 border rounded-2xl text-white placeholder-emerald-100/30 text-sm transition-all focus:outline-none focus:ring-2 focus:ring-emerald-400/50 ${
                  emailError ? 'border-rose-500/70 bg-rose-950/20' : 'border-emerald-500/30 focus:border-emerald-400'
                }`}
                placeholder="usuario@ganadero.com"
                required
                autoComplete="email"
              />
            </div>
            {emailError && (
              <p className="mt-1.5 text-rose-300 text-xs font-medium flex items-center gap-1">
                <span className="material-symbols-outlined text-sm">error</span>
                {emailError}
              </p>
            )}
          </div>

          {/* Contraseña */}
          <div>
            <label className="block text-xs font-bold text-emerald-100/90 uppercase tracking-wider mb-2" htmlFor="clave">
              Contraseña
            </label>
            <div className="relative">
              <span className="absolute inset-y-0 left-0 flex items-center pl-3.5 text-emerald-400/80 pointer-events-none">
                <span className="material-symbols-outlined text-xl">lock</span>
              </span>
              <input
                id="clave"
                type={showPassword ? 'text' : 'password'}
                value={clave}
                onChange={(e) => { setClave(e.target.value); setClaveError(''); }}
                className={`w-full pl-11 pr-11 py-3.5 bg-slate-950/50 border rounded-2xl text-white placeholder-emerald-100/30 text-sm transition-all focus:outline-none focus:ring-2 focus:ring-emerald-400/50 ${
                  claveError ? 'border-rose-500/70 bg-rose-950/20' : 'border-emerald-500/30 focus:border-emerald-400'
                }`}
                placeholder="••••••••"
                required
                autoComplete="current-password"
              />
              <button
                type="button"
                onClick={() => setShowPassword(!showPassword)}
                className="absolute inset-y-0 right-0 flex items-center pr-3.5 text-emerald-300/60 hover:text-emerald-200 transition-colors"
                tabIndex={-1}
              >
                <span className="material-symbols-outlined text-xl">
                  {showPassword ? 'visibility_off' : 'visibility'}
                </span>
              </button>
            </div>
            {claveError && (
              <p className="mt-1.5 text-rose-300 text-xs font-medium flex items-center gap-1">
                <span className="material-symbols-outlined text-sm">error</span>
                {claveError}
              </p>
            )}
          </div>

          {/* Botón Iniciar Sesión */}
          <button
            type="submit"
            disabled={isLoading || success}
            className="w-full mt-2 py-4 px-6 bg-gradient-to-r from-emerald-500 via-teal-500 to-emerald-600 hover:from-emerald-400 hover:to-teal-400 text-slate-950 font-extrabold rounded-2xl shadow-xl shadow-emerald-950/80 transition-all transform active:scale-95 disabled:opacity-50 flex items-center justify-center gap-2 text-base tracking-wide"
          >
            {isLoading ? (
              <>
                <span className="material-symbols-outlined animate-spin text-xl">progress_activity</span>
                <span>Autenticando...</span>
              </>
            ) : (
              <>
                <span className="material-symbols-outlined text-xl" style={{ fontVariationSettings: "'FILL' 1" }}>
                  login
                </span>
                <span>Ingresar al Sistema</span>
              </>
            )}
          </button>
        </form>

        {/* ── Acceso Rápido Demo ────────────────────────────────────────────── */}
        <div className="mt-8 pt-6 border-t border-emerald-500/15">
          <p className="text-center text-xs font-extrabold text-emerald-300/70 uppercase tracking-widest mb-3">
            Acceso Rápido de Prueba
          </p>
          <div className="grid grid-cols-2 gap-2">
            <button
              type="button"
              onClick={() => handleQuickDemo('admin@ganadero.com', 'Admin123!')}
              className="py-2.5 px-3 bg-emerald-950/60 hover:bg-emerald-900/60 border border-emerald-500/20 rounded-xl text-emerald-200 text-xs font-bold transition-all flex items-center justify-center gap-1.5"
            >
              <span className="material-symbols-outlined text-sm">admin_panel_settings</span>
              Demo Admin
            </button>
            <button
              type="button"
              onClick={() => handleQuickDemo('ganadero@finca.com', 'Ganadero123!')}
              className="py-2.5 px-3 bg-emerald-950/60 hover:bg-emerald-900/60 border border-emerald-500/20 rounded-xl text-emerald-200 text-xs font-bold transition-all flex items-center justify-center gap-1.5"
            >
              <span className="material-symbols-outlined text-sm">badge</span>
              Demo Ganadero
            </button>
          </div>
        </div>

        {/* Footer */}
        <div className="text-center mt-6">
          <p className="text-[11px] text-emerald-100/40 font-medium">
            AgroControl v2.0 • Sistema Seguro de Gestión Zootécnica
          </p>
        </div>

      </div>
    </div>
  );
};

export default Login;
