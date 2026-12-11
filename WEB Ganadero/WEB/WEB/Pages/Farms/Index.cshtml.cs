using System.ComponentModel.DataAnnotations;
using System.Globalization;
using System.Text;
using API.Data;
using API.Models;
using API.Services;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.RazorPages;
using Microsoft.EntityFrameworkCore;

namespace WEB.Pages.Farms
{
    public class IndexModel : PageModel
    {
        private readonly AgroDbContext _context;

        private static readonly string[] MunicipiosOficialesChinandega =
        [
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
        ];

        public IndexModel(AgroDbContext context)
        {
            _context = context;
        }

        [BindProperty(SupportsGet = true)]
        public string? Municipio { get; set; }

        public List<FincaMapDto> Fincas { get; set; } = new();
        public List<string> Municipios { get; set; } = new();
        public List<MunicipioResumenDto> MunicipiosResumen { get; set; } = new();
        public List<OptionDto> GanaderosOpciones { get; set; } = new();
        public List<OptionDto> MunicipiosOpciones { get; set; } = new();
        public int TotalFincas { get; set; }
        public int TotalGanado { get; set; }
        public int MunicipiosConCobertura { get; set; }

        public class OptionDto
        {
            public Guid Id { get; set; }
            public string Label { get; set; } = "";
        }

        public class FincaFormInput
        {
            [Required(ErrorMessage = "El nombre de la finca es requerido")]
            [StringLength(120)]
            public string Nombre { get; set; } = "";

            [Required]
            public Guid UsuarioAppId { get; set; }

            [Required]
            public Guid MunicipioId { get; set; }

            [Required(ErrorMessage = "La comarca es requerida")]
            [StringLength(120)]
            public string Comarca { get; set; } = "";

            [Range(-90, 90)]
            public double Latitud { get; set; } = 12.63;

            [Range(-180, 180)]
            public double Longitud { get; set; } = -87.13;
        }

        public class FincaMapDto
        {
            public Guid Id { get; set; }
            public Guid UsuarioAppId { get; set; }
            public Guid MunicipioId { get; set; }
            public string Nombre { get; set; } = "";
            public string Ganadero { get; set; } = "";
            public string Telefono { get; set; } = "";
            public string Municipio { get; set; } = "";
            public string Departamento { get; set; } = "Chinandega";
            public string Comarca { get; set; } = "";
            public double Latitud { get; set; }
            public double Longitud { get; set; }
            public bool TieneGpsReal { get; set; }
            public int TotalAnimales { get; set; }
            public double TotalUGM { get; set; }
            public bool TieneAlertaMedica { get; set; }
            public string EstadoSanitario { get; set; } = "Conforme";
        }

        public class MunicipioResumenDto
        {
            public string Nombre { get; set; } = "";
            public string Departamento { get; set; } = "Chinandega";
            public int TotalFincas { get; set; }
            public int TotalAnimales { get; set; }
            public double TotalUGM { get; set; }
            public bool TieneAlerta { get; set; }
        }

        public async Task OnGetAsync()
        {
            var ahoraLocal = ZootecniaHelper.AhoraNicaragua();
            var hoyLocal = ahoraLocal.Date;
            var hace120DiasLocal = hoyLocal.AddDays(-120);

            // Alertas médicas activas por retiro
            var tratamientos = await _context.Tratamientos
                .Include(t => t.Medicamento)
                .Include(t => t.RegistroSalud)
                    .ThenInclude(r => r!.Animal)
                .Where(t => t.Medicamento != null &&
                            t.Medicamento.DiasRetiroLeche > 0 &&
                            t.RegistroSalud != null &&
                            !t.RegistroSalud.IsDeleted &&
                            t.RegistroSalud.FechaDeteccion >= hace120DiasLocal)
                .AsNoTracking()
                .ToListAsync();

            var retirosActivos = ZootecniaHelper.EvaluarRetirosActivos(tratamientos, hoyLocal);
            var fincasConAlerta = retirosActivos.Values
                .Select(r => r.FincaId)
                .Where(id => id != Guid.Empty)
                .ToHashSet();

            var pesosRecientes = await _context.Pesajes
                .Where(p => !p.IsDeleted)
                .GroupBy(p => p.AnimalId)
                .Select(g => new
                {
                    AnimalId = g.Key,
                    PesoKg = g.OrderByDescending(x => x.FechaPesaje).Select(x => x.PesoKg).FirstOrDefault()
                })
                .ToDictionaryAsync(x => x.AnimalId, x => x.PesoKg);

            var fincasEntities = await _context.Fincas
                .Include(f => f.UsuarioApp)
                .Include(f => f.Municipio)
                    .ThenInclude(m => m!.Departamento)
                .Include(f => f.Animales.Where(a => !a.IsDeleted))
                .Where(f => !f.IsDeleted)
                .AsSplitQuery()
                .AsNoTracking()
                .ToListAsync();

            var municipiosDb = await _context.Municipios
                .Include(m => m.Departamento)
                .Where(m => m.Departamento == null || m.Departamento.Nombre == "Chinandega")
                .Select(m => m.Nombre)
                .AsNoTracking()
                .ToListAsync();

            TotalFincas = fincasEntities.Count;
            TotalGanado = fincasEntities.Sum(f => f.Animales.Count);

            Fincas = fincasEntities.Select(f =>
            {
                double ugm = 0;
                foreach (var a in f.Animales)
                {
                    decimal? ultimoPeso = pesosRecientes.TryGetValue(a.Id, out var pk) && pk > 0m ? pk : null;
                    ugm += ZootecniaHelper.CalcularUgm(a, ahoraLocal, ultimoPeso);
                }

                bool alerta = fincasConAlerta.Contains(f.Id);

                return new FincaMapDto
                {
                    Id = f.Id,
                    UsuarioAppId = f.UsuarioAppId,
                    MunicipioId = f.MunicipioId,
                    Nombre = f.Nombre,
                    Ganadero = f.UsuarioApp?.Nombre ?? "Sin Propietario",
                    Telefono = f.UsuarioApp?.Telefono ?? "N/D",
                    Municipio = f.Municipio?.Nombre ?? "Chinandega",
                    Departamento = f.Municipio?.Departamento?.Nombre ?? "Chinandega",
                    Comarca = f.Comarca,
                    TieneGpsReal = f.Latitud != 0 && f.Longitud != 0,
                    Latitud = f.Latitud != 0 ? f.Latitud : 12.63,
                    Longitud = f.Longitud != 0 ? f.Longitud : -87.13,
                    TotalAnimales = f.Animales.Count,
                    TotalUGM = Math.Round(ugm, 1),
                    TieneAlertaMedica = alerta,
                    EstadoSanitario = alerta ? "Alerta Retiro" : "Conforme"
                };
            }).ToList();

            var oficialesPorClave = MunicipiosOficialesChinandega
                .ToDictionary(NormalizarClave, m => m, StringComparer.OrdinalIgnoreCase);

            string CanonizarMuni(string? nombre)
            {
                if (string.IsNullOrWhiteSpace(nombre)) return "Chinandega";
                var key = NormalizarClave(nombre);
                return oficialesPorClave.TryGetValue(key, out var oficial) ? oficial : nombre.Trim();
            }

            foreach (var f in Fincas)
            {
                f.Municipio = CanonizarMuni(f.Municipio);
            }

            var todosMunicipios = MunicipiosOficialesChinandega
                .Concat(municipiosDb.Select(CanonizarMuni))
                .Concat(Fincas.Select(f => f.Municipio))
                .Where(m => !string.IsNullOrWhiteSpace(m))
                .GroupBy(NormalizarClave, StringComparer.OrdinalIgnoreCase)
                .Select(g => oficialesPorClave.TryGetValue(g.Key, out var of) ? of : g.First())
                .OrderBy(m => m, StringComparer.OrdinalIgnoreCase)
                .ToList();

            Municipios = todosMunicipios;

            var fincasPorMuni = Fincas
                .GroupBy(f => NormalizarClave(f.Municipio), StringComparer.OrdinalIgnoreCase)
                .ToDictionary(g => g.Key, g => g.ToList(), StringComparer.OrdinalIgnoreCase);

            MunicipiosResumen = todosMunicipios.Select(m =>
            {
                fincasPorMuni.TryGetValue(NormalizarClave(m), out var lista);
                lista ??= new List<FincaMapDto>();
                return new MunicipioResumenDto
                {
                    Nombre = m,
                    Departamento = "Chinandega",
                    TotalFincas = lista.Count,
                    TotalAnimales = lista.Sum(x => x.TotalAnimales),
                    TotalUGM = Math.Round(lista.Sum(x => x.TotalUGM), 1),
                    TieneAlerta = lista.Any(x => x.TieneAlertaMedica)
                };
            }).ToList();

            MunicipiosConCobertura = MunicipiosResumen.Count(m => m.TotalFincas > 0);

            if (User.IsInRole("Administrador"))
            {
                GanaderosOpciones = await _context.UsuariosApp
                    .Where(u => !u.IsDeleted)
                    .OrderBy(u => u.Nombre)
                    .Select(u => new OptionDto { Id = u.Id, Label = $"{u.Nombre} ({u.Telefono})" })
                    .AsNoTracking()
                    .ToListAsync();

                MunicipiosOpciones = await _context.Municipios
                    .Include(m => m.Departamento)
                    .OrderBy(m => m.Nombre)
                    .Select(m => new OptionDto { Id = m.Id, Label = m.Nombre })
                    .AsNoTracking()
                    .ToListAsync();
            }
        }

        public async Task<IActionResult> OnPostCreateFincaAsync([FromForm] FincaFormInput input)
        {
            if (!User.IsInRole("Administrador")) return Forbid();

            if (!ModelState.IsValid)
            {
                TempData["ErrorMessage"] = "Complete los datos válidos para registrar la finca.";
                return RedirectToPage("/Farms/Index", new { Municipio });
            }

            if (!await _context.UsuariosApp.AnyAsync(u => u.Id == input.UsuarioAppId && !u.IsDeleted) ||
                !await _context.Municipios.AnyAsync(m => m.Id == input.MunicipioId))
            {
                TempData["ErrorMessage"] = "El ganadero o municipio seleccionado no es válido.";
                return RedirectToPage("/Farms/Index", new { Municipio });
            }

            var ahoraUtc = DateTime.UtcNow;
            var nueva = new Finca
            {
                Id = Guid.NewGuid(),
                UsuarioAppId = input.UsuarioAppId,
                MunicipioId = input.MunicipioId,
                Nombre = input.Nombre.Trim(),
                Comarca = input.Comarca.Trim(),
                Latitud = Math.Round(input.Latitud, 6),
                Longitud = Math.Round(input.Longitud, 6),
                CreatedAt = ahoraUtc,
                UpdatedAt = ahoraUtc
            };

            _context.Fincas.Add(nueva);
            await _context.SaveChangesAsync();

            TempData["SuccessMessage"] = $"Finca '{nueva.Nombre}' registrada correctamente.";
            return RedirectToPage("/Farms/Index");
        }

        public async Task<IActionResult> OnPostEditFincaAsync([FromForm] Guid id, [FromForm] FincaFormInput input)
        {
            if (!User.IsInRole("Administrador")) return Forbid();

            if (!ModelState.IsValid)
            {
                TempData["ErrorMessage"] = "Revise los datos para actualizar la finca.";
                return RedirectToPage("/Farms/Index", new { Municipio });
            }

            var finca = await _context.Fincas.FirstOrDefaultAsync(f => f.Id == id && !f.IsDeleted);
            if (finca == null)
            {
                TempData["ErrorMessage"] = "Finca no encontrada.";
                return RedirectToPage("/Farms/Index", new { Municipio });
            }

            finca.Nombre = input.Nombre.Trim();
            finca.UsuarioAppId = input.UsuarioAppId;
            finca.MunicipioId = input.MunicipioId;
            finca.Comarca = input.Comarca.Trim();
            finca.Latitud = Math.Round(input.Latitud, 6);
            finca.Longitud = Math.Round(input.Longitud, 6);
            finca.UpdatedAt = DateTime.UtcNow;

            await _context.SaveChangesAsync();
            TempData["SuccessMessage"] = $"Finca '{finca.Nombre}' actualizada correctamente.";
            return RedirectToPage("/Farms/Index", new { Municipio });
        }

        public async Task<IActionResult> OnPostDeleteFincaAsync([FromForm] Guid id)
        {
            if (!User.IsInRole("Administrador")) return Forbid();

            var finca = await _context.Fincas.FirstOrDefaultAsync(f => f.Id == id && !f.IsDeleted);
            if (finca == null)
            {
                TempData["ErrorMessage"] = "Finca no encontrada.";
                return RedirectToPage("/Farms/Index", new { Municipio });
            }

            var animalesActivos = await _context.Animales.CountAsync(a => a.FincaId == id && !a.IsDeleted);
            if (animalesActivos > 0)
            {
                TempData["ErrorMessage"] = $"No se puede desactivar '{finca.Nombre}' porque tiene {animalesActivos} animales activos. Reasigne o dé de baja el hato primero.";
                return RedirectToPage("/Farms/Index", new { Municipio });
            }

            finca.IsDeleted = true;
            finca.UpdatedAt = DateTime.UtcNow;
            await _context.SaveChangesAsync();

            TempData["SuccessMessage"] = $"Finca '{finca.Nombre}' eliminada del inventario activo.";
            return RedirectToPage("/Farms/Index", new { Municipio });
        }

        private static string NormalizarClave(string? texto)
        {
            if (string.IsNullOrWhiteSpace(texto)) return string.Empty;
            var norm = texto.Trim().Normalize(NormalizationForm.FormD);
            var sb = new StringBuilder(norm.Length);
            foreach (var ch in norm)
            {
                if (CharUnicodeInfo.GetUnicodeCategory(ch) != UnicodeCategory.NonSpacingMark)
                    sb.Append(char.ToLowerInvariant(ch));
            }
            return sb.ToString().Normalize(NormalizationForm.FormC);
        }
    }
}
