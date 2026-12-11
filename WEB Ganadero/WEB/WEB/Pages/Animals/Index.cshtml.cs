using System.ComponentModel.DataAnnotations;
using System.Text;
using API.Data;
using API.Models;
using API.Services;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.RazorPages;
using Microsoft.EntityFrameworkCore;
using WEB.Helpers;

namespace WEB.Pages.Animals
{
    public class IndexModel : PageModel
    {
        private readonly AgroDbContext _context;

        public IndexModel(AgroDbContext context)
        {
            _context = context;
        }

        public List<AnimalListItemDto> Animales { get; set; } = new();
        public List<string> Razas { get; set; } = new();
        public List<string> Fincas { get; set; } = new();

        // Opciones CRUD para Administradores
        public List<OptionItemDto> FincasOpciones { get; set; } = new();
        public List<OptionItemDto> RazasOpciones { get; set; } = new();
        public List<OptionItemDto> MadresOpciones { get; set; } = new();
        public List<OptionItemDto> PadresOpciones { get; set; } = new();

        public class OptionItemDto
        {
            public Guid Id { get; set; }
            public string Label { get; set; } = "";
        }

        public class AnimalFormInput
        {
            [Required(ErrorMessage = "El arete / identificación es requerido")]
            [StringLength(60)]
            public string Identificacion { get; set; } = "";

            [Required]
            public Guid FincaId { get; set; }

            [Required]
            public Guid RazaId { get; set; }

            [Required]
            public SexoAnimal Sexo { get; set; } = SexoAnimal.Hembra;

            [Required]
            public DateTime FechaNacimiento { get; set; } = ZootecniaHelper.HoyNicaragua().AddMonths(-12);

            public EstadoSalud Estado { get; set; } = EstadoSalud.Sana;
            public Guid? MadreId { get; set; }
            public Guid? PadreId { get; set; }

            [Range(0, 2000)]
            public decimal? PesoInicialKg { get; set; }
        }

        [BindProperty(SupportsGet = true)]
        public string? Search { get; set; }

        [BindProperty(SupportsGet = true)]
        public string? Sexo { get; set; }

        [BindProperty(SupportsGet = true)]
        public string? Estado { get; set; }

        [BindProperty(SupportsGet = true)]
        public string? Raza { get; set; }

        [BindProperty(SupportsGet = true)]
        public string? Finca { get; set; }

        [BindProperty(SupportsGet = true)]
        public int PageNumber { get; set; } = 1;

        public int PageSize => 25;
        public int TotalCount { get; set; }
        public int TotalPages { get; set; }

        public class AnimalListItemDto
        {
            public Guid Id { get; set; }
            public Guid FincaId { get; set; }
            public Guid RazaId { get; set; }
            public Guid? MadreId { get; set; }
            public Guid? PadreId { get; set; }
            public string Identificacion { get; set; } = "";
            public string Raza { get; set; } = "";
            public string Sexo { get; set; } = "";
            public DateTime FechaNacimiento { get; set; }
            public int EdadMeses { get; set; }
            public string EstadoSalud { get; set; } = "";
            public double UGM { get; set; }
            public string FincaNombre { get; set; } = "";
            public string Propietario { get; set; } = "";
            public int TotalOrdenos { get; set; }
            public decimal LitrosTotales { get; set; }
            public bool TieneRetiroActivo { get; set; }
            public string? MedicamentoActivo { get; set; }
            public int DiasRetiroRestantes { get; set; }
        }

        public class AnimalDossierDto
        {
            public Guid Id { get; set; }
            public string Identificacion { get; set; } = "";
            public string Raza { get; set; } = "";
            public string RazaFotoUrl { get; set; } = "/images/breeds/brahman.jpg";
            public string Sexo { get; set; } = "";
            public DateTime FechaNacimiento { get; set; }
            public int EdadMeses { get; set; }
            public double UGM { get; set; }
            public string EstadoSalud { get; set; } = "";
            public string Finca { get; set; } = "";
            public string Propietario { get; set; } = "";
            public string Telefono { get; set; } = "";
            public string Municipio { get; set; } = "";
            public string? MadreArete { get; set; }
            public string? PadreArete { get; set; }

            public decimal LitrosTotales { get; set; }
            public double PromedioLitros { get; set; }
            public int TotalOrdenos { get; set; }

            public List<OrdenoItemDto> HistorialOrdeno { get; set; } = new();
            public List<SaludItemDto> HistorialSalud { get; set; } = new();
            public List<ReproItemDto> HistorialReproductivo { get; set; } = new();
            public List<PesajeItemDto> HistorialPesaje { get; set; } = new();
        }

        public class OrdenoItemDto
        {
            public DateTime Fecha { get; set; }
            public string Jornada { get; set; } = "";
            public decimal Litros { get; set; }
            public decimal Kg { get; set; }
        }

        public class SaludItemDto
        {
            public DateTime Fecha { get; set; }
            public string Enfermedad { get; set; } = "";
            public string Medicamento { get; set; } = "";
            public decimal Dosis { get; set; }
            public int DiasRetiro { get; set; }
            public bool EnRetiro { get; set; }
            public DateTime FinRetiro { get; set; }
            public int DiasRestantes { get; set; }
        }

        public class ReproItemDto
        {
            public DateTime Fecha { get; set; }
            public string TipoEvento { get; set; } = "";
            public string? Toro { get; set; }
            public string? Observaciones { get; set; }
            public DateTime? ProyeccionParto { get; set; }
            public int? DiasParaParto { get; set; }
        }

        public class PesajeItemDto
        {
            public DateTime Fecha { get; set; }
            public decimal PesoKg { get; set; }
            public string Metodo { get; set; } = "";
        }

        private IQueryable<Animal> BuildFilteredQuery()
        {
            var query = _context.Animales
                .Include(a => a.Raza)
                .Include(a => a.Finca)
                    .ThenInclude(f => f!.UsuarioApp)
                .Where(a => !a.IsDeleted);

            if (!string.IsNullOrWhiteSpace(Search))
            {
                var term = Search.Trim()
                    .Replace("\\", "\\\\")
                    .Replace("%", "\\%")
                    .Replace("_", "\\_");
                var pattern = $"%{term}%";
                query = query.Where(a =>
                    EF.Functions.ILike(a.Identificacion, pattern) ||
                    (a.Finca != null && EF.Functions.ILike(a.Finca.Nombre, pattern)) ||
                    (a.Finca != null && a.Finca.UsuarioApp != null && EF.Functions.ILike(a.Finca.UsuarioApp.Nombre, pattern)));
            }

            if (!string.IsNullOrWhiteSpace(Sexo) && Sexo != "All" && Enum.TryParse<SexoAnimal>(Sexo, out var sexoEnum))
            {
                query = query.Where(a => a.Sexo == sexoEnum);
            }

            if (!string.IsNullOrWhiteSpace(Estado) && Estado != "All" && Enum.TryParse<EstadoSalud>(Estado, out var estadoEnum))
            {
                query = query.Where(a => a.Estado == estadoEnum);
            }

            if (!string.IsNullOrWhiteSpace(Raza) && Raza != "All")
            {
                query = query.Where(a => a.Raza != null && a.Raza.Nombre == Raza);
            }

            if (!string.IsNullOrWhiteSpace(Finca) && Finca != "All")
            {
                query = query.Where(a => a.Finca != null && a.Finca.Nombre == Finca);
            }

            return query;
        }

        private async Task<List<AnimalListItemDto>> MapAnimalListDtosAsync(List<Animal> entities)
        {
            var ahoraLocal = ZootecniaHelper.AhoraNicaragua();
            var hoyLocal = ahoraLocal.Date;
            var animalIds = entities.Select(a => a.Id).ToList();

            if (animalIds.Count == 0)
            {
                return new List<AnimalListItemDto>();
            }

            var hace120DiasLocal = hoyLocal.AddDays(-120);
            var tratamientos = await _context.Tratamientos
                .Include(t => t.Medicamento)
                .Include(t => t.RegistroSalud)
                    .ThenInclude(r => r!.Animal)
                .Where(t => t.Medicamento != null &&
                            t.Medicamento.DiasRetiroLeche > 0 &&
                            t.RegistroSalud != null &&
                            animalIds.Contains(t.RegistroSalud.AnimalId) &&
                            !t.RegistroSalud.IsDeleted &&
                            t.RegistroSalud.FechaDeteccion >= hace120DiasLocal)
                .AsNoTracking()
                .ToListAsync();

            var alertasMap = ZootecniaHelper.EvaluarRetirosActivos(tratamientos, hoyLocal);

            var pesosRecientes = await _context.Pesajes
                .Where(p => animalIds.Contains(p.AnimalId) && !p.IsDeleted)
                .GroupBy(p => p.AnimalId)
                .Select(g => new
                {
                    AnimalId = g.Key,
                    PesoKg = g.OrderByDescending(x => x.FechaPesaje).Select(x => x.PesoKg).FirstOrDefault()
                })
                .ToDictionaryAsync(x => x.AnimalId, x => x.PesoKg);

            var prods = await _context.ProduccionLeche
                .Where(p => animalIds.Contains(p.AnimalId) && !p.IsDeleted)
                .GroupBy(p => p.AnimalId)
                .Select(g => new { AnimalId = g.Key, Conteo = g.Count(), Litros = g.Sum(x => x.VolumenLitros) })
                .ToDictionaryAsync(x => x.AnimalId, x => x);

            return entities.Select(a =>
            {
                var edad = (int)Math.Floor((ahoraLocal - a.FechaNacimiento).TotalDays / 30.4375);
                decimal? ultimoPeso = pesosRecientes.TryGetValue(a.Id, out var pk) && pk > 0m ? pk : null;
                double ugm = ZootecniaHelper.CalcularUgm(a, ahoraLocal, ultimoPeso);

                bool tieneAlerta = alertasMap.TryGetValue(a.Id, out var alertaData);
                prods.TryGetValue(a.Id, out var prodInfo);

                return new AnimalListItemDto
                {
                    Id = a.Id,
                    FincaId = a.FincaId,
                    RazaId = a.RazaId,
                    MadreId = a.MadreId,
                    PadreId = a.PadreId,
                    Identificacion = a.Identificacion,
                    Raza = a.Raza?.Nombre ?? "Mestizo",
                    Sexo = a.Sexo.ToString(),
                    FechaNacimiento = a.FechaNacimiento,
                    EdadMeses = edad,
                    EstadoSalud = a.Estado.ToString(),
                    UGM = ugm,
                    FincaNombre = a.Finca?.Nombre ?? "Sin Finca",
                    Propietario = a.Finca?.UsuarioApp?.Nombre ?? "N/D",
                    TotalOrdenos = prodInfo?.Conteo ?? 0,
                    LitrosTotales = prodInfo?.Litros ?? 0,
                    TieneRetiroActivo = tieneAlerta,
                    MedicamentoActivo = alertaData?.Medicamento,
                    DiasRetiroRestantes = alertaData?.DiasRestantes ?? 0
                };
            }).ToList();
        }

        public async Task OnGetAsync()
        {
            if (PageNumber < 1) PageNumber = 1;

            Razas = await _context.Razas
                .OrderBy(r => r.Nombre)
                .Select(r => r.Nombre)
                .ToListAsync();

            Fincas = await _context.Fincas
                .Where(f => !f.IsDeleted)
                .OrderBy(f => f.Nombre)
                .Select(f => f.Nombre)
                .ToListAsync();

            var query = BuildFilteredQuery();
            TotalCount = await query.CountAsync();
            TotalPages = Math.Max(1, (int)Math.Ceiling(TotalCount / (double)PageSize));
            if (PageNumber > TotalPages) PageNumber = TotalPages;

            var entities = await query
                .OrderByDescending(a => a.CreatedAt)
                .Skip((PageNumber - 1) * PageSize)
                .Take(PageSize)
                .AsNoTracking()
                .ToListAsync();

            Animales = await MapAnimalListDtosAsync(entities);

            if (User.IsInRole("Administrador"))
            {
                FincasOpciones = await _context.Fincas
                    .Where(f => !f.IsDeleted)
                    .OrderBy(f => f.Nombre)
                    .Select(f => new OptionItemDto { Id = f.Id, Label = f.Nombre })
                    .AsNoTracking()
                    .ToListAsync();

                RazasOpciones = await _context.Razas
                    .OrderBy(r => r.Nombre)
                    .Select(r => new OptionItemDto { Id = r.Id, Label = r.Nombre })
                    .AsNoTracking()
                    .ToListAsync();

                MadresOpciones = await _context.Animales
                    .Where(a => !a.IsDeleted && a.Sexo == SexoAnimal.Hembra)
                    .OrderBy(a => a.Identificacion)
                    .Select(a => new OptionItemDto { Id = a.Id, Label = a.Identificacion })
                    .AsNoTracking()
                    .ToListAsync();

                PadresOpciones = await _context.Animales
                    .Where(a => !a.IsDeleted && a.Sexo == SexoAnimal.Macho)
                    .OrderBy(a => a.Identificacion)
                    .Select(a => new OptionItemDto { Id = a.Id, Label = a.Identificacion })
                    .AsNoTracking()
                    .ToListAsync();
            }
        }

        public async Task<IActionResult> OnPostCreateAnimalAsync([FromForm] AnimalFormInput input)
        {
            if (!User.IsInRole("Administrador")) return Forbid();

            var routeVals = new { Search, Sexo, Estado, Raza, Finca, PageNumber };
            if (!ModelState.IsValid || !Enum.IsDefined(typeof(SexoAnimal), input.Sexo) || !Enum.IsDefined(typeof(EstadoSalud), input.Estado))
            {
                TempData["ErrorMessage"] = "Complete todos los campos obligatorios con datos válidos.";
                return RedirectToPage("/Animals/Index", routeVals);
            }

            var hoyLocal = ZootecniaHelper.HoyNicaragua();
            if (input.FechaNacimiento.Date > hoyLocal)
            {
                TempData["ErrorMessage"] = "La fecha de nacimiento no puede ser futura.";
                return RedirectToPage("/Animals/Index", routeVals);
            }

            if (!await _context.Fincas.AnyAsync(f => f.Id == input.FincaId && !f.IsDeleted) ||
                !await _context.Razas.AnyAsync(r => r.Id == input.RazaId))
            {
                TempData["ErrorMessage"] = "La finca o la raza seleccionada no es válida.";
                return RedirectToPage("/Animals/Index", routeVals);
            }

            var arete = input.Identificacion.Trim();
            if (await _context.Animales.AnyAsync(a => !a.IsDeleted && a.FincaId == input.FincaId && a.Identificacion.ToLower() == arete.ToLower()))
            {
                TempData["ErrorMessage"] = $"Ya existe un animal activo con el arete '{arete}' en esa finca.";
                return RedirectToPage("/Animals/Index", routeVals);
            }

            Guid? madreId = input.MadreId.HasValue && input.MadreId.Value != Guid.Empty ? input.MadreId.Value : null;
            Guid? padreId = input.PadreId.HasValue && input.PadreId.Value != Guid.Empty ? input.PadreId.Value : null;

            if (madreId.HasValue && !await _context.Animales.AnyAsync(a => a.Id == madreId.Value && a.Sexo == SexoAnimal.Hembra && !a.IsDeleted))
                madreId = null;
            if (padreId.HasValue && !await _context.Animales.AnyAsync(a => a.Id == padreId.Value && a.Sexo == SexoAnimal.Macho && !a.IsDeleted))
                padreId = null;

            var ahoraUtc = DateTime.UtcNow;
            var nuevo = new Animal
            {
                Id = Guid.NewGuid(),
                FincaId = input.FincaId,
                RazaId = input.RazaId,
                Identificacion = arete,
                Sexo = input.Sexo,
                FechaNacimiento = input.FechaNacimiento.Date,
                Estado = input.Estado,
                MadreId = madreId,
                PadreId = padreId,
                CreatedAt = ahoraUtc,
                UpdatedAt = ahoraUtc
            };

            _context.Animales.Add(nuevo);

            if (input.PesoInicialKg.HasValue && input.PesoInicialKg.Value > 0m)
            {
                _context.Pesajes.Add(new Pesaje
                {
                    Id = Guid.NewGuid(),
                    AnimalId = nuevo.Id,
                    FechaPesaje = hoyLocal,
                    PesoKg = Math.Round(input.PesoInicialKg.Value, 2),
                    MetodoPesaje = "Registro Web",
                    CreatedAt = ahoraUtc,
                    UpdatedAt = ahoraUtc
                });
            }

            await _context.SaveChangesAsync();
            TempData["SuccessMessage"] = $"Semoviente '{nuevo.Identificacion}' registrado correctamente.";
            return RedirectToPage("/Animals/Index", routeVals);
        }

        public async Task<IActionResult> OnPostEditAnimalAsync([FromForm] Guid id, [FromForm] AnimalFormInput input)
        {
            if (!User.IsInRole("Administrador")) return Forbid();

            var routeVals = new { Search, Sexo, Estado, Raza, Finca, PageNumber };
            if (!ModelState.IsValid || !Enum.IsDefined(typeof(SexoAnimal), input.Sexo) || !Enum.IsDefined(typeof(EstadoSalud), input.Estado))
            {
                TempData["ErrorMessage"] = "Revise los datos ingresados para actualizar el semoviente.";
                return RedirectToPage("/Animals/Index", routeVals);
            }

            var animal = await _context.Animales.FirstOrDefaultAsync(a => a.Id == id && !a.IsDeleted);
            if (animal == null)
            {
                TempData["ErrorMessage"] = "Semoviente no encontrado.";
                return RedirectToPage("/Animals/Index", routeVals);
            }

            var hoyLocal = ZootecniaHelper.HoyNicaragua();
            if (input.FechaNacimiento.Date > hoyLocal)
            {
                TempData["ErrorMessage"] = "La fecha de nacimiento no puede ser futura.";
                return RedirectToPage("/Animals/Index", routeVals);
            }

            var arete = input.Identificacion.Trim();
            if (await _context.Animales.AnyAsync(a => !a.IsDeleted && a.Id != id && a.FincaId == input.FincaId && a.Identificacion.ToLower() == arete.ToLower()))
            {
                TempData["ErrorMessage"] = $"Otro animal activo en esa finca ya tiene el arete '{arete}'.";
                return RedirectToPage("/Animals/Index", routeVals);
            }

            Guid? madreId = input.MadreId.HasValue && input.MadreId.Value != Guid.Empty && input.MadreId.Value != id ? input.MadreId.Value : null;
            Guid? padreId = input.PadreId.HasValue && input.PadreId.Value != Guid.Empty && input.PadreId.Value != id ? input.PadreId.Value : null;

            animal.Identificacion = arete;
            animal.FincaId = input.FincaId;
            animal.RazaId = input.RazaId;
            animal.Sexo = input.Sexo;
            animal.FechaNacimiento = input.FechaNacimiento.Date;
            animal.Estado = input.Estado;
            animal.MadreId = madreId;
            animal.PadreId = padreId;
            animal.UpdatedAt = DateTime.UtcNow;

            await _context.SaveChangesAsync();
            TempData["SuccessMessage"] = $"Semoviente '{animal.Identificacion}' actualizado correctamente.";
            return RedirectToPage("/Animals/Index", routeVals);
        }

        public async Task<IActionResult> OnPostDeleteAnimalAsync([FromForm] Guid id, [FromForm] string? motivoBaja)
        {
            if (!User.IsInRole("Administrador")) return Forbid();

            var routeVals = new { Search, Sexo, Estado, Raza, Finca, PageNumber };
            var animal = await _context.Animales.FirstOrDefaultAsync(a => a.Id == id && !a.IsDeleted);
            if (animal == null)
            {
                TempData["ErrorMessage"] = "Semoviente no encontrado.";
                return RedirectToPage("/Animals/Index", routeVals);
            }

            animal.IsDeleted = true;
            animal.MotivoBaja = string.IsNullOrWhiteSpace(motivoBaja) ? "Baja administrativa web" : motivoBaja.Trim();
            animal.FechaBaja = ZootecniaHelper.HoyNicaragua();
            animal.UpdatedAt = DateTime.UtcNow;
            await _context.SaveChangesAsync();

            TempData["SuccessMessage"] = $"Semoviente '{animal.Identificacion}' dado de baja ({animal.MotivoBaja}).";
            return RedirectToPage("/Animals/Index", routeVals);
        }

        public async Task<IActionResult> OnGetAnimalDossierAsync(Guid id)
        {
            var ahoraLocal = ZootecniaHelper.AhoraNicaragua();
            var hoyLocal = ahoraLocal.Date;

            var animal = await _context.Animales
                .Include(a => a.Raza)
                .Include(a => a.Finca)
                    .ThenInclude(f => f!.UsuarioApp)
                .Include(a => a.Finca)
                    .ThenInclude(f => f!.Municipio)
                .FirstOrDefaultAsync(a => a.Id == id && !a.IsDeleted);

            if (animal == null) return NotFound(new { error = "Animal no encontrado" });

            var pesajesRaw = await _context.Pesajes
                .Where(p => p.AnimalId == id && !p.IsDeleted)
                .OrderByDescending(p => p.FechaPesaje)
                .Select(p => new { p.FechaPesaje, p.PesoKg, p.MetodoPesaje })
                .AsNoTracking()
                .ToListAsync();

            var pesajes = pesajesRaw.Select(p => new PesajeItemDto
            {
                Fecha = p.FechaPesaje,
                PesoKg = p.PesoKg,
                Metodo = p.MetodoPesaje
            }).ToList();

            decimal? ultimoPeso = pesajes.FirstOrDefault()?.PesoKg;
            var edad = (int)Math.Floor((ahoraLocal - animal.FechaNacimiento).TotalDays / 30.4375);
            double ugm = ZootecniaHelper.CalcularUgm(animal, ahoraLocal, ultimoPeso);

            string? madreArete = null;
            if (animal.MadreId.HasValue)
            {
                madreArete = await _context.Animales
                    .IgnoreQueryFilters()
                    .Where(a => a.Id == animal.MadreId.Value)
                    .Select(a => a.Identificacion)
                    .FirstOrDefaultAsync();
            }

            string? padreArete = null;
            if (animal.PadreId.HasValue)
            {
                padreArete = await _context.Animales
                    .IgnoreQueryFilters()
                    .Where(a => a.Id == animal.PadreId.Value)
                    .Select(a => a.Identificacion)
                    .FirstOrDefaultAsync();
            }

            // Ordeños: totales históricos reales en SQL y detalle acotado a los 25 más recientes
            var prodStats = await _context.ProduccionLeche
                .Where(p => p.AnimalId == id && !p.IsDeleted)
                .GroupBy(_ => 1)
                .Select(g => new
                {
                    TotalOrdenos = g.Count(),
                    LitrosTotales = g.Sum(x => x.VolumenLitros)
                })
                .FirstOrDefaultAsync();

            var ordenosRaw = await _context.ProduccionLeche
                .Where(p => p.AnimalId == id && !p.IsDeleted)
                .OrderByDescending(p => p.Fecha)
                .Take(25)
                .AsNoTracking()
                .ToListAsync();

            var ordenos = ordenosRaw.Select(p => new OrdenoItemDto
            {
                Fecha = p.Fecha,
                Jornada = p.Jornada.ToString(),
                Litros = p.VolumenLitros,
                Kg = Math.Round(p.VolumenLitros * ZootecniaHelper.FactorDensidadLecheKgPorL, 1)
            }).ToList();

            int totalOrdenosHistorico = prodStats?.TotalOrdenos ?? 0;
            decimal litrosTotal = prodStats?.LitrosTotales ?? 0m;
            double promLitros = totalOrdenosHistorico > 0 ? (double)Math.Round(litrosTotal / totalOrdenosHistorico, 1) : 0;

            // Salud y Tratamientos
            var salud = await _context.RegistrosSalud
                .Include(r => r.Enfermedad)
                .Include(r => r.Tratamientos)
                    .ThenInclude(t => t.Medicamento)
                .Where(r => r.AnimalId == id && !r.IsDeleted)
                .OrderByDescending(r => r.FechaDeteccion)
                .AsNoTracking()
                .ToListAsync();

            var saludDtos = new List<SaludItemDto>();
            foreach (var r in salud)
            {
                foreach (var t in r.Tratamientos)
                {
                    var diasRet = t.Medicamento?.DiasRetiroLeche ?? 0;
                    var finRet = r.FechaDeteccion.Date.AddDays(diasRet);
                    bool enRet = diasRet > 0 && hoyLocal <= finRet;
                    int rest = enRet ? (finRet - hoyLocal).Days + 1 : 0;

                    saludDtos.Add(new SaludItemDto
                    {
                        Fecha = r.FechaDeteccion,
                        Enfermedad = r.Enfermedad?.Nombre ?? "Diagnóstico",
                        Medicamento = t.Medicamento?.NombreComercial ?? "Medicamento",
                        Dosis = t.DosisAplicada,
                        DiasRetiro = diasRet,
                        EnRetiro = enRet,
                        FinRetiro = finRet,
                        DiasRestantes = rest
                    });
                }
            }

            // Reproducción usando máquina de estados real
            var reproEntities = await _context.RegistrosReproductivos
                .Where(r => r.AnimalId == id && !r.IsDeleted)
                .OrderByDescending(r => r.FechaEvento)
                .ThenByDescending(r => r.CreatedAt)
                .AsNoTracking()
                .ToListAsync();

            foreach (var r in reproEntities) r.Animal = animal;
            var estadosActivos = ZootecniaHelper.EvaluarReproduccion(reproEntities, hoyLocal)
                .ToDictionary(s => s.Id, s => s);

            var torosIds = reproEntities.Where(r => r.ToroId.HasValue).Select(r => r.ToroId!.Value).Distinct().ToList();
            var torosNombres = torosIds.Count == 0
                ? new Dictionary<Guid, string>()
                : await _context.Animales
                    .IgnoreQueryFilters()
                    .Where(a => torosIds.Contains(a.Id))
                    .ToDictionaryAsync(a => a.Id, a => a.Identificacion);

            var reproDtos = reproEntities.Select(r =>
            {
                DateTime? fParto = null;
                int? diasP = null;
                if (estadosActivos.TryGetValue(r.Id, out var activo))
                {
                    fParto = activo.FechaEstimadaParto;
                    diasP = activo.DiasRestantesParto;
                }

                return new ReproItemDto
                {
                    Fecha = r.FechaEvento,
                    TipoEvento = r.TipoEvento,
                    Toro = r.ToroId.HasValue && torosNombres.TryGetValue(r.ToroId.Value, out var tn) ? tn : null,
                    Observaciones = r.Observaciones,
                    ProyeccionParto = fParto,
                    DiasParaParto = diasP
                };
            }).ToList();

            var result = new AnimalDossierDto
            {
                Id = animal.Id,
                Identificacion = animal.Identificacion,
                Raza = animal.Raza?.Nombre ?? "Mestizo",
                RazaFotoUrl = WebUiHelpers.GetBreedImage(animal.Raza?.Nombre),
                Sexo = animal.Sexo.ToString(),
                FechaNacimiento = animal.FechaNacimiento,
                EdadMeses = edad,
                UGM = ugm,
                EstadoSalud = animal.Estado.ToString(),
                Finca = animal.Finca?.Nombre ?? "Finca",
                Propietario = animal.Finca?.UsuarioApp?.Nombre ?? "Ganadero",
                Telefono = animal.Finca?.UsuarioApp?.Telefono ?? "N/D",
                Municipio = animal.Finca?.Municipio?.Nombre ?? "Chinandega",
                MadreArete = madreArete,
                PadreArete = padreArete,
                TotalOrdenos = totalOrdenosHistorico,
                LitrosTotales = litrosTotal,
                PromedioLitros = promLitros,
                HistorialOrdeno = ordenos,
                HistorialSalud = saludDtos,
                HistorialReproductivo = reproDtos,
                HistorialPesaje = pesajes
            };

            return new JsonResult(result);
        }

        public async Task<IActionResult> OnGetExportCsvAsync()
        {
            var entities = await BuildFilteredQuery()
                .OrderByDescending(a => a.CreatedAt)
                .AsNoTracking()
                .ToListAsync();

            var exportList = await MapAnimalListDtosAsync(entities);

            var sb = new StringBuilder();
            sb.AppendLine("Identificacion,Finca,Propietario,Raza,Sexo,Edad_Meses,Carga_UGM,Estado_Salud,Retiro_Sanitario_Activo,Medicamento,Dias_Restantes");

            foreach (var a in exportList)
            {
                sb.AppendLine($"{WebUiHelpers.EscapeCsv(a.Identificacion)},{WebUiHelpers.EscapeCsv(a.FincaNombre)},{WebUiHelpers.EscapeCsv(a.Propietario)},{WebUiHelpers.EscapeCsv(a.Raza)},{WebUiHelpers.EscapeCsv(a.Sexo)},{a.EdadMeses},{a.UGM.ToString(System.Globalization.CultureInfo.InvariantCulture)},{WebUiHelpers.EscapeCsv(a.EstadoSalud)},{(a.TieneRetiroActivo ? "SI" : "NO")},{WebUiHelpers.EscapeCsv(a.MedicamentoActivo ?? "N/A")},{a.DiasRetiroRestantes}");
            }

            var bytes = Encoding.UTF8.GetPreamble().Concat(Encoding.UTF8.GetBytes(sb.ToString())).ToArray();
            return File(bytes, "text/csv", $"padron_bovino_{ZootecniaHelper.AhoraNicaragua():yyyyMMdd_HHmm}.csv");
        }

        public async Task<IActionResult> OnGetExportWordAsync()
        {
            var ahoraLocal = ZootecniaHelper.AhoraNicaragua();
            var entities = await BuildFilteredQuery()
                .OrderByDescending(a => a.CreatedAt)
                .AsNoTracking()
                .ToListAsync();

            var exportList = await MapAnimalListDtosAsync(entities);
            int hembras = exportList.Count(a => a.Sexo == "Hembra");
            int machos = exportList.Count - hembras;
            double totalUgm = Math.Round(exportList.Sum(a => a.UGM), 1);
            int enRetiro = exportList.Count(a => a.TieneRetiroActivo);
            decimal totalLitros = Math.Round(exportList.Sum(a => a.LitrosTotales), 1);

            var filtrosActivos = new List<string>();
            if (!string.IsNullOrWhiteSpace(Search)) filtrosActivos.Add($"Búsqueda: {Search}");
            if (!string.IsNullOrWhiteSpace(Finca) && Finca != "All") filtrosActivos.Add($"Finca: {Finca}");
            if (!string.IsNullOrWhiteSpace(Sexo) && Sexo != "All") filtrosActivos.Add($"Sexo: {Sexo}");
            if (!string.IsNullOrWhiteSpace(Estado) && Estado != "All") filtrosActivos.Add($"Estado: {Estado}");
            if (!string.IsNullOrWhiteSpace(Raza) && Raza != "All") filtrosActivos.Add($"Raza: {Raza}");
            string filtroTexto = filtrosActivos.Count > 0 ? string.Join(" · ", filtrosActivos) : "Sin filtros (Padrón completo activo)";

            var doc = new WordDocumentBuilder("Padrón Oficial de Ganado Bovino — Ganadería NIC", landscape: true)
                .AddInstitutionalBanner(
                    "Padrón Oficial de Ganado Bovino",
                    "Inventario individual, biometría UGM, bioseguridad sanitaria y acopio histórico",
                    $"Emisión: {ahoraLocal:dd/MM/yyyy HH:mm} CST",
                    $"Total registros: {exportList.Count} cabezas")
                .AddInfoNote($"Filtros aplicados: {filtroTexto}")
                .AddKpiStrip(new[]
                {
                    ("Total Inventario", $"{exportList.Count:N0} cab.", $"Hembras: {hembras} · Machos: {machos}"),
                    ("Carga Zootécnica", $"{totalUgm:N1} UGM", "Estándar FAO/IICA (450 kg)"),
                    ("Retiros Activos", $"{enRetiro} anim.", enRetiro == 0 ? "100% libre de carencia" : "Leche restringida"),
                    ("Acopio Histórico", $"{totalLitros:N1} L", $"{exportList.Sum(a => a.TotalOrdenos):N0} ordeños registrados")
                })
                .AddSectionTitle("Listado Detallado de Semovientes", "Datos consolidados directamente desde PostgreSQL (Neon DB) excluyendo bajas lógicas.")
                .AddTable(
                    headers: new[] { "Arete", "Finca", "Propietario", "Raza", "Sexo", "Edad (m)", "UGM", "Estado", "Retiro / Fármaco", "Leche (L)" },
                    rows: exportList.Select(a => (IReadOnlyList<string>)new[]
                    {
                        a.Identificacion,
                        a.FincaNombre,
                        a.Propietario,
                        a.Raza,
                        a.Sexo,
                        a.EdadMeses.ToString(),
                        a.UGM.ToString("0.0"),
                        a.EstadoSalud,
                        a.TieneRetiroActivo ? $"{a.DiasRetiroRestantes}d ({a.MedicamentoActivo ?? "Fármaco"})" : "Libre",
                        a.LitrosTotales.ToString("N1")
                    }).ToList(),
                    rightAlignCols: new[] { false, false, false, false, false, true, true, false, false, true },
                    colWeightRatios: new[] { 1.1, 1.4, 1.3, 1.1, 0.75, 0.7, 0.65, 0.9, 1.4, 0.85 },
                    totalRow: new[] { "TOTAL", $"{exportList.Select(x => x.FincaNombre).Distinct().Count()} fincas", "—", $"{exportList.Select(x => x.Raza).Distinct().Count()} razas", $"{hembras}H/{machos}M", "—", totalUgm.ToString("N1"), "—", $"{enRetiro} en retiro", totalLitros.ToString("N1") },
                    emptyMessage: "No existen animales activos que coincidan con los filtros seleccionados."
                );

            var docxBytes = doc.Build();
            return File(docxBytes, WordDocumentBuilder.ContentType, $"padron_bovino_{ahoraLocal:yyyyMMdd_HHmm}.docx");
        }
    }
}
