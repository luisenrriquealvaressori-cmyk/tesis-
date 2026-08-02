import React from 'react';

interface EmptyStateProps {
  icon?: string;
  title: string;
  description?: string;
  action?: React.ReactNode;
  className?: string;
}

/**
 * Componente reutilizable para estados vacíos.
 * Uso: <EmptyState icon="domain_disabled" title="No hay fincas" description="..." />
 */
const EmptyState = ({
  icon = 'inbox',
  title,
  description,
  action,
  className = '',
}: EmptyStateProps) => {
  return (
    <div className={`flex flex-col items-center justify-center py-14 px-6 text-center ${className}`}>
      <div className="w-20 h-20 rounded-2xl bg-slate-100 flex items-center justify-center mb-4">
        <span className="material-symbols-outlined text-slate-300 text-5xl">{icon}</span>
      </div>
      <h3 className="text-slate-600 font-bold text-base mb-1">{title}</h3>
      {description && (
        <p className="text-slate-400 text-sm max-w-xs leading-relaxed">{description}</p>
      )}
      {action && <div className="mt-4">{action}</div>}
    </div>
  );
};

export default EmptyState;
