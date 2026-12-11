using API.Data;
using API.Models;
using API.Services;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.RazorPages;
using Microsoft.EntityFrameworkCore;

namespace WEB.Pages.Farms
{
    public class DetailsModel : PageModel
    {
        private readonly AgroDbContext _context;

        public DetailsModel(AgroDbContext context)
        {
            _context = context;
        }

        public Finca? Finca { get; set; }
        public int TotalAnimales { get; set; }
        public int TotalToros { get; set; }
        public int TotalVacas { get; set; }
        public int TotalNovillos { get; set; }
        public int TotalTerneros { get; set; }
        public double TotalUGM { get; set; }

        public List<AnimalDto> AnimalesLista { get; set; } = new();
        public List<ProduccionHistorialDto> HistorialProduccion { get; set; } = new();
        public List<AlertaFincaDto> AlertasMedicas { get; set; } = new();

        public List<string> Leche30dLabels { get; set; } = new();
        public List<decimal> Leche30dAptaLitros { get; set; } = new();
        public List<decimal> Leche30dDescarteLitros { get; set; } = new();
        public List<string> RazasLabels { get; set; } = new();
        public List<int> RazasCounts { get; set; } = new();

        public class AnimalDto
        {
            public Guid Id { get; set; }
            public string Identificacion { get; set; } = "";
            public string Raza { get; set; } = "";
            public string Sexo { get; set; } = "";
            public int EdadMeses { get; set; }
            public string EstadoSalud { get; set; } = "";
            public double UGM { get; set; }
        }

        public class ProduccionHistorialDto
        {
            public DateTime Fecha { get; set; }
            public string Jornada { get; set; } = "";
            public string Arete { get; set; } = "";
            public decimal Litros { get; set; }
            public decimal Kg { get; set; }
        }

        public class AlertaFincaDto
        {
            public string Arete { get; set; } = "";
            public string Enfermedad { get; set; } = "";
            public string Medicamento { get; set; } = "";
            public int DiasRestantes { get; set; }
            public DateTime FinRetiro { get; set; }
        }

        public async Task<IActionResult> OnGetAsync(Guid? id)
        {
            if (id == null) return RedirectToPage("/Farms/Index");

            Finca = await _context.Fincas
                .Include(f => f.UsuarioApp)
                .Include(f => f.Municipio)
                    .ThenInclude(m => m!.Departamento)
                .Include(f => f.Animales.Where(a => !a.IsDeleted))
                    .ThenInclude(a => a.Raza)
                .AsSplitQuery()
                .AsNoTracking()
                .FirstOrDefaultAsync(f => f.Id == id && !f.IsDeleted);

            if (Finca == null) return NotFound();

            var ahoraLocal = ZootecniaHelper.AhoraNicaragua();
            var hoyLocal = ahoraLocal.Date;
            TotalAnimales = Finca.Animales.Count;

            var animalIds = Finca.Animales.Select(a => a.Id).ToList();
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

            double ugmTotal = 0;
            var animalDtos = new List<AnimalDto>();

            foreach (var a in Finca.Animales)
            {
                var edad = (int)Math.Floor((ahoraLocal - a.FechaNacimiento).TotalDays / 30.4375);

                if (edad >= 24)
                {
                    if (a.Sexo == SexoAnimal.Macho) TotalToros++;
                    else TotalVacas++;
                }
                else if (edad >= 12)
                {
                    TotalNovillos++;
                }
                else
                {
                    TotalTerneros++;
                }

                decimal? ultimoPeso = pesosRecientes.TryGetValue(a.Id, out var pk) && pk > 0m ? pk : null;
                double ugm = ZootecniaHelper.CalcularUgm(a, ahoraLocal, ultimoPeso);
                ugmTotal += ugm;

                animalDtos.Add(new AnimalDto
                {
                    Id = a.Id,
                    Identificacion = a.Identificacion,
                    Raza = a.Raza?.Nombre ?? "Mestizo",
                    Sexo = a.Sexo.ToString(),
                    EdadMeses = edad,
                    EstadoSalud = a.Estado.ToString(),
                    UGM = ugm
                });
            }

            TotalUGM = Math.Round(ugmTotal, 1);
            AnimalesLista = animalDtos.OrderBy(a => a.Identificacion).ToList();

            var razasAgrupadas = AnimalesLista
                .GroupBy(a => a.Raza)
                .OrderByDescending(g => g.Count())
                .ToList();
            RazasLabels = razasAgrupadas.Select(g => g.Key).ToList();
            RazasCounts = razasAgrupadas.Select(g => g.Count()).ToList();

            // Historial de producción de leche
            var prods = await _context.ProduccionLeche
                .Include(p => p.Animal)
                .Where(p => animalIds.Contains(p.AnimalId) && !p.IsDeleted)
                .OrderByDescending(p => p.Fecha)
                .Take(20)
                .AsNoTracking()
                .ToListAsync();

            HistorialProduccion = prods.Select(p => new ProduccionHistorialDto
            {
                Fecha = p.Fecha,
                Jornada = p.Jornada.ToString(),
                Arete = p.Animal?.Identificacion ?? "S/N",
                Litros = p.VolumenLitros,
                Kg = Math.Round(p.VolumenLitros * ZootecniaHelper.FactorDensidadLecheKgPorL, 1)
            }).ToList();

            // Alertas Sanitarias de la Finca (conservando MAX retiro por animal)
            var hace120DiasLocal = hoyLocal.AddDays(-120);
            var tratamientos = animalIds.Count == 0
                ? new List<Tratamiento>()
                : await _context.Tratamientos
                .Include(t => t.Medicamento)
                .Include(t => t.RegistroSalud)
                    .ThenInclude(r => r!.Animal)
                .Include(t => t.RegistroSalud)
                    .ThenInclude(r => r!.Enfermedad)
                .Where(t => t.Medicamento != null &&
                            t.Medicamento.DiasRetiroLeche > 0 &&
                            t.RegistroSalud != null &&
                            animalIds.Contains(t.RegistroSalud.AnimalId) &&
                            !t.RegistroSalud.IsDeleted &&
                            t.RegistroSalud.FechaDeteccion >= hace120DiasLocal)
                .AsNoTracking()
                .ToListAsync();

            var tratamientosPorAnimal = tratamientos
                .Where(t => t.RegistroSalud != null)
                .GroupBy(t => t.RegistroSalud!.AnimalId)
                .ToDictionary(g => g.Key, g => g.ToList());

            var inicio30d = hoyLocal.AddDays(-29);
            var prods30d = animalIds.Count == 0
                ? new List<(Guid AnimalId, DateTime Fecha, decimal VolumenLitros)>()
                : (await _context.ProduccionLeche
                    .Where(p => animalIds.Contains(p.AnimalId) && !p.IsDeleted && p.Fecha >= inicio30d)
                    .Select(p => new { p.AnimalId, p.Fecha, p.VolumenLitros })
                    .AsNoTracking()
                    .ToListAsync())
                    .Select(x => (x.AnimalId, x.Fecha, x.VolumenLitros))
                    .ToList();

            var aptaPorDia = new Dictionary<DateTime, decimal>();
            var descartePorDia = new Dictionary<DateTime, decimal>();
            foreach (var p in prods30d)
            {
                var d = p.Fecha.Date;
                bool descarte = tratamientosPorAnimal.TryGetValue(p.AnimalId, out var tList) && ZootecniaHelper.EsFechaEnRetiro(tList, d);
                if (descarte)
                {
                    descartePorDia[d] = descartePorDia.GetValueOrDefault(d) + p.VolumenLitros;
                }
                else
                {
                    aptaPorDia[d] = aptaPorDia.GetValueOrDefault(d) + p.VolumenLitros;
                }
            }

            for (int i = 0; i < 30; i++)
            {
                var dia = inicio30d.AddDays(i);
                Leche30dLabels.Add(dia.ToString("dd/MM"));
                Leche30dAptaLitros.Add(Math.Round(aptaPorDia.GetValueOrDefault(dia), 1));
                Leche30dDescarteLitros.Add(Math.Round(descartePorDia.GetValueOrDefault(dia), 1));
            }

            var retirosFinca = ZootecniaHelper.EvaluarRetirosActivos(tratamientos, hoyLocal);
            AlertasMedicas = retirosFinca.Values
                .OrderBy(r => r.DiasRestantes)
                .Select(r => new AlertaFincaDto
                {
                    Arete = r.Identificacion,
                    Enfermedad = r.Enfermedad,
                    Medicamento = r.Medicamento,
                    DiasRestantes = r.DiasRestantes,
                    FinRetiro = r.FechaFinRetiro
                })
                .ToList();

            return Page();
        }
    }
}
