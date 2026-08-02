import { useEffect } from 'react';

/**
 * Hook para alertar al usuario antes de cerrar la pestaña o recargar la página
 * si existen datos sin guardar en el formulario activo.
 */
export function useUnsavedChangesGuard(isDirty: boolean, message?: string) {
  const defaultMessage = message || 'Tiene cambios sin guardar en el formulario. ¿Está seguro de que desea salir?';

  useEffect(() => {
    if (!isDirty) return;

    const handleBeforeUnload = (event: BeforeUnloadEvent) => {
      event.preventDefault();
      event.returnValue = defaultMessage;
      return defaultMessage;
    };

    window.addEventListener('beforeunload', handleBeforeUnload);

    return () => {
      window.removeEventListener('beforeunload', handleBeforeUnload);
    };
  }, [isDirty, defaultMessage]);
}
