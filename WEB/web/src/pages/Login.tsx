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
      setTimeout(() => navigate('/'), 600);
    } catch (err: any) {
      setError(err.message || 'Credenciales incorrectas. Verifica tu correo y contraseña.');
    } finally {
      setIsLoading(false);
    }
  };

  // Autocompletar credenciales de demostración
  const handleQuickDemo = (demoEmail: string, demoClave: string) => {
    setEmail(demoEmail);
    setClave(demoClave);
    setEmailError('');
    setClaveError('');
    setError('');
  };

  return (
    <div className="min-h-screen w-full flex items-center justify-center relative overflow-hidden bg-[#03150d] text-slate-100 font-sans selection:bg-emerald-500 selection:text-slate-950">
      
      {/* ── Luces Ambientales Orgánicas Mesh ───────────────────────────────── */}
      <div className="absolute -top-40 -left-40 w-[600px] h-[600px] bg-emerald-500/15 rounded-full blur-[160px] pointer-events-none animate-pulse"></div>
      <div className="absolute -bottom-40 -right-40 w-[700px] h-[700px] bg-teal-500/15 rounded-full blur-[180px] pointer-events-none"></div>
      <div className="absolute top-1/2 left-1/2 -translate-x-1/2 -translate-y-1/2 w-[900px] h-[900px] bg-emerald-600/10 rounded-full blur-[200px] pointer-events-none"></div>
      
      {/* Cuadrícula sutil de fondo */}
      <div className="absolute inset-0 bg-[radial-gradient(#10b981_1px,transparent_1px)] [background-size:32px_32px] opacity-[0.07] pointer-events-none"></div>

      {/* ── Tarjeta Principal de Login Glassmorphic ───────────────────────── */}
      <div className="relative z-10 w-full max-w-[460px] mx-4 p-8 sm:p-10 bg-slate-900/70 backdrop-blur-2xl rounded-3xl shadow-[0_20px_60px_-15px_rgba(0,0,0,0.8)] border border-emerald-500/25 animate-scale-in">
        
        {/* Encabezado con Logo Oficial de la Web */}
        <div className="flex flex-col items-center text-center mb-8">
          <div className="relative group mb-4">
            <div className="absolute -inset-1 bg-gradient-to-r from-emerald-400 via-teal-500 to-emerald-600 rounded-3xl blur-md opacity-70 group-hover:opacity-100 transition duration-500"></div>
            <div className="relative w-24 h-24 rounded-2xl bg-white p-2.5 shadow-2xl flex items-center justify-center ring-1 ring-emerald-500/30">
              <img 
                src="/logo.png" 
                alt="Ganadería NIC Logo" 
                className="w-full h-full object-contain drop-shadow-sm transition-transform duration-300 group-hover:scale-105" 
              />
            </div>
          </div>

          <h1 
            className="text-3xl font-black text-white tracking-tight flex items-center justify-center gap-2" 
            style={{ fontFamily: 'Outfit, Inter, sans-serif' }}
          >
            Ganadería NIC
            <span className="text-emerald-400 font-extrabold text-2xl tracking-normal bg-emerald-500/10 px-2 py-0.5 rounded-lg border border-emerald-500/30">
              Web
            </span>
          </h1>
          
          <p className="text-emerald-200/80 text-xs sm:text-sm mt-1.5 font-medium">
            Portal de Supervisión, Trazabilidad & Analítica Ganadera
          </p>

          {/* Badge de Estado del Servidor */}
          <div className="inline-flex items-center gap-2 mt-3.5 px-3 py-1 rounded-full bg-emerald-950/90 border border-emerald-500/40 shadow-inner">
            <span className="w-2 h-2 rounded-full bg-emerald-400 animate-pulse"></span>
            <span className="text-emerald-300 text-[11px] font-bold tracking-wider uppercase">Servidor Seguro en Línea</span>
          </div>
        </div>

        {/* Alerta de Error */}
        {error && (
          <div className="mb-5 p-4 rounded-2xl bg-rose-950/80 text-rose-200 text-xs font-semibold flex items-center gap-3 border border-rose-500/50 animate-slide-up shadow-lg">
            <span className="material-symbols-outlined text-rose-400 text-xl shrink-0">error</span>
            <span>{error}</span>
          </div>
        )}

        {/* Alerta de Éxito */}
        {success && (
          <div className="mb-5 p-4 rounded-2xl bg-emerald-950/90 text-emerald-200 text-xs font-bold flex items-center gap-3 border border-emerald-400/60 animate-scale-in shadow-lg">
            <span className="material-symbols-outlined text-emerald-400 text-xl shrink-0" style={{ fontVariationSettings: "'FILL' 1" }}>
              check_circle
            </span>
            <span>Acceso autorizado. Ingresando al panel de control...</span>
          </div>
        )}

        {/* Formulario de Inicio de Sesión */}
        <form onSubmit={handleSubmit} className="space-y-4">
          {/* Correo Electrónico */}
          <div>
            <label className="block text-[11px] font-bold text-emerald-200/90 uppercase tracking-wider mb-1.5" htmlFor="email">
              Correo Electrónico
            </label>
            <div className="relative">
              <span className="absolute inset-y-0 left-0 flex items-center pl-3.5 text-emerald-400/70 pointer-events-none">
                <span className="material-symbols-outlined text-[20px]">mail</span>
              </span>
              <input
                id="email"
                type="email"
                value={email}
                onChange={(e) => { setEmail(e.target.value); setEmailError(''); }}
                className={`w-full pl-11 pr-4 py-3 bg-slate-950/60 border rounded-xl text-white placeholder-emerald-100/25 text-sm transition-all focus:outline-none focus:ring-2 focus:ring-emerald-400/50 focus:bg-slate-950/80 ${
                  emailError ? 'border-rose-500/70 bg-rose-950/20' : 'border-emerald-500/30 focus:border-emerald-400'
                }`}
                placeholder="admin@ganadero.com"
                required
                autoComplete="email"
              />
            </div>
            {emailError && (
              <p className="mt-1 text-rose-300 text-xs font-medium flex items-center gap-1">
                <span className="material-symbols-outlined text-sm">error</span>
                {emailError}
              </p>
            )}
          </div>

          {/* Contraseña */}
          <div>
            <div className="flex items-center justify-between mb-1.5">
              <label className="block text-[11px] font-bold text-emerald-200/90 uppercase tracking-wider" htmlFor="clave">
                Contraseña
              </label>
            </div>
            <div className="relative">
              <span className="absolute inset-y-0 left-0 flex items-center pl-3.5 text-emerald-400/70 pointer-events-none">
                <span className="material-symbols-outlined text-[20px]">lock</span>
              </span>
              <input
                id="clave"
                type={showPassword ? 'text' : 'password'}
                value={clave}
                onChange={(e) => { setClave(e.target.value); setClaveError(''); }}
                className={`w-full pl-11 pr-11 py-3 bg-slate-950/60 border rounded-xl text-white placeholder-emerald-100/25 text-sm transition-all focus:outline-none focus:ring-2 focus:ring-emerald-400/50 focus:bg-slate-950/80 ${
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
                <span className="material-symbols-outlined text-[20px]">
                  {showPassword ? 'visibility_off' : 'visibility'}
                </span>
              </button>
            </div>
            {claveError && (
              <p className="mt-1 text-rose-300 text-xs font-medium flex items-center gap-1">
                <span className="material-symbols-outlined text-sm">error</span>
                {claveError}
              </p>
            )}
          </div>

          {/* Botón Ingresar */}
          <button
            type="submit"
            disabled={isLoading || success}
            className="w-full mt-3 py-3.5 px-6 bg-gradient-to-r from-emerald-500 via-teal-500 to-emerald-600 hover:from-emerald-400 hover:to-teal-400 text-slate-950 font-black rounded-xl shadow-lg shadow-emerald-950/80 transition-all transform active:scale-95 disabled:opacity-50 flex items-center justify-center gap-2 text-sm sm:text-base tracking-wide"
          >
            {isLoading ? (
              <>
                <span className="material-symbols-outlined animate-spin text-xl">progress_activity</span>
                <span>Autenticando...</span>
              </>
            ) : (
              <>
                <span>Ingresar al Portal</span>
                <span className="material-symbols-outlined text-xl" style={{ fontVariationSettings: "'FILL' 1" }}>
                  arrow_forward
                </span>
              </>
            )}
          </button>
        </form>

        {/* ── Accesos Rápidos de Prueba (Demo) ────────────────────────────── */}
        <div className="mt-6 pt-5 border-t border-emerald-500/20">
          <p className="text-center text-[11px] font-extrabold text-emerald-300/70 uppercase tracking-widest mb-3">
            Credenciales de Acceso Rápido
          </p>
          <div className="grid grid-cols-2 gap-2.5">
            <button
              type="button"
              onClick={() => handleQuickDemo('admin@ganadero.com', 'Admin123!')}
              className="py-2.5 px-3 bg-slate-950/50 hover:bg-emerald-950/80 border border-emerald-500/30 hover:border-emerald-400/60 rounded-xl text-emerald-200 text-xs font-bold transition-all flex items-center justify-center gap-1.5 shadow-sm active:scale-95"
            >
              <span className="material-symbols-outlined text-[16px] text-emerald-400">admin_panel_settings</span>
              <span>Demo Admin</span>
            </button>
            <button
              type="button"
              onClick={() => handleQuickDemo('supervisor@ganadero.com', 'Super123!')}
              className="py-2.5 px-3 bg-slate-950/50 hover:bg-emerald-950/80 border border-emerald-500/30 hover:border-emerald-400/60 rounded-xl text-emerald-200 text-xs font-bold transition-all flex items-center justify-center gap-1.5 shadow-sm active:scale-95"
            >
              <span className="material-symbols-outlined text-[16px] text-teal-400">badge</span>
              <span>Demo Supervisor</span>
            </button>
          </div>
        </div>

        {/* Footer Institucional */}
        <div className="text-center mt-6 pt-4 border-t border-emerald-500/10">
          <p className="text-[11px] text-emerald-200/50 font-medium">
            Ganadería NIC Web v2.0 • Plataforma de Trazabilidad Bovina
          </p>
        </div>

      </div>
    </div>
  );
};

export default Login;
