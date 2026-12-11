using System.ComponentModel.DataAnnotations;
using API.Data;
using API.Models;
using API.Services;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.RazorPages;
using Microsoft.EntityFrameworkCore;

namespace WEB.Pages.Pastures
{
    public class IndexModel : PageModel
    {
        private readonly AgroDbContext _context;

        public IndexModel(AgroDbContext context)
        {
            _context = context;
        }

        [BindProperty(SupportsGet = true)]
        public Guid? FincaFilter { get; set; }

        [BindProperty(SupportsGet = true)]
        public string? EstadoFilter { get; set; }

        [BindProperty(SupportsGet = true)]
        public string? Q { get; set; }

        public List<PotreroDto> Potreros { get; set; } = new();
        public List<FincaOptionDto> FincasDisponibles { get; set; } = new();
        public double AreaTotalManzanas { get; set; }
        public double CapacidadTotalUgm { get; set; }
        public double PromedioUgmPorMz => AreaTotalManzanas > 0 ? Math.Round(CapacidadTotalUgm / AreaTotalManzanas, 2) : 0;
        public int PotrerosEnDescanso { get; set; }
        public int PotrerosListosPastoreo { get; set; }
        public int PotrerosOcupados { get; set; }

        public class FincaOptionDto
        {
            public Guid Id { get; set; }
            public string Nombre { get; set; } = "";
        }

        public class NuevoPotreroInput
        {
            [Required(ErrorMessage = "Seleccione una finca")]
            public Guid FincaId { get; set; }

            [Required(ErrorMessage = "El nombre del potrero es requerido")]
            [StringLength(120)]
            public string Nombre { get; set; } = "";

            [Required(ErrorMessage = "Indique la variedad de pasto")]
            [StringLength(120)]
            public string VariedadPasto { get; set; } = "";

            [Range(0.1, 10000, ErrorMessage = "Área entre 0.1 y 10000 manzanas")]
            public decimal AreaManzanas { get; set; } = 4.0m;

            [Range(0.1, 20, ErrorMessage = "Capacidad entre 0.1 y 20 UGM/Mz")]
            public decimal CapacidadUgmPorMz { get; set; } = 1.6m;

            [Range(1, 180, ErrorMessage = "Días de descanso entre 1 y 180")]
            public int DiasDescansoObjetivo { get; set; } = 30;

            public string EstadoInicial { get; set; } = "Listo";
        }

        public class EditarPotreroInput
        {
            [Required]
            public Guid Id { get; set; }

            [Required(ErrorMessage = "El nombre del potrero es requerido")]
            [StringLength(120)]
            public string Nombre { get; set; } = "";

            [Required(ErrorMessage = "Indique la variedad de pasto")]
            [StringLength(120)]
            public string VariedadPasto { get; set; } = "";

            [Range(0.1, 10000, ErrorMessage = "Área entre 0.1 y 10000 manzanas")]
            public decimal AreaManzanas { get; set; }

            [Range(0.1, 20, ErrorMessage = "Capacidad entre 0.1 y 20 UGM/Mz")]
            public decimal CapacidadUgmPorMz { get; set; }

            [Range(1, 180, ErrorMessage = "Días de descanso entre 1 y 180")]
            public int DiasDescansoObjetivo { get; set; }
        }

        public class PotreroDto
        {
            public Guid Id { get; set; }
            public Guid FincaId { get; set; }
            public string Nombre { get; set; } = "";
            public string Finca { get; set; } = "";
            public string VariedadPasto { get; set; } = "";
            public double AreaManzanas { get; set; }
            public double CapacidadUgmPorMz { get; set; }
            public int DiasDescansoObjetivo { get; set; }
            public double CapacidadMaximaUGM { get; set; }
            public int DiasOcupacionActual { get; set; }
            public int DiasDescansoRestantes { get; set; }
            public string EstadoRotacion { get; set; } = "Listo para Pastoreo";
            public string EstadoCodigo { get; set; } = "Listo";
            public string SemaforoColor { get; set; } = "emerald";
            public double PorcentajeRecuperacion { get; set; }
        }

        public async Task OnGetAsync()
        {
            var hoyLocal = ZootecniaHelper.HoyNicaragua();

            FincasDisponibles = await _context.Fincas
                .Where(f => !f.IsDeleted)
                .OrderBy(f => f.Nombre)
                .Select(f => new FincaOptionDto { Id = f.Id, Nombre = f.Nombre })
                .AsNoTracking()
                .ToListAsync();

            var query = _context.Potreros
                .Include(p => p.Finca)
                .Where(p => !p.IsDeleted && p.Finca != null && !p.Finca.IsDeleted);

            if (FincaFilter.HasValue && FincaFilter.Value != Guid.Empty)
            {
                query = query.Where(p => p.FincaId == FincaFilter.Value);
            }

            var potrerosDb = await query
                .OrderBy(p => p.Finca!.Nombre)
                .ThenBy(p => p.Nombre)
                .AsNoTracking()
                .ToListAsync();

            Potreros = potrerosDb.Select(p =>
            {
                var fechaCambioLocal = ZootecniaHelper.ConvertirANicaragua(p.FechaUltimoCambioEstado).Date;
                int diasTranscurridos = Math.Max(0, (hoyLocal - fechaCambioLocal).Days);
                double capUGM = Math.Round((double)(p.AreaManzanas * p.CapacidadUgmPorMz), 1);

                string estadoRaw = (p.EstadoRotacion ?? "Listo").Trim();
                int diasOcupacion = 0;
                int diasDescansoRest = 0;
                string estadoEtiqueta;
                string semaforo;
                double pctRecuperacion;

                if (string.Equals(estadoRaw, "Ocupado", StringComparison.OrdinalIgnoreCase))
                {
                    estadoEtiqueta = "Ocupado";
                    estadoRaw = "Ocupado";
                    semaforo = "blue";
                    diasOcupacion = diasTranscurridos;
                    pctRecuperacion = 100;
                }
                else if (string.Equals(estadoRaw, "En Descanso", StringComparison.OrdinalIgnoreCase))
                {
                    int objetivo = Math.Max(1, p.DiasDescansoObjetivo);
                    diasDescansoRest = Math.Max(0, objetivo - diasTranscurridos);
                    if (diasDescansoRest == 0)
                    {
                        estadoEtiqueta = "Listo para Pastoreo";
                        estadoRaw = "Listo";
                        semaforo = "emerald";
                        pctRecuperacion = 100;
                    }
                    else
                    {
                        estadoEtiqueta = "En Descanso";
                        estadoRaw = "En Descanso";
                        semaforo = "amber";
                        pctRecuperacion = Math.Min(99, Math.Round((double)diasTranscurridos * 100.0 / objetivo, 0));
                    }
                }
                else
                {
                    estadoEtiqueta = "Listo para Pastoreo";
                    estadoRaw = "Listo";
                    semaforo = "emerald";
                    pctRecuperacion = 100;
                }

                return new PotreroDto
                {
                    Id = p.Id,
                    FincaId = p.FincaId,
                    Nombre = p.Nombre,
                    Finca = p.Finca?.Nombre ?? "Finca",
                    VariedadPasto = p.VariedadPasto,
                    AreaManzanas = (double)Math.Round(p.AreaManzanas, 1),
                    CapacidadUgmPorMz = (double)Math.Round(p.CapacidadUgmPorMz, 2),
                    DiasDescansoObjetivo = p.DiasDescansoObjetivo,
                    CapacidadMaximaUGM = capUGM,
                    DiasOcupacionActual = diasOcupacion,
                    DiasDescansoRestantes = diasDescansoRest,
                    EstadoRotacion = estadoEtiqueta,
                    EstadoCodigo = estadoRaw,
                    SemaforoColor = semaforo,
                    PorcentajeRecuperacion = pctRecuperacion
                };
            }).ToList();

            if (!string.IsNullOrWhiteSpace(EstadoFilter) && EstadoFilter != "Todos")
            {
                Potreros = Potreros
                    .Where(p => string.Equals(p.EstadoCodigo, EstadoFilter, StringComparison.OrdinalIgnoreCase))
                    .ToList();
            }

            if (!string.IsNullOrWhiteSpace(Q))
            {
                var qTerm = Q.Trim();
                Potreros = Potreros
                    .Where(p =>
                        p.Nombre.Contains(qTerm, StringComparison.OrdinalIgnoreCase) ||
                        p.VariedadPasto.Contains(qTerm, StringComparison.OrdinalIgnoreCase) ||
                        p.Finca.Contains(qTerm, StringComparison.OrdinalIgnoreCase))
                    .ToList();
            }

            AreaTotalManzanas = Math.Round(Potreros.Sum(p => p.AreaManzanas), 1);
            CapacidadTotalUgm = Math.Round(Potreros.Sum(p => p.CapacidadMaximaUGM), 1);
            PotrerosEnDescanso = Potreros.Count(p => p.EstadoRotacion == "En Descanso");
            PotrerosListosPastoreo = Potreros.Count(p => p.EstadoRotacion == "Listo para Pastoreo");
            PotrerosOcupados = Potreros.Count(p => p.EstadoRotacion == "Ocupado");
        }

        public async Task<IActionResult> OnPostCreateAsync([FromForm] NuevoPotreroInput input)
        {
            if (!User.IsInRole("Administrador")) return Forbid();

            if (!ModelState.IsValid)
            {
                TempData["ErrorMessage"] = "Completa los datos válidos para registrar el potrero.";
                return RedirectToPage("/Pastures/Index", new { FincaFilter, EstadoFilter, Q });
            }

            bool fincaExiste = await _context.Fincas.AnyAsync(f => f.Id == input.FincaId && !f.IsDeleted);
            if (!fincaExiste)
            {
                TempData["ErrorMessage"] = "La finca seleccionada no existe o fue eliminada.";
                return RedirectToPage("/Pastures/Index");
            }

            var nombreNorm = input.Nombre.Trim().ToLower();
            bool duplicado = await _context.Potreros.AnyAsync(p => !p.IsDeleted && p.FincaId == input.FincaId && p.Nombre.ToLower() == nombreNorm);
            if (duplicado)
            {
                TempData["ErrorMessage"] = $"Ya existe un potrero activo llamado '{input.Nombre.Trim()}' en esta finca.";
                return RedirectToPage("/Pastures/Index", new { FincaFilter = input.FincaId, EstadoFilter, Q });
            }

            string estado = input.EstadoInicial is "Ocupado" or "En Descanso" ? input.EstadoInicial : "Listo";
            var ahoraUtc = DateTime.UtcNow;

            var nuevo = new Potrero
            {
                Id = Guid.NewGuid(),
                FincaId = input.FincaId,
                Nombre = input.Nombre.Trim(),
                VariedadPasto = input.VariedadPasto.Trim(),
                AreaManzanas = Math.Round(input.AreaManzanas, 2),
                CapacidadUgmPorMz = Math.Round(input.CapacidadUgmPorMz, 2),
                DiasDescansoObjetivo = input.DiasDescansoObjetivo,
                EstadoRotacion = estado,
                FechaUltimoCambioEstado = ahoraUtc,
                CreatedAt = ahoraUtc,
                UpdatedAt = ahoraUtc
            };

            _context.Potreros.Add(nuevo);
            await _context.SaveChangesAsync();

            TempData["SuccessMessage"] = $"Potrero '{nuevo.Nombre}' registrado correctamente.";
            return RedirectToPage("/Pastures/Index", new { FincaFilter = input.FincaId });
        }

        public async Task<IActionResult> OnPostUpdateAsync([FromForm] EditarPotreroInput input)
        {
            if (!User.IsInRole("Administrador")) return Forbid();

            if (!ModelState.IsValid)
            {
                TempData["ErrorMessage"] = "Verifique los valores numéricos y campos requeridos del potrero.";
                return RedirectToPage("/Pastures/Index", new { FincaFilter, EstadoFilter, Q });
            }

            var potrero = await _context.Potreros.FirstOrDefaultAsync(p => p.Id == input.Id && !p.IsDeleted);
            if (potrero == null)
            {
                TempData["ErrorMessage"] = "Potrero no encontrado.";
                return RedirectToPage("/Pastures/Index", new { FincaFilter, EstadoFilter, Q });
            }

            var nombreNorm = input.Nombre.Trim().ToLower();
            bool duplicado = await _context.Potreros.AnyAsync(p => !p.IsDeleted && p.FincaId == potrero.FincaId && p.Id != potrero.Id && p.Nombre.ToLower() == nombreNorm);
            if (duplicado)
            {
                TempData["ErrorMessage"] = $"Ya existe otro potrero activo llamado '{input.Nombre.Trim()}' en esa finca.";
                return RedirectToPage("/Pastures/Index", new { FincaFilter, EstadoFilter, Q });
            }

            potrero.Nombre = input.Nombre.Trim();
            potrero.VariedadPasto = input.VariedadPasto.Trim();
            potrero.AreaManzanas = Math.Round(input.AreaManzanas, 2);
            potrero.CapacidadUgmPorMz = Math.Round(input.CapacidadUgmPorMz, 2);
            potrero.DiasDescansoObjetivo = input.DiasDescansoObjetivo;
            potrero.UpdatedAt = DateTime.UtcNow;

            await _context.SaveChangesAsync();

            TempData["SuccessMessage"] = $"Potrero '{potrero.Nombre}' actualizado correctamente.";
            return RedirectToPage("/Pastures/Index", new { FincaFilter, EstadoFilter, Q });
        }

        public async Task<IActionResult> OnPostRotateAsync(Guid id, string nuevoEstado)
        {
            if (!User.IsInRole("Administrador")) return Forbid();

            if (nuevoEstado is not ("Ocupado" or "En Descanso" or "Listo"))
            {
                TempData["ErrorMessage"] = "Estado de rotación inválido.";
                return RedirectToPage("/Pastures/Index", new { FincaFilter, EstadoFilter, Q });
            }

            var potrero = await _context.Potreros.FirstOrDefaultAsync(p => p.Id == id && !p.IsDeleted);
            if (potrero == null)
            {
                TempData["ErrorMessage"] = "Potrero no encontrado.";
                return RedirectToPage("/Pastures/Index", new { FincaFilter, EstadoFilter, Q });
            }

            var ahoraUtc = DateTime.UtcNow;
            potrero.EstadoRotacion = nuevoEstado;
            potrero.FechaUltimoCambioEstado = ahoraUtc;
            potrero.UpdatedAt = ahoraUtc;
            await _context.SaveChangesAsync();

            TempData["SuccessMessage"] = $"Rotación de '{potrero.Nombre}' actualizada a '{nuevoEstado}'.";
            return RedirectToPage("/Pastures/Index", new { FincaFilter, EstadoFilter, Q });
        }

        public async Task<IActionResult> OnPostDeleteAsync(Guid id)
        {
            if (!User.IsInRole("Administrador")) return Forbid();

            var potrero = await _context.Potreros.FirstOrDefaultAsync(p => p.Id == id && !p.IsDeleted);
            if (potrero == null)
            {
                TempData["ErrorMessage"] = "Potrero no encontrado.";
                return RedirectToPage("/Pastures/Index", new { FincaFilter, EstadoFilter, Q });
            }

            potrero.IsDeleted = true;
            potrero.UpdatedAt = DateTime.UtcNow;
            await _context.SaveChangesAsync();

            TempData["SuccessMessage"] = $"Potrero '{potrero.Nombre}' eliminado del catálogo activo.";
            return RedirectToPage("/Pastures/Index", new { FincaFilter, EstadoFilter, Q });
        }
    }
}
