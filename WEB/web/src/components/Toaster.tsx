import { useState, useCallback, useEffect } from 'react';

// ── Tipos ──────────────────────────────────────────────────────────────────
export type ToastType = 'success' | 'error' | 'warning' | 'info';

export interface Toast {
  id: string;
  type: ToastType;
  message: string;
  duration?: number;
}

// ── Toast Icons & Styles ───────────────────────────────────────────────────
const TOAST_CONFIG: Record<ToastType, { icon: string; bg: string; border: string; text: string; iconColor: string }> = {
  success: {
    icon: 'check_circle',
    bg: 'bg-emerald-50',
    border: 'border-emerald-200',
    text: 'text-emerald-800',
    iconColor: 'text-emerald-500',
  },
  error: {
    icon: 'error',
    bg: 'bg-rose-50',
    border: 'border-rose-200',
    text: 'text-rose-800',
    iconColor: 'text-rose-500',
  },
  warning: {
    icon: 'warning',
    bg: 'bg-amber-50',
    border: 'border-amber-200',
    text: 'text-amber-800',
    iconColor: 'text-amber-500',
  },
  info: {
    icon: 'info',
    bg: 'bg-blue-50',
    border: 'border-blue-200',
    text: 'text-blue-800',
    iconColor: 'text-blue-500',
  },
};

// ── Individual Toast Component ─────────────────────────────────────────────
const ToastItem = ({ toast, onRemove }: { toast: Toast; onRemove: (id: string) => void }) => {
  const config = TOAST_CONFIG[toast.type];

  useEffect(() => {
    const timer = setTimeout(() => onRemove(toast.id), toast.duration ?? 4000);
    return () => clearTimeout(timer);
  }, [toast, onRemove]);

  return (
    <div
      className={`flex items-center gap-3 px-4 py-3 rounded-2xl shadow-lg border ${config.bg} ${config.border} animate-slide-in-right max-w-sm w-full`}
      role="alert"
    >
      <span
        className={`material-symbols-outlined text-[20px] shrink-0 ${config.iconColor}`}
        style={{ fontVariationSettings: "'FILL' 1" }}
      >
        {config.icon}
      </span>
      <p className={`text-sm font-semibold flex-1 ${config.text}`}>{toast.message}</p>
      <button
        onClick={() => onRemove(toast.id)}
        className={`${config.iconColor} hover:opacity-70 transition-opacity shrink-0`}
        aria-label="Cerrar notificación"
      >
        <span className="material-symbols-outlined text-[18px]">close</span>
      </button>
    </div>
  );
};

// ── Toast Container (Toaster) ──────────────────────────────────────────────
let _addToast: ((type: ToastType, message: string, duration?: number) => void) | null = null;

export const toast = {
  success: (msg: string, duration?: number) => _addToast?.('success', msg, duration),
  error: (msg: string, duration?: number) => _addToast?.('error', msg, duration),
  warning: (msg: string, duration?: number) => _addToast?.('warning', msg, duration),
  info: (msg: string, duration?: number) => _addToast?.('info', msg, duration),
};

export const Toaster = () => {
  const [toasts, setToasts] = useState<Toast[]>([]);

  const addToast = useCallback((type: ToastType, message: string, duration?: number) => {
    const id = `toast-${Date.now()}-${Math.random().toString(36).slice(2)}`;
    setToasts((prev) => [...prev, { id, type, message, duration }]);
  }, []);

  const removeToast = useCallback((id: string) => {
    setToasts((prev) => prev.filter((t) => t.id !== id));
  }, []);

  // Registrar el handler global
  useEffect(() => {
    _addToast = addToast;
    return () => { _addToast = null; };
  }, [addToast]);

  if (toasts.length === 0) return null;

  return (
    <div
      className="fixed bottom-6 right-6 z-[9999] flex flex-col gap-2 items-end"
      aria-live="polite"
    >
      {toasts.map((t) => (
        <ToastItem key={t.id} toast={t} onRemove={removeToast} />
      ))}
    </div>
  );
};
