using System;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using System.Text;
using API.Models;

namespace API.Services
{
    /// <summary>
    /// Fuente única de verdad para reglas zootécnicas, hora local de Nicaragua (UTC-6),
    /// cálculo de UGM, inocuidad por retiro sanitario, GDP, pasturas y máquina de estados reproductiva.
    /// Compartida entre los controladores de la API REST y las Razor Pages del Portal Web.
    /// </summary>
    public static class ZootecniaHelper
    {
        public const decimal TipoCambioNioPorUsd = 36.62m;
        public const decimal FactorDensidadLecheKgPorL = 1.032m;
        public const decimal HectareasPorManzana = 0.7026m; // Estándar oficial Nicaragua (MAGFOR/INIDE)
        public const double MetaRendimientoLitrosVaca = 4.5; // Doble propósito Chinandega (INTA/FAO)
        public const decimal PrecioLitroLecheRefUsd = 0.45m;
        public const decimal CostoAlimDiarioUgmRefUsd = 0.80m;
        public const decimal CostoTratamientoRefUsd = 8.50m;

        public static readonly string[] MunicipiosOficialesChinandega =
        {
            "Chinandega",
            "Chichigalpa",
            "El Viejo",
            "Corinto",
            "El Realejo",
            "Posoltega",
            "Puerto Morazán",
            "Somotillo",
            "Villanueva",
            "Cinco Pinos",
            "San Francisco del Norte",
            "San Pedro del Norte",
            "Santo Tomás del Norte"
        };

        public static DateTime AhoraNicaragua() => DateTime.UtcNow.AddHours(-6);

        public static DateTime HoyNicaragua() => AhoraNicaragua().Date;

        public static double SafePct(double num, double den, int decimals = 1, double? cap = null)
        {
            if (den <= 0 || double.IsNaN(num) || double.IsNaN(den) || double.IsInfinity(num) || double.IsInfinity(den))
                return 0.0;

            var val = (num / den) * 100.0;
            if (cap.HasValue) val = Math.Min(cap.Value, val);
            return Math.Round(val, decimals);
        }

        public static double? SafeDeltaPct(double actual, double anterior, int decimals = 1)
        {
            if (anterior <= 0 || double.IsNaN(actual) || double.IsNaN(anterior))
                return null;

            return Math.Round(((actual - anterior) / anterior) * 100.0, decimals);
        }

        public static double CalcularEdadMeses(DateTime fechaNacimiento, DateTime ahoraLocal)
        {
            return Math.Max(0.0, (ahoraLocal - fechaNacimiento).TotalDays / 30.4375);
        }

        public static string NormalizarTexto(string? texto)
        {
            if (string.IsNullOrWhiteSpace(texto)) return string.Empty;
            var formD = texto.Trim().Normalize(NormalizationForm.FormD);
            var sb = new StringBuilder(formD.Length);
            foreach (var c in formD)
            {
                if (CharUnicodeInfo.GetUnicodeCategory(c) != UnicodeCategory.NonSpacingMark)
                    sb.Append(char.ToLowerInvariant(c));
            }
            return sb.ToString().Normalize(NormalizationForm.FormC);
        }

        public static string ResolverMunicipioOficial(string? nombre)
        {
            if (string.IsNullOrWhiteSpace(nombre)) return "Sin Municipio";
            var norm = NormalizarTexto(nombre);
            foreach (var oficial in MunicipiosOficialesChinandega)
            {
                if (NormalizarTexto(oficial) == norm)
                    return oficial;
            }
            return nombre.Trim();
        }

        /// <summary>
        /// Calcula la Ganancia Diaria de Peso (GDP en gramos/día) a partir de pesajes ordenados
        /// del más reciente al más antiguo, comparando el último pesaje contra el registro previo
        /// más cercano con una separación mínima de 14 días y descartando valores fisiológicos atípicos.
        /// </summary>
        public static double? CalcularGdpGramosDia(IReadOnlyList<(DateTime Fecha, decimal PesoKg)> pesajesDesc)
        {
            if (pesajesDesc == null || pesajesDesc.Count < 2) return null;

            var ultimo = pesajesDesc[0];
            if (ultimo.PesoKg <= 0m) return null;

            for (int i = 1; i < pesajesDesc.Count; i++)
            {
                var previo = pesajesDesc[i];
                if (previo.PesoKg <= 0m) continue;

                var dias = (ultimo.Fecha.Date - previo.Fecha.Date).Days;
                if (dias >= 14)
                {
                    var gdp = ((double)(ultimo.PesoKg - previo.PesoKg) * 1000.0) / dias;
                    if (gdp >= -1500.0 && gdp <= 2500.0)
                    {
                        return Math.Round(gdp, 0);
                    }
                    return null;
                }
            }

            return null;
        }

        /// <summary>
        /// Convierte exclusivamente marcas de auditoría generadas en UTC por el servidor
        /// (CreatedAt, UpdatedAt, FechaSincronizacion, FechaUltimoCambioEstado) a hora local
        /// de Nicaragua (UTC-6). NO debe aplicarse sobre fechas operativas capturadas en campo
        /// (ProduccionLeche.Fecha, RegistroSalud.FechaDeteccion, Pesaje.FechaPesaje,
        /// RegistroReproductivo.FechaEvento), pues la app móvil las envía en hora local/solo-fecha.
        /// </summary>
        public static DateTime ConvertirANicaragua(DateTime dtUtc)
        {
            var utc = DateTime.SpecifyKind(dtUtc, DateTimeKind.Utc);
            return utc.AddHours(-6);
        }

        /// <summary>
        /// Evalúa si un animal estuvo en retiro sanitario en una fecha calendario local específica.
        /// </summary>
        public static bool EsFechaEnRetiro(IEnumerable<Tratamiento> tratamientosAnimal, DateTime fechaLocalDate)
        {
            var fecha = fechaLocalDate.Date;
            foreach (var t in tratamientosAnimal)
            {
                if (t.Medicamento == null || t.Medicamento.DiasRetiroLeche <= 0 || t.RegistroSalud == null || t.RegistroSalud.IsDeleted)
                    continue;

                var inicio = t.RegistroSalud.FechaDeteccion.Date;
                var fin = inicio.AddDays(t.Medicamento.DiasRetiroLeche).Date;
                if (inicio <= fecha && fecha <= fin)
                    return true;
            }
            return false;
        }

        /// <summary>
        /// Calcula las Unidades de Ganado Mayor (estándar 450 kg).
        /// Prioriza el último pesaje real si está disponible; de lo contrario estima por categoría etaria y sexo.
        /// </summary>
        public static double CalcularUgm(Animal animal, DateTime ahoraLocal, decimal? ultimoPesoKg = null)
        {
            if (ultimoPesoKg.HasValue && ultimoPesoKg.Value > 0m)
            {
                return Math.Round((double)ultimoPesoKg.Value / 450.0, 2);
            }

            var edadMeses = CalcularEdadMeses(animal.FechaNacimiento, ahoraLocal);
            if (edadMeses >= 24.0)
            {
                return animal.Sexo == SexoAnimal.Macho ? 1.2 : 1.0;
            }
            if (edadMeses >= 12.0)
            {
                return 0.7;
            }
            return 0.4;
        }

        public sealed class RetiroActivoInfo
        {
            public Guid AnimalId { get; set; }
            public string Identificacion { get; set; } = "";
            public Guid FincaId { get; set; }
            public string FincaNombre { get; set; } = "";
            public string Municipio { get; set; } = "";
            public string Enfermedad { get; set; } = "";
            public string Medicamento { get; set; } = "";
            public int DiasRetiro { get; set; }
            public DateTime FechaDeteccion { get; set; }
            public DateTime FechaFinRetiro { get; set; }
            public int DiasRestantes { get; set; }
        }

        /// <summary>
        /// Evalúa los tratamientos activos agrupando por animal y conservando SIEMPRE la fecha de
        /// liberación más tardía (MAX calendario sin componente horario). La leche es apta el día siguiente
        /// a FechaFinRetiro.
        /// </summary>
        public static Dictionary<Guid, RetiroActivoInfo> EvaluarRetirosActivos(
            IEnumerable<Tratamiento> tratamientos,
            DateTime hoyLocalDate)
        {
            var hoy = hoyLocalDate.Date;
            var mapa = new Dictionary<Guid, RetiroActivoInfo>();

            foreach (var t in tratamientos)
            {
                if (t.Medicamento == null || t.Medicamento.DiasRetiroLeche <= 0 || t.RegistroSalud == null || t.RegistroSalud.IsDeleted)
                    continue;

                var animal = t.RegistroSalud.Animal;
                if (animal != null && animal.IsDeleted)
                    continue;

                var fechaDet = t.RegistroSalud.FechaDeteccion.Date;
                var finRetiro = fechaDet.AddDays(t.Medicamento.DiasRetiroLeche).Date;
                if (finRetiro < hoy)
                    continue;

                // El día finRetiro sigue restringido inclusive; vuelve a ser comercializable en finRetiro + 1.
                var diasRestantes = (finRetiro - hoy).Days + 1;
                var animalId = t.RegistroSalud.AnimalId;

                if (!mapa.TryGetValue(animalId, out var existente) || finRetiro > existente.FechaFinRetiro)
                {
                    mapa[animalId] = new RetiroActivoInfo
                    {
                        AnimalId = animalId,
                        Identificacion = animal?.Identificacion ?? "S/N",
                        FincaId = animal?.FincaId ?? Guid.Empty,
                        FincaNombre = animal?.Finca?.Nombre ?? "Finca",
                        Municipio = animal?.Finca?.Municipio?.Nombre ?? "Chinandega",
                        Enfermedad = t.RegistroSalud.Enfermedad?.Nombre ?? "Tratamiento",
                        Medicamento = t.Medicamento.NombreComercial,
                        DiasRetiro = t.Medicamento.DiasRetiroLeche,
                        FechaDeteccion = fechaDet,
                        FechaFinRetiro = finRetiro,
                        DiasRestantes = diasRestantes
                    };
                }
            }

            return mapa;
        }

        public sealed class EstadoReproductivoAnimal
        {
            public Guid Id { get; set; }
            public Guid AnimalId { get; set; }
            public string Identificacion { get; set; } = string.Empty;
            public Guid FincaId { get; set; }
            public string FincaNombre { get; set; } = string.Empty;
            public string RazaNombre { get; set; } = string.Empty;
            public string TipoEvento { get; set; } = string.Empty;
            public bool ConfirmadaPrenez { get; set; }
            public DateTime FechaServicio { get; set; }
            public int DiasGestacion { get; set; }
            public int Trimestre { get; set; }
            public DateTime FechaEstimadaSecado { get; set; }
            public DateTime FechaEstimadaParto { get; set; }
            public int DiasRestantesParto { get; set; }
            public string EstadoAlerta { get; set; } = "NORMAL"; // URGENTE, PROXIMO, NORMAL
            public string? Observaciones { get; set; }
        }

        /// <summary>
        /// Evalúa la máquina de estados reproductiva real por hembra:
        /// solo permanece activa la gestación/servicio cuyo ÚLTIMO evento cronológico sea
        /// Inseminación, Monta o Preñez (cualquier Parto, Aborto o Celo posterior cierra la gestación previa).
        /// Si el último evento es Palpación ('Preñez'), retrocede hasta el último servicio previo (<= 280 d)
        /// para anclar los 283 días de gestación desde la monta/inseminación real.
        /// </summary>
        public static List<EstadoReproductivoAnimal> EvaluarReproduccion(
            IEnumerable<RegistroReproductivo> eventos,
            DateTime hoyLocalDate)
        {
            var hoy = hoyLocalDate.Date;
            var resultados = new List<EstadoReproductivoAnimal>();

            var gruposPorAnimal = eventos
                .Where(r => !r.IsDeleted && (r.Animal == null || (!r.Animal.IsDeleted && r.Animal.Sexo == SexoAnimal.Hembra)))
                .GroupBy(r => r.AnimalId);

            foreach (var grupo in gruposPorAnimal)
            {
                var historial = grupo
                    .OrderByDescending(r => r.FechaEvento)
                    .ThenByDescending(r => r.CreatedAt)
                    .ToList();

                if (historial.Count == 0) continue;

                var ev = historial[0];
                var tipo = (ev.TipoEvento ?? string.Empty).ToLowerInvariant().Trim();

                if (!EsServicioOGestacion(tipo))
                    continue;

                DateTime fechaBaseServicio = ev.FechaEvento.Date;
                bool confirmadaPrenez = tipo.Contains("preñ") || tipo.Contains("pren");

                if (confirmadaPrenez)
                {
                    foreach (var prev in historial.Skip(1))
                    {
                        var prevTipo = (prev.TipoEvento ?? string.Empty).ToLowerInvariant().Trim();
                        if (prevTipo.Contains("parto") || prevTipo.Contains("aborto"))
                        {
                            break;
                        }
                        if (prevTipo.Contains("insemin") || prevTipo.Contains("monta"))
                        {
                            var diffDias = (ev.FechaEvento.Date - prev.FechaEvento.Date).TotalDays;
                            if (diffDias >= 0 && diffDias <= 280)
                            {
                                fechaBaseServicio = prev.FechaEvento.Date;
                                break;
                            }
                        }
                    }
                }

                var diasGest = Math.Max(0, (hoy - fechaBaseServicio).Days);
                if (diasGest > 330)
                    continue;

                var fechaParto = fechaBaseServicio.AddDays(283);
                var fechaSecado = fechaParto.AddDays(-60);
                var diasRestantes = (fechaParto - hoy).Days;
                var trimestre = diasGest > 180 ? 3 : (diasGest > 90 ? 2 : 1);
                var alerta = diasRestantes <= 15
                    ? "URGENTE"
                    : (diasRestantes <= 45 || (diasGest >= 220 && diasGest <= 245))
                        ? "PROXIMO"
                        : "NORMAL";

                resultados.Add(new EstadoReproductivoAnimal
                {
                    Id = ev.Id,
                    AnimalId = ev.AnimalId,
                    Identificacion = ev.Animal?.Identificacion ?? "—",
                    FincaId = ev.Animal?.FincaId ?? Guid.Empty,
                    FincaNombre = ev.Animal?.Finca?.Nombre ?? "—",
                    RazaNombre = ev.Animal?.Raza?.Nombre ?? "—",
                    TipoEvento = ev.TipoEvento ?? string.Empty,
                    ConfirmadaPrenez = confirmadaPrenez,
                    FechaServicio = fechaBaseServicio,
                    DiasGestacion = diasGest,
                    Trimestre = trimestre,
                    FechaEstimadaSecado = fechaSecado,
                    FechaEstimadaParto = fechaParto,
                    DiasRestantesParto = diasRestantes,
                    EstadoAlerta = alerta,
                    Observaciones = ev.Observaciones
                });
            }

            resultados.Sort((a, b) => a.DiasRestantesParto.CompareTo(b.DiasRestantesParto));
            return resultados;
        }

        public static bool EsServicioOGestacion(string tipoLower) =>
            tipoLower.Contains("insemin") ||
            tipoLower.Contains("monta") ||
            tipoLower.Contains("preñ") ||
            tipoLower.Contains("pren");
    }
}
