using System.ComponentModel.DataAnnotations;
using API.Data;
using API.Models;
using API.Services;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.RazorPages;
using Microsoft.EntityFrameworkCore;

namespace WEB.Pages.Farmers
{
    public class IndexModel : PageModel
    {
        private readonly AgroDbContext _context;

        public IndexModel(AgroDbContext context)
        {
            _context = context;
        }

        public List<FarmerItemDto> Ganaderos { get; set; } = new();
        public List<MunicipioOptionDto> MunicipiosOpciones { get; set; } = new();

        public class MunicipioOptionDto
        {
            public Guid Id { get; set; }
            public string Nombre { get; set; } = "";
        }

        public class CrearGanaderoInput
        {
            [Required(ErrorMessage = "El nombre es requerido")]
            [StringLength(120)]
            public string Nombre { get; set; } = "";

            [Required(ErrorMessage = "El teléfono es requerido")]
            [StringLength(30)]
            public string Telefono { get; set; } = "";

            [Required(ErrorMessage = "La contraseña es requerida")]
            [MinLength(6, ErrorMessage = "Mínimo 6 caracteres")]
            public string Clave { get; set; } = "";

            [Required]
            public Guid MunicipioId { get; set; }

            [Required(ErrorMessage = "La comarca es requerida")]
            [StringLength(120)]
            public string Comarca { get; set; } = "";
        }

        public class EditarGanaderoInput
        {
            [Required]
            public Guid Id { get; set; }

            [Required(ErrorMessage = "El nombre es requerido")]
            [StringLength(120)]
            public string Nombre { get; set; } = "";

            [Required(ErrorMessage = "El teléfono es requerido")]
            [StringLength(30)]
            public string Telefono { get; set; } = "";

            [Required]
            public Guid MunicipioId { get; set; }

            [Required(ErrorMessage = "La comarca es requerida")]
            [StringLength(120)]
            public string Comarca { get; set; } = "";
        }

        [BindProperty(SupportsGet = true)]
        public string? Search { get; set; }

        [BindProperty(SupportsGet = true)]
        public int PageNumber { get; set; } = 1;

        public int PageSize => 18;
        public int TotalCount { get; set; }
        public int TotalPages { get; set; }

        public ResetClaveInput ResetInput { get; set; } = new();

        public class ResetClaveInput
        {
            [Required]
            public Guid UsuarioId { get; set; }

            [Required(ErrorMessage = "La nueva contraseña es requerida")]
            [MinLength(6, ErrorMessage = "Mínimo 6 caracteres")]
            public string NuevaClave { get; set; } = string.Empty;
        }

        public class FarmerItemDto
        {
            public Guid Id { get; set; }
            public Guid MunicipioId { get; set; }
            public string Nombre { get; set; } = "";
            public string Telefono { get; set; } = "";
            public string Municipio { get; set; } = "";
            public string Comarca { get; set; } = "";
            public int TotalFincas { get; set; }
            public int TotalAnimales { get; set; }
            public double TotalUGM { get; set; }
            public DateTime FechaRegistro { get; set; }
        }

        public async Task OnGetAsync()
        {
            if (PageNumber < 1) PageNumber = 1;

            var query = _context.UsuariosApp
                .Include(u => u.Municipio)
                .Include(u => u.Fincas.Where(f => !f.IsDeleted))
                    .ThenInclude(f => f.Animales.Where(a => !a.IsDeleted))
                .Where(u => !u.IsDeleted);

            if (!string.IsNullOrWhiteSpace(Search))
            {
                var term = Search.Trim()
                    .Replace("\\", "\\\\")
                    .Replace("%", "\\%")
                    .Replace("_", "\\_");
                var pattern = $"%{term}%";
                query = query.Where(u =>
                    EF.Functions.ILike(u.Nombre, pattern) ||
                    EF.Functions.ILike(u.Telefono, pattern) ||
                    (u.Municipio != null && EF.Functions.ILike(u.Municipio.Nombre, pattern)));
            }

            TotalCount = await query.CountAsync();
            TotalPages = Math.Max(1, (int)Math.Ceiling(TotalCount / (double)PageSize));
            if (PageNumber > TotalPages) PageNumber = TotalPages;

            var entities = await query
                .OrderByDescending(u => u.CreatedAt)
                .Skip((PageNumber - 1) * PageSize)
                .Take(PageSize)
                .AsSplitQuery()
                .AsNoTracking()
                .ToListAsync();

            var animalIds = entities
                .SelectMany(u => u.Fincas)
                .SelectMany(f => f.Animales)
                .Select(a => a.Id)
                .ToList();

            var pesosRecientes = animalIds.Count == 0
                ? new Dictionary<Guid, decimal>()
                : await _context.Pesajes
                    .Where(p => animalIds.Contains(p.AnimalId) && !p.IsDeleted)
                    .GroupBy(p => p.AnimalId)
                    .Select(g => new
                    {
                        AnimalId = g.Key,
                        PesoKg = g.OrderByDescending(x => x.FechaPesaje).Select(x => x.PesoKg).FirstOrDefault()
                    })
                    .ToDictionaryAsync(x => x.AnimalId, x => x.PesoKg);

            var ahoraLocal = ZootecniaHelper.AhoraNicaragua();

            Ganaderos = entities.Select(u =>
            {
                int totalGanado = u.Fincas.Sum(f => f.Animales.Count);
                double ugm = 0;
                foreach (var f in u.Fincas)
                {
                    foreach (var a in f.Animales)
                    {
                        decimal? ultimoPeso = pesosRecientes.TryGetValue(a.Id, out var pk) && pk > 0m ? pk : null;
                        ugm += ZootecniaHelper.CalcularUgm(a, ahoraLocal, ultimoPeso);
                    }
                }

                return new FarmerItemDto
                {
                    Id = u.Id,
                    MunicipioId = u.MunicipioId,
                    Nombre = u.Nombre,
                    Telefono = u.Telefono,
                    Municipio = u.Municipio?.Nombre ?? "Chinandega",
                    Comarca = u.Comarca,
                    TotalFincas = u.Fincas.Count,
                    TotalAnimales = totalGanado,
                    TotalUGM = Math.Round(ugm, 1),
                    FechaRegistro = ZootecniaHelper.ConvertirANicaragua(u.CreatedAt)
                };
            }).ToList();

            if (User.IsInRole("Administrador"))
            {
                MunicipiosOpciones = await _context.Municipios
                    .OrderBy(m => m.Nombre)
                    .Select(m => new MunicipioOptionDto { Id = m.Id, Nombre = m.Nombre })
                    .AsNoTracking()
                    .ToListAsync();
            }
        }

        public async Task<IActionResult> OnPostCreateFarmerAsync([FromForm] CrearGanaderoInput input)
        {
            if (!User.IsInRole("Administrador")) return Forbid();

            if (!ModelState.IsValid)
            {
                TempData["ErrorMessage"] = "Complete todos los datos del ganadero (contraseña mínimo 6 caracteres).";
                return RedirectToPage("/Farmers/Index", new { Search, PageNumber });
            }

            var telNorm = input.Telefono.Trim();
            if (await _context.UsuariosApp.AnyAsync(u => !u.IsDeleted && u.Telefono == telNorm))
            {
                TempData["ErrorMessage"] = $"Ya existe un ganadero activo con el teléfono '{telNorm}'.";
                return RedirectToPage("/Farmers/Index", new { Search, PageNumber });
            }

            if (!await _context.Municipios.AnyAsync(m => m.Id == input.MunicipioId))
            {
                TempData["ErrorMessage"] = "El municipio seleccionado no es válido.";
                return RedirectToPage("/Farmers/Index", new { Search, PageNumber });
            }

            var ahoraUtc = DateTime.UtcNow;
            var nuevo = new UsuarioApp
            {
                Id = Guid.NewGuid(),
                Nombre = input.Nombre.Trim(),
                Telefono = telNorm,
                ClaveHash = BCrypt.Net.BCrypt.HashPassword(input.Clave),
                Rol = RolUsuario.Ganadero,
                MunicipioId = input.MunicipioId,
                Comarca = input.Comarca.Trim(),
                CreatedAt = ahoraUtc,
                UpdatedAt = ahoraUtc
            };

            _context.UsuariosApp.Add(nuevo);
            await _context.SaveChangesAsync();

            TempData["SuccessMessage"] = $"Ganadero '{nuevo.Nombre}' registrado correctamente.";
            return RedirectToPage("/Farmers/Index", new { Search, PageNumber });
        }

        public async Task<IActionResult> OnPostEditFarmerAsync([FromForm] EditarGanaderoInput input)
        {
            if (!User.IsInRole("Administrador")) return Forbid();

            if (!ModelState.IsValid)
            {
                TempData["ErrorMessage"] = "Verifique los campos requeridos del ganadero.";
                return RedirectToPage("/Farmers/Index", new { Search, PageNumber });
            }

            var usuario = await _context.UsuariosApp.FirstOrDefaultAsync(u => u.Id == input.Id && !u.IsDeleted);
            if (usuario == null)
            {
                TempData["ErrorMessage"] = "Ganadero no encontrado.";
                return RedirectToPage("/Farmers/Index", new { Search, PageNumber });
            }

            var telNorm = input.Telefono.Trim();
            if (await _context.UsuariosApp.AnyAsync(u => !u.IsDeleted && u.Id != input.Id && u.Telefono == telNorm))
            {
                TempData["ErrorMessage"] = $"Otro ganadero activo ya tiene el teléfono '{telNorm}'.";
                return RedirectToPage("/Farmers/Index", new { Search, PageNumber });
            }

            usuario.Nombre = input.Nombre.Trim();
            usuario.Telefono = telNorm;
            usuario.MunicipioId = input.MunicipioId;
            usuario.Comarca = input.Comarca.Trim();
            usuario.UpdatedAt = DateTime.UtcNow;

            await _context.SaveChangesAsync();
            TempData["SuccessMessage"] = $"Datos de '{usuario.Nombre}' actualizados correctamente.";
            return RedirectToPage("/Farmers/Index", new { Search, PageNumber });
        }

        public async Task<IActionResult> OnPostDeleteFarmerAsync([FromForm] Guid id)
        {
            if (!User.IsInRole("Administrador")) return Forbid();

            var usuario = await _context.UsuariosApp.FirstOrDefaultAsync(u => u.Id == id && !u.IsDeleted);
            if (usuario == null)
            {
                TempData["ErrorMessage"] = "Ganadero no encontrado.";
                return RedirectToPage("/Farmers/Index", new { Search, PageNumber });
            }

            var fincasActivas = await _context.Fincas.CountAsync(f => f.UsuarioAppId == id && !f.IsDeleted);
            if (fincasActivas > 0)
            {
                TempData["ErrorMessage"] = $"No se puede desactivar a '{usuario.Nombre}' porque tiene {fincasActivas} fincas activas. Reasígnelas primero.";
                return RedirectToPage("/Farmers/Index", new { Search, PageNumber });
            }

            usuario.IsDeleted = true;
            usuario.UpdatedAt = DateTime.UtcNow;
            await _context.SaveChangesAsync();

            TempData["SuccessMessage"] = $"Cuenta móvil de '{usuario.Nombre}' desactivada correctamente.";
            return RedirectToPage("/Farmers/Index", new { Search, PageNumber });
        }

        public async Task<IActionResult> OnPostResetPasswordAsync([Bind(Prefix = "ResetInput")] ResetClaveInput resetInput)
        {
            if (!User.IsInRole("Administrador"))
            {
                return Forbid();
            }

            if (!ModelState.IsValid)
            {
                TempData["ErrorMessage"] = "Datos inválidos para reseteo de clave.";
                return RedirectToPage("/Farmers/Index", new { Search, PageNumber });
            }

            var usuario = await _context.UsuariosApp.FirstOrDefaultAsync(u => u.Id == resetInput.UsuarioId && !u.IsDeleted);
            if (usuario == null)
            {
                TempData["ErrorMessage"] = "Usuario ganadero no encontrado.";
                return RedirectToPage("/Farmers/Index", new { Search, PageNumber });
            }

            usuario.ClaveHash = BCrypt.Net.BCrypt.HashPassword(resetInput.NuevaClave);
            usuario.UpdatedAt = DateTime.UtcNow;

            var fincaPrincipalId = await _context.Fincas
                .Where(f => f.UsuarioAppId == usuario.Id && !f.IsDeleted)
                .Select(f => (Guid?)f.Id)
                .FirstOrDefaultAsync();

            _context.AuditoriaLogs.Add(new AuditoriaSync
            {
                UsuarioAppId = usuario.Id,
                FincaId = fincaPrincipalId,
                TipoEntidad = "UsuarioApp",
                Accion = "ResetPasswordWeb",
                FechaSincronizacion = DateTime.UtcNow
            });

            await _context.SaveChangesAsync();

            TempData["SuccessMessage"] = $"Contraseña de {usuario.Nombre} reseteada con éxito.";
            return RedirectToPage("/Farmers/Index", new { Search, PageNumber });
        }
    }
}
