import { useState, useEffect } from 'react';

export function ConnectivityBanner() {
  const [isOnline, setIsOnline] = useState<boolean>(navigator.onLine);
  const [dismissed, setDismissed] = useState<boolean>(false);

  useEffect(() => {
    const handleOnline = () => {
      setIsOnline(true);
      setDismissed(false);
    };
    const handleOffline = () => {
      setIsOnline(false);
      setDismissed(false);
    };

    window.addEventListener('online', handleOnline);
    window.addEventListener('offline', handleOffline);

    return () => {
      window.removeEventListener('online', handleOnline);
      window.removeEventListener('offline', handleOffline);
    };
  }, []);

  if (isOnline || dismissed) return null;

  return (
    <div className="bg-amber-600 text-white text-xs font-semibold py-2 px-4 flex items-center justify-between shadow-md animate-fade-in z-50">
      <div className="flex items-center gap-2">
        <span className="material-symbols-outlined text-sm animate-pulse">wifi_off</span>
        <span>Sin conexión a internet. Los cambios se conservarán localmente en borradores hasta recuperar señal.</span>
      </div>
      <button
        onClick={() => setDismissed(true)}
        className="text-white/80 hover:text-white hover:bg-amber-700/50 rounded p-1 transition-all"
        title="Ocultar aviso"
      >
        <span className="material-symbols-outlined text-sm">close</span>
      </button>
    </div>
  );
}
