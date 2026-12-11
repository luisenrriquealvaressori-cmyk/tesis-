using System.ComponentModel.DataAnnotations;
using System.Text;
using API.Data;
using API.Models;
using API.Services;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.RazorPages;
using Microsoft.EntityFrameworkCore;
using WEB.Helpers;

namespace WEB.Pages.Reproduction
{
    public class IndexModel : PageModel
    {
        private readonly AgroDbContext _context;

        public IndexModel(AgroDbContext context)
        {
            _context = context;
        }

        public List<EventoReproductivoDto> Eventos { get; set; } = new();
        public List<AnimalOptionDto> VacasDisponibles { get; set; } = new();
        public List<AnimalOptionDto> TorosDisponibles { get; set; } = new();

        public int TotalGestaciones { get; set; }
        public int ProximosPartos { get; set; }
        public int EnSecado { get; set; }
        public string? ReopenModalId { get; set; }

        public List<string> PartosProyectadosMesLabels { get; set; } = new();
        public List<string> PartosProyectadosMesKeys { get; set; } = new();
        public List<int> PartosProyectadosMesCounts { get; set; } = new();
        public List<int> EstadosReproCounts { get; set; } = new();
        public List<string> TiposEventoLabels { get; set; } = new();
        public List<int> TiposEventoCounts { get; set; } = new();

        [BindProperty]
        public NuevoEventoInput Input { get; set; } = new();

        public class NuevoEventoInput
        {
            [Required(ErrorMessage = "Seleccione la vaca")]
            public Guid AnimalId { get; set; }

            [Required(ErrorMessage = "Seleccione el tipo de evento")]
            public string TipoEvento { get; set; } = "Inseminación";

            [Required(ErrorMessage = "Seleccione la fecha del evento")]
            public DateTime FechaEvento { get; set; } = ZootecniaHelper.HoyNicaragua();

            public Guid? ToroId { get; set; }
            public string? Observaciones { get; set; }
        }

        public class AnimalOptionDto
        {
            public Guid Id { get; set; }
            public string Identificacion { get; set; } = "";
            public string Finca { get; set; } = "";
        }

        public class EventoReproductivoDto
        {
            public Guid Id { get; set; }
            public Guid AnimalId { get; set; }
            public Guid? ToroId { get; set; }
            public string VacaArete { get; set; } = "";
            public string FincaNombre { get; set; } = "";
            public string TipoEvento { get; set; } = "";
            public DateTime FechaEvento { get; set; }
            public string? ToroArete { get; set; }
            public string? Observaciones { get; set; }
            public DateTime? ProyeccionParto { get; set; }
            public DateTime? ProyeccionSecado { get; set; }
            public int? DiasParaParto { get; set; }
            public string EstadoReproductivo { get; set; } = "";
        }

        public async Task OnGetAsync()
        {
            var hoyLocal = ZootecniaHelper.HoyNicaragua();

            // Listado de vacas y toros solo cuando el administrador puede registrar eventos
            if (User.IsInRole("Administrador"))
            {
                VacasDisponibles = await _context.Animales
                    .Include(a => a.Finca)
                    .Where(a => a.Sexo == SexoAnimal.Hembra && !a.IsDeleted)
                    .OrderBy(a => a.Identificacion)
                    .Select(a => new AnimalOptionDto { Id = a.Id, Identificacion = a.Identificacion, Finca = a.Finca != null ? a.Finca.Nombre : "" })
                    .AsNoTracking()
                    .ToListAsync();

                TorosDisponibles = await _context.Animales
                    .Include(a => a.Finca)
                    .Where(a => a.Sexo == SexoAnimal.Macho && !a.IsDeleted)
                    .OrderBy(a => a.Identificacion)
                    .Select(a => new AnimalOptionDto { Id = a.Id, Identificacion = a.Identificacion, Finca = a.Finca != null ? a.Finca.Nombre : "" })
                    .AsNoTracking()
                    .ToListAsync();
            }

            try
            {
                var eventosDb = await _context.RegistrosReproductivos
                    .Include(r => r.Animal)
                        .ThenInclude(a => a!.Finca)
                    .Where(r => !r.IsDeleted)
                    .OrderByDescending(r => r.FechaEvento)
                    .ThenByDescending(r => r.CreatedAt)
                    .AsNoTracking()
                    .ToListAsync();

                var toroIdsRef = eventosDb
                    .Where(r => r.ToroId.HasValue)
                    .Select(r => r.ToroId!.Value)
                    .Distinct()
                    .ToList();

                var torosDict = toroIdsRef.Count == 0
                    ? new Dictionary<Guid, string>()
                    : await _context.Animales
                        .IgnoreQueryFilters()
                        .Where(a => toroIdsRef.Contains(a.Id))
                        .ToDictionaryAsync(a => a.Id, a => a.Identificacion);

                var hace365Dias = hoyLocal.AddDays(-365);
                var eventosRecientes = eventosDb.Where(r => r.FechaEvento >= hace365Dias).ToList();
                var estadosActivos = ZootecniaHelper.EvaluarReproduccion(eventosRecientes, hoyLocal);
                var activosPorEvento = estadosActivos.ToDictionary(s => s.Id, s => s);

                TotalGestaciones = estadosActivos.Count;
                ProximosPartos = estadosActivos.Count(e => e.DiasRestantesParto <= 30);
                EnSecado = estadosActivos.Count(e => hoyLocal >= e.FechaEstimadaSecado && e.DiasRestantesParto > 0);

                Eventos = eventosDb.Select(e =>
                {
                    DateTime? fParto = null;
                    DateTime? fSecado = null;
                    int? diasParto = null;
                    string estado = "Registrado";

                    if (activosPorEvento.TryGetValue(e.Id, out var activo))
                    {
                        fParto = activo.FechaEstimadaParto;
                        fSecado = activo.FechaEstimadaSecado;
                        diasParto = activo.DiasRestantesParto;

                        if (diasParto <= 0) estado = "Parto Cumplido";
                        else if (diasParto <= 30) estado = "Próxima a Parto";
                        else if (hoyLocal >= activo.FechaEstimadaSecado) estado = "En Secado";
                        else estado = "En Gestación";
                    }
                    else if (ZootecniaHelper.EsServicioOGestacion((e.TipoEvento ?? string.Empty).ToLowerInvariant().Trim()))
                    {
                        estado = "Ciclo Cerrado";
                    }

                    string? toroArete = null;
                    if (e.ToroId.HasValue && torosDict.TryGetValue(e.ToroId.Value, out var tArete))
                    {
                        toroArete = tArete;
                    }

                    return new EventoReproductivoDto
                    {
                        Id = e.Id,
                        AnimalId = e.AnimalId,
                        ToroId = e.ToroId,
                        VacaArete = e.Animal?.Identificacion ?? "S/N",
                        FincaNombre = e.Animal?.Finca?.Nombre ?? "Finca",
                        TipoEvento = e.TipoEvento ?? "",
                        FechaEvento = e.FechaEvento,
                        ToroArete = toroArete,
                        Observaciones = e.Observaciones,
                        ProyeccionParto = fParto,
                        ProyeccionSecado = fSecado,
                        DiasParaParto = diasParto,
                        EstadoReproductivo = estado
                    };
                }).ToList();

                var culturaEs = new System.Globalization.CultureInfo("es-NI");
                var baseMes = new DateTime(hoyLocal.Year, hoyLocal.Month, 1);
                for (int i = 0; i < 9; i++)
                {
                    var m = baseMes.AddMonths(i);
                    string key = $"{m.Year:D4}-{m.Month:D2}";
                    PartosProyectadosMesKeys.Add(key);
                    PartosProyectadosMesLabels.Add(m.ToString("MMM yy", culturaEs));
                    PartosProyectadosMesCounts.Add(Eventos.Count(ev =>
                        ev.ProyeccionParto.HasValue &&
                        ev.ProyeccionParto.Value.Year == m.Year &&
                        ev.ProyeccionParto.Value.Month == m.Month &&
                        ev.EstadoReproductivo != "Ciclo Cerrado" &&
                        ev.EstadoReproductivo != "Registrado"));
                }

                EstadosReproCounts = new List<int>
                {
                    Eventos.Count(ev => ev.EstadoReproductivo == "Próxima a Parto"),
                    Eventos.Count(ev => ev.EstadoReproductivo == "En Secado"),
                    Eventos.Count(ev => ev.EstadoReproductivo == "En Gestación"),
                    Eventos.Count(ev => ev.EstadoReproductivo != "Próxima a Parto" && ev.EstadoReproductivo != "En Secado" && ev.EstadoReproductivo != "En Gestación")
                };

                var tiposAgrupados = Eventos
                    .GroupBy(ev => string.IsNullOrWhiteSpace(ev.TipoEvento) ? "Otro" : ev.TipoEvento)
                    .OrderByDescending(g => g.Count())
                    .ToList();
                TiposEventoLabels = tiposAgrupados.Select(g => g.Key).ToList();
                TiposEventoCounts = tiposAgrupados.Select(g => g.Count()).ToList();
            }
            catch (Exception ex)
            {
                Console.WriteLine($"[ERROR REPRODUCCION]: {ex.Message}");
            }
        }

        private static readonly HashSet<string> TiposEventoPermitidos = new(StringComparer.OrdinalIgnoreCase)
        {
            "Inseminación", "Monta", "Preñez", "Celo", "Parto", "Aborto"
        };

        public async Task<IActionResult> OnPostCreateEventAsync()
        {
            if (!User.IsInRole("Administrador")) return Forbid();

            if (!ModelState.IsValid)
            {
                await OnGetAsync();
                ReopenModalId = "event-modal";
                TempData["ErrorMessage"] = "Por favor complete todos los campos requeridos.";
                return Page();
            }

            var tipoEvento = string.IsNullOrWhiteSpace(Input.TipoEvento) ? "" : Input.TipoEvento.Trim();
            if (!TiposEventoPermitidos.Contains(tipoEvento))
            {
                await OnGetAsync();
                ReopenModalId = "event-modal";
                TempData["ErrorMessage"] = "Tipo de evento reproductivo inválido.";
                return Page();
            }

            if (Input.FechaEvento.Date > ZootecniaHelper.HoyNicaragua())
            {
                await OnGetAsync();
                ReopenModalId = "event-modal";
                TempData["ErrorMessage"] = "La fecha del evento reproductivo no puede ser futura.";
                return Page();
            }

            var vaca = await _context.Animales
                .AsNoTracking()
                .FirstOrDefaultAsync(a => a.Id == Input.AnimalId && !a.IsDeleted);

            if (vaca == null || vaca.Sexo != SexoAnimal.Hembra)
            {
                await OnGetAsync();
                ReopenModalId = "event-modal";
                TempData["ErrorMessage"] = "Debe seleccionar una hembra activa del padrón.";
                return Page();
            }

            if (Input.ToroId.HasValue && Input.ToroId.Value != Guid.Empty)
            {
                bool toroValido = await _context.Animales
                    .AnyAsync(a => a.Id == Input.ToroId.Value && a.Sexo == SexoAnimal.Macho && !a.IsDeleted);
                if (!toroValido)
                {
                    await OnGetAsync();
                    ReopenModalId = "event-modal";
                    TempData["ErrorMessage"] = "El semental seleccionado no es un macho activo del padrón.";
                    return Page();
                }
            }

            var nuevo = new RegistroReproductivo
            {
                AnimalId = Input.AnimalId,
                TipoEvento = tipoEvento,
                FechaEvento = Input.FechaEvento.Date,
                ToroId = Input.ToroId,
                Observaciones = Input.Observaciones?.Trim(),
                CreatedAt = DateTime.UtcNow,
                UpdatedAt = DateTime.UtcNow
            };

            _context.RegistrosReproductivos.Add(nuevo);
            await _context.SaveChangesAsync();

            TempData["SuccessMessage"] = "Evento reproductivo registrado correctamente.";
            return RedirectToPage("/Reproduction/Index");
        }

        public async Task<IActionResult> OnPostEditEventAsync([FromForm] Guid id, [FromForm] string tipoEvento, [FromForm] DateTime fechaEvento, [FromForm] Guid? toroId, [FromForm] string? observaciones)
        {
            if (!User.IsInRole("Administrador")) return Forbid();

            var evento = await _context.RegistrosReproductivos.FirstOrDefaultAsync(r => r.Id == id && !r.IsDeleted);
            if (evento == null)
            {
                TempData["ErrorMessage"] = "Evento reproductivo no encontrado.";
                return RedirectToPage("/Reproduction/Index");
            }

            var tipoNorm = string.IsNullOrWhiteSpace(tipoEvento) ? "" : tipoEvento.Trim();
            if (!TiposEventoPermitidos.Contains(tipoNorm))
            {
                TempData["ErrorMessage"] = "Tipo de evento reproductivo inválido.";
                return RedirectToPage("/Reproduction/Index");
            }

            if (fechaEvento.Date > ZootecniaHelper.HoyNicaragua())
            {
                TempData["ErrorMessage"] = "La fecha del evento reproductivo no puede ser futura.";
                return RedirectToPage("/Reproduction/Index");
            }

            Guid? toroValidoId = null;
            if (toroId.HasValue && toroId.Value != Guid.Empty)
            {
                bool existeToro = await _context.Animales.AnyAsync(a => a.Id == toroId.Value && a.Sexo == SexoAnimal.Macho && !a.IsDeleted);
                if (!existeToro)
                {
                    TempData["ErrorMessage"] = "El semental seleccionado no es un macho activo.";
                    return RedirectToPage("/Reproduction/Index");
                }
                toroValidoId = toroId.Value;
            }

            evento.TipoEvento = tipoNorm;
            evento.FechaEvento = fechaEvento.Date;
            evento.ToroId = toroValidoId;
            evento.Observaciones = string.IsNullOrWhiteSpace(observaciones) ? null : observaciones.Trim();
            evento.UpdatedAt = DateTime.UtcNow;

            await _context.SaveChangesAsync();
            TempData["SuccessMessage"] = "Evento reproductivo actualizado correctamente.";
            return RedirectToPage("/Reproduction/Index");
        }

        public async Task<IActionResult> OnPostDeleteEventAsync(Guid id)
        {
            if (!User.IsInRole("Administrador")) return Forbid();

            var evento = await _context.RegistrosReproductivos.FirstOrDefaultAsync(r => r.Id == id && !r.IsDeleted);
            if (evento == null)
            {
                TempData["ErrorMessage"] = "Evento reproductivo no encontrado.";
                return RedirectToPage("/Reproduction/Index");
            }

            evento.IsDeleted = true;
            evento.UpdatedAt = DateTime.UtcNow;
            await _context.SaveChangesAsync();

            TempData["SuccessMessage"] = "Evento reproductivo eliminado del historial activo.";
            return RedirectToPage("/Reproduction/Index");
        }

        public async Task<IActionResult> OnGetExportCsvAsync()
        {
            await OnGetAsync();

            var sb = new StringBuilder();
            sb.AppendLine("Vaca_Arete,Finca,Tipo_Evento,Fecha_Evento,Toro_Semental,Proyeccion_Parto,Proyeccion_Secado,Estado,Observaciones");
            foreach (var e in Eventos)
            {
                sb.AppendLine($"{WebUiHelpers.EscapeCsv(e.VacaArete)},{WebUiHelpers.EscapeCsv(e.FincaNombre)},{WebUiHelpers.EscapeCsv(e.TipoEvento)},{e.FechaEvento:yyyy-MM-dd},{WebUiHelpers.EscapeCsv(e.ToroArete ?? "N/A")},{(e.ProyeccionParto.HasValue ? e.ProyeccionParto.Value.ToString("yyyy-MM-dd") : "")},{(e.ProyeccionSecado.HasValue ? e.ProyeccionSecado.Value.ToString("yyyy-MM-dd") : "")},{WebUiHelpers.EscapeCsv(e.EstadoReproductivo)},{WebUiHelpers.EscapeCsv(e.Observaciones)}");
            }

            var bytes = Encoding.UTF8.GetPreamble().Concat(Encoding.UTF8.GetBytes(sb.ToString())).ToArray();
            return File(bytes, "text/csv", $"reproduccion_bovina_{ZootecniaHelper.AhoraNicaragua():yyyyMMdd_HHmm}.csv");
        }
    }
}
