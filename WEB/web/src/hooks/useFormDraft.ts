import { useState, useEffect, useCallback } from 'react';

interface UseFormDraftOptions<T> {
  key: string;
  initialValues: T;
  enabled?: boolean;
}

export function useFormDraft<T extends Record<string, any>>({
  key,
  initialValues,
  enabled = true,
}: UseFormDraftOptions<T>) {
  const [formData, setFormData] = useState<T>(initialValues);
  const [hasDraft, setHasDraft] = useState<boolean>(false);
  const [draftRestored, setDraftRestored] = useState<boolean>(false);

  const storageKey = `ganaderia_nic_draft_${key}`;

  // Verificar si existe un borrador guardado
  useEffect(() => {
    if (!enabled) return;
    try {
      const saved = localStorage.getItem(storageKey) || localStorage.getItem(`agrostats_draft_${key}`);
      if (saved) {
        const parsed = JSON.parse(saved);
        if (parsed && typeof parsed === 'object') {
          setHasDraft(true);
        }
      }
    } catch (e) {
      console.warn('Error reading form draft:', e);
    }
  }, [storageKey, enabled]);

  // Cargar borrador manualmente o al restaurar
  const restoreDraft = useCallback(() => {
    try {
      const saved = localStorage.getItem(storageKey);
      if (saved) {
        const parsed = JSON.parse(saved);
        setFormData(parsed);
        setDraftRestored(true);
        return true;
      }
    } catch (e) {
      console.warn('Error restoring draft:', e);
    }
    return false;
  }, [storageKey]);

  // Auto-guardado continuo cuando formData cambia
  useEffect(() => {
    if (!enabled) return;
    const isDifferentFromInitial = JSON.stringify(formData) !== JSON.stringify(initialValues);
    if (!isDifferentFromInitial) return;

    const timer = setTimeout(() => {
      try {
        localStorage.setItem(storageKey, JSON.stringify(formData));
        setHasDraft(true);
      } catch (e) {
        console.warn('Error saving form draft:', e);
      }
    }, 400);

    return () => clearTimeout(timer);
  }, [formData, initialValues, storageKey, enabled]);

  // Limpiar borrador al guardar exitosamente
  const clearDraft = useCallback(() => {
    try {
      localStorage.removeItem(storageKey);
      setHasDraft(false);
      setDraftRestored(false);
    } catch (e) {
      console.warn('Error clearing draft:', e);
    }
  }, [storageKey]);

  // Manejador de cambio de campo
  const handleChange = useCallback((field: keyof T, value: any) => {
    setFormData((prev) => ({
      ...prev,
      [field]: value,
    }));
  }, []);

  return {
    formData,
    setFormData,
    handleChange,
    hasDraft,
    draftRestored,
    restoreDraft,
    clearDraft,
  };
}
