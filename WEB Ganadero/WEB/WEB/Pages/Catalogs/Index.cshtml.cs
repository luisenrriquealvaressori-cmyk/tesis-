using System.ComponentModel.DataAnnotations;
using API.Data;
using API.Models;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.RazorPages;
using Microsoft.EntityFrameworkCore;

namespace WEB.Pages.Catalogs
{
    public class IndexModel : PageModel
    {
        private readonly AgroDbContext _context;

        public IndexModel(AgroDbContext context)
        {
            _context = context;
        }

        public List<Enfermedad> Enfermedades { get; set; } = new();
        public List<Medicamento> Medicamentos { get; set; } = new();
        public List<Raza> Razas { get; set; } = new();

        public int TotalRazas { get; set; }
        public int TotalEnfermedades { get; set; }
        public int TotalMedicamentos { get; set; }

        [BindProperty(SupportsGet = true)]
        public string ActiveTab { get; set; } = "razas";

        // Modelos de entrada sin [BindProperty] global para evitar colisión de validación entre las 3 pestañas
        public NuevaEnfermedadInput EnfermedadInput { get; set; } = new();
        public NuevoMedicamentoInput MedicamentoInput { get; set; } = new();
        public NuevaRazaInput RazaInput { get; set; } = new();

        public class NuevaEnfermedadInput
        {
            [Required(ErrorMessage = "Nombre requerido")]
            public string Nombre { get; set; } = "";

            public string? Descripcion { get; set; }

            public bool NotificacionObligatoria { get; set; }
        }

        public class NuevoMedicamentoInput
        {
            [Required(ErrorMessage = "Nombre comercial requerido")]
            public string NombreComercial { get; set; } = "";

            public string? PrincipioActivo { get; set; }
            public string? ViaAdministracion { get; set; }

            [Required(ErrorMessage = "Días de retiro requeridos")]
            [Range(0, 365, ErrorMessage = "Días entre 0 y 365")]
            public int DiasRetiroLeche { get; set; }
        }

        public class NuevaRazaInput
        {
            [Required(ErrorMessage = "Nombre de raza requerido")]
            public string Nombre { get; set; } = "";

            [Required(ErrorMessage = "Origen genético requerido")]
            public string OrigenGenetico { get; set; } = "";

            public PropositoRaza Proposito { get; set; } = PropositoRaza.Doble;
            public string? Descripcion { get; set; }
        }

        private static string NormalizeTab(string? tab)
        {
            return tab?.Trim().ToLowerInvariant() switch
            {
                "enfermedades" => "enfermedades",
                "medicamentos" => "medicamentos",
                _ => "razas"
            };
        }

        public async Task OnGetAsync()
        {
            ActiveTab = NormalizeTab(ActiveTab);

            if (ActiveTab == "enfermedades")
            {
                Enfermedades = await _context.Enfermedades
                    .Include(e => e.EnfermedadSintomas)
                        .ThenInclude(es => es.Sintoma)
                    .OrderBy(e => e.Nombre)
                    .AsSplitQuery()
                    .AsNoTracking()
                    .ToListAsync();

                TotalEnfermedades = Enfermedades.Count;
                TotalRazas = await _context.Razas.CountAsync();
                TotalMedicamentos = await _context.Medicamentos.CountAsync();
            }
            else if (ActiveTab == "medicamentos")
            {
                Medicamentos = await _context.Medicamentos
                    .OrderBy(m => m.NombreComercial)
                    .AsNoTracking()
                    .ToListAsync();

                TotalMedicamentos = Medicamentos.Count;
                TotalRazas = await _context.Razas.CountAsync();
                TotalEnfermedades = await _context.Enfermedades.CountAsync();
            }
            else
            {
                Razas = await _context.Razas
                    .OrderBy(r => r.Nombre)
                    .AsNoTracking()
                    .ToListAsync();

                TotalRazas = Razas.Count;
                TotalEnfermedades = await _context.Enfermedades.CountAsync();
                TotalMedicamentos = await _context.Medicamentos.CountAsync();
            }
        }

        public async Task<IActionResult> OnPostCreateMedicamentoAsync([FromForm] NuevoMedicamentoInput input)
        {
            if (!User.IsInRole("Administrador")) return Forbid();

            if (!ModelState.IsValid)
            {
                ActiveTab = "medicamentos";
                await OnGetAsync();
                TempData["ErrorMessage"] = "Datos inválidos para el medicamento.";
                return Page();
            }

            var nombreTrim = input.NombreComercial.Trim();
            if (await _context.Medicamentos.AnyAsync(m => m.NombreComercial.ToLower() == nombreTrim.ToLower()))
            {
                ActiveTab = "medicamentos";
                await OnGetAsync();
                TempData["ErrorMessage"] = $"Ya existe un medicamento registrado con el nombre '{nombreTrim}'.";
                return Page();
            }

            var med = new Medicamento
            {
                NombreComercial = nombreTrim,
                PrincipioActivo = input.PrincipioActivo?.Trim(),
                ViaAdministracion = input.ViaAdministracion?.Trim(),
                DiasRetiroLeche = input.DiasRetiroLeche
            };

            _context.Medicamentos.Add(med);
            await _context.SaveChangesAsync();

            TempData["SuccessMessage"] = $"Medicamento '{med.NombreComercial}' agregado con éxito.";
            return RedirectToPage("/Catalogs/Index", new { ActiveTab = "medicamentos" });
        }

        public async Task<IActionResult> OnPostEditMedicamentoAsync([FromForm] Guid id, [FromForm] NuevoMedicamentoInput input)
        {
            if (!User.IsInRole("Administrador")) return Forbid();

            if (!ModelState.IsValid)
            {
                ActiveTab = "medicamentos";
                await OnGetAsync();
                TempData["ErrorMessage"] = "Datos inválidos al actualizar el medicamento.";
                return Page();
            }

            var med = await _context.Medicamentos.FirstOrDefaultAsync(m => m.Id == id);
            if (med == null)
            {
                TempData["ErrorMessage"] = "Medicamento no encontrado.";
                return RedirectToPage("/Catalogs/Index", new { ActiveTab = "medicamentos" });
            }

            var nombreTrim = input.NombreComercial.Trim();
            if (await _context.Medicamentos.AnyAsync(m => m.Id != id && m.NombreComercial.ToLower() == nombreTrim.ToLower()))
            {
                ActiveTab = "medicamentos";
                await OnGetAsync();
                TempData["ErrorMessage"] = $"Ya existe otro medicamento llamado '{nombreTrim}'.";
                return Page();
            }

            med.NombreComercial = nombreTrim;
            med.PrincipioActivo = input.PrincipioActivo?.Trim();
            med.ViaAdministracion = input.ViaAdministracion?.Trim();
            med.DiasRetiroLeche = input.DiasRetiroLeche;

            await _context.SaveChangesAsync();
            TempData["SuccessMessage"] = $"Medicamento '{med.NombreComercial}' actualizado.";
            return RedirectToPage("/Catalogs/Index", new { ActiveTab = "medicamentos" });
        }

        public async Task<IActionResult> OnPostCreateEnfermedadAsync([FromForm] NuevaEnfermedadInput input)
        {
            if (!User.IsInRole("Administrador")) return Forbid();

            if (!ModelState.IsValid)
            {
                ActiveTab = "enfermedades";
                await OnGetAsync();
                TempData["ErrorMessage"] = "Datos inválidos para la enfermedad.";
                return Page();
            }

            var nombreTrim = input.Nombre.Trim();
            if (await _context.Enfermedades.AnyAsync(e => e.Nombre.ToLower() == nombreTrim.ToLower()))
            {
                ActiveTab = "enfermedades";
                await OnGetAsync();
                TempData["ErrorMessage"] = $"Ya existe una patología registrada como '{nombreTrim}'.";
                return Page();
            }

            var enf = new Enfermedad
            {
                Nombre = nombreTrim,
                Descripcion = string.IsNullOrWhiteSpace(input.Descripcion) ? "" : input.Descripcion.Trim(),
                NotificacionObligatoria = input.NotificacionObligatoria
            };

            _context.Enfermedades.Add(enf);
            await _context.SaveChangesAsync();

            TempData["SuccessMessage"] = $"Enfermedad '{enf.Nombre}' registrada exitosamente.";
            return RedirectToPage("/Catalogs/Index", new { ActiveTab = "enfermedades" });
        }

        public async Task<IActionResult> OnPostEditEnfermedadAsync([FromForm] Guid id, [FromForm] NuevaEnfermedadInput input)
        {
            if (!User.IsInRole("Administrador")) return Forbid();

            if (!ModelState.IsValid)
            {
                ActiveTab = "enfermedades";
                await OnGetAsync();
                TempData["ErrorMessage"] = "Datos inválidos al actualizar la enfermedad.";
                return Page();
            }

            var enf = await _context.Enfermedades.FirstOrDefaultAsync(e => e.Id == id);
            if (enf == null)
            {
                TempData["ErrorMessage"] = "Enfermedad no encontrada.";
                return RedirectToPage("/Catalogs/Index", new { ActiveTab = "enfermedades" });
            }

            var nombreTrim = input.Nombre.Trim();
            if (await _context.Enfermedades.AnyAsync(e => e.Id != id && e.Nombre.ToLower() == nombreTrim.ToLower()))
            {
                ActiveTab = "enfermedades";
                await OnGetAsync();
                TempData["ErrorMessage"] = $"Ya existe otra patología llamada '{nombreTrim}'.";
                return Page();
            }

            enf.Nombre = nombreTrim;
            enf.Descripcion = string.IsNullOrWhiteSpace(input.Descripcion) ? "" : input.Descripcion.Trim();
            enf.NotificacionObligatoria = input.NotificacionObligatoria;

            await _context.SaveChangesAsync();
            TempData["SuccessMessage"] = $"Enfermedad '{enf.Nombre}' actualizada.";
            return RedirectToPage("/Catalogs/Index", new { ActiveTab = "enfermedades" });
        }

        public async Task<IActionResult> OnPostCreateRazaAsync([FromForm] NuevaRazaInput input)
        {
            if (!User.IsInRole("Administrador")) return Forbid();

            if (!ModelState.IsValid || !Enum.IsDefined(typeof(PropositoRaza), input.Proposito))
            {
                ActiveTab = "razas";
                await OnGetAsync();
                TempData["ErrorMessage"] = "Datos inválidos para la raza.";
                return Page();
            }

            var nombreTrim = input.Nombre.Trim();
            if (await _context.Razas.AnyAsync(r => r.Nombre.ToLower() == nombreTrim.ToLower()))
            {
                ActiveTab = "razas";
                await OnGetAsync();
                TempData["ErrorMessage"] = $"Ya existe una raza registrada con el nombre '{nombreTrim}'.";
                return Page();
            }

            var raza = new Raza
            {
                Nombre = nombreTrim,
                OrigenGenetico = input.OrigenGenetico.Trim(),
                Proposito = input.Proposito,
                Descripcion = string.IsNullOrWhiteSpace(input.Descripcion) ? null : input.Descripcion.Trim()
            };

            _context.Razas.Add(raza);
            await _context.SaveChangesAsync();

            TempData["SuccessMessage"] = $"Raza bovina '{raza.Nombre}' registrada correctamente.";
            return RedirectToPage("/Catalogs/Index", new { ActiveTab = "razas" });
        }

        public async Task<IActionResult> OnPostEditRazaAsync([FromForm] Guid id, [FromForm] NuevaRazaInput input)
        {
            if (!User.IsInRole("Administrador")) return Forbid();

            if (!ModelState.IsValid || !Enum.IsDefined(typeof(PropositoRaza), input.Proposito))
            {
                ActiveTab = "razas";
                await OnGetAsync();
                TempData["ErrorMessage"] = "Datos inválidos al actualizar la raza.";
                return Page();
            }

            var raza = await _context.Razas.FirstOrDefaultAsync(r => r.Id == id);
            if (raza == null)
            {
                TempData["ErrorMessage"] = "Raza bovina no encontrada.";
                return RedirectToPage("/Catalogs/Index", new { ActiveTab = "razas" });
            }

            var nombreTrim = input.Nombre.Trim();
            if (await _context.Razas.AnyAsync(r => r.Id != id && r.Nombre.ToLower() == nombreTrim.ToLower()))
            {
                ActiveTab = "razas";
                await OnGetAsync();
                TempData["ErrorMessage"] = $"Ya existe otra raza llamada '{nombreTrim}'.";
                return Page();
            }

            raza.Nombre = nombreTrim;
            raza.OrigenGenetico = input.OrigenGenetico.Trim();
            raza.Proposito = input.Proposito;
            raza.Descripcion = string.IsNullOrWhiteSpace(input.Descripcion) ? null : input.Descripcion.Trim();

            await _context.SaveChangesAsync();
            TempData["SuccessMessage"] = $"Raza bovina '{raza.Nombre}' actualizada.";
            return RedirectToPage("/Catalogs/Index", new { ActiveTab = "razas" });
        }

        public async Task<IActionResult> OnPostDeleteRazaAsync([FromForm] Guid id)
        {
            if (!User.IsInRole("Administrador")) return Forbid();

            var raza = await _context.Razas.FirstOrDefaultAsync(r => r.Id == id);
            if (raza == null)
            {
                TempData["ErrorMessage"] = "Raza no encontrada.";
                return RedirectToPage("/Catalogs/Index", new { ActiveTab = "razas" });
            }

            var enUso = await _context.Animales.IgnoreQueryFilters().CountAsync(a => a.RazaId == id);
            if (enUso > 0)
            {
                TempData["ErrorMessage"] = $"No se puede eliminar la raza '{raza.Nombre}' porque está asignada a {enUso} semovientes.";
                return RedirectToPage("/Catalogs/Index", new { ActiveTab = "razas" });
            }

            _context.Razas.Remove(raza);
            await _context.SaveChangesAsync();
            TempData["SuccessMessage"] = $"Raza '{raza.Nombre}' eliminada del catálogo.";
            return RedirectToPage("/Catalogs/Index", new { ActiveTab = "razas" });
        }

        public async Task<IActionResult> OnPostDeleteEnfermedadAsync([FromForm] Guid id)
        {
            if (!User.IsInRole("Administrador")) return Forbid();

            var enf = await _context.Enfermedades.Include(e => e.EnfermedadSintomas).FirstOrDefaultAsync(e => e.Id == id);
            if (enf == null)
            {
                TempData["ErrorMessage"] = "Enfermedad no encontrada.";
                return RedirectToPage("/Catalogs/Index", new { ActiveTab = "enfermedades" });
            }

            var enUso = await _context.RegistrosSalud.IgnoreQueryFilters().CountAsync(r => r.EnfermedadId == id);
            if (enUso > 0)
            {
                TempData["ErrorMessage"] = $"No se puede eliminar '{enf.Nombre}' porque aparece en {enUso} registros clínicos.";
                return RedirectToPage("/Catalogs/Index", new { ActiveTab = "enfermedades" });
            }

            if (enf.EnfermedadSintomas.Any()) _context.EnfermedadSintomas.RemoveRange(enf.EnfermedadSintomas);
            _context.Enfermedades.Remove(enf);
            await _context.SaveChangesAsync();
            TempData["SuccessMessage"] = $"Enfermedad '{enf.Nombre}' eliminada del catálogo.";
            return RedirectToPage("/Catalogs/Index", new { ActiveTab = "enfermedades" });
        }

        public async Task<IActionResult> OnPostDeleteMedicamentoAsync([FromForm] Guid id)
        {
            if (!User.IsInRole("Administrador")) return Forbid();

            var med = await _context.Medicamentos.FirstOrDefaultAsync(m => m.Id == id);
            if (med == null)
            {
                TempData["ErrorMessage"] = "Medicamento no encontrado.";
                return RedirectToPage("/Catalogs/Index", new { ActiveTab = "medicamentos" });
            }

            var enUso = await _context.Tratamientos.CountAsync(t => t.MedicamentoId == id);
            if (enUso > 0)
            {
                TempData["ErrorMessage"] = $"No se puede eliminar '{med.NombreComercial}' porque tiene {enUso} aplicaciones en tratamientos.";
                return RedirectToPage("/Catalogs/Index", new { ActiveTab = "medicamentos" });
            }

            _context.Medicamentos.Remove(med);
            await _context.SaveChangesAsync();
            TempData["SuccessMessage"] = $"Medicamento '{med.NombreComercial}' eliminado del catálogo.";
            return RedirectToPage("/Catalogs/Index", new { ActiveTab = "medicamentos" });
        }
    }
}
