using System.Globalization;
using System.Security.Cryptography;
using System.Text;
using API.Data;
using API.Models;
using API.Services;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.RazorPages;
using Microsoft.EntityFrameworkCore;
using WEB.Helpers;

namespace WEB.Pages.Reports
{
    public class IndexModel : PageModel
    {
        private readonly AgroDbContext _context;

        public IndexModel(AgroDbContext context)
        {
            _context = context;
        }

        // Metadatos Corporativos
        public string ReporteCodigo { get; set; } = "";
        public DateTime FechaEmision { get; set; } = ZootecniaHelper.AhoraNicaragua();
        public string VerificacionSha256 { get; set; } = "";

        // 1. Métricas Macro Zootécnicas
        public int TotalFincas { get; set; }
        public int TotalGanado { get; set; }
        public int TotalHembras { get; set; }
        public int TotalMachos { get; set; }
        public int VacasAdultas { get; set; }
        public int TorosAdultos { get; set; }
        public int NovillosVaquillas { get; set; }
        public int Terneros { get; set; }
        public double UgmVacas { get; set; }
        public double UgmToros { get; set; }
        public double UgmNovillos { get; set; }
        public double UgmTerneros { get; set; }
        public double TotalUGM { get; set; }
        public double PromedioUgmFinca { get; set; }

        // 2. Balance de Acopio Lácteo
        public decimal TotalLitrosHistoricos { get; set; }
        public decimal TotalKgHistoricos { get; set; }
        public double FacturacionUsdTotal { get; set; }
        public double FacturacionNioTotal { get; set; }
        public double PromedioLitrosVaca { get; set; }

        // 3. Farmacovigilancia y Bioseguridad
        public int TotalTratamientos { get; set; }
        public int AnimalesEnRetiroActivo { get; set; }
        public double IndiceInocuidad { get; set; }
        public List<MedicamentoReportDto> TopMedicamentos { get; set; } = new();
        public List<EnfermedadReportDto> TopEnfermedades { get; set; } = new();

        // 4. Eficiencia Reproductiva
        public int TotalEventosReproductivos { get; set; }
        public int GestacionesActivas { get; set; }
        public double TasaPrenez { get; set; }
        public int ProximosPartos30d { get; set; }
        public int VacasEnSecado { get; set; }

        // 5. Pesajes y Rendimiento Ponderal
        public int TotalPesajes { get; set; }
        public double PesoPromedioKg { get; set; }

        // 6. Auditoría y Cobertura Sync en Campo
        public int TotalTransaccionesSync { get; set; }
        public int TotalGanaderosApp { get; set; }
        public int RegistrosConGps { get; set; }

        // 7. Matrices Consolidadas
        public List<FincaConsolidadoDto> FincasConsolidado { get; set; } = new();
        public List<MunicipioConsolidadoDto> MunicipiosConsolidado { get; set; } = new();

        public class FincaConsolidadoDto
        {
            public string Nombre { get; set; } = "";
            public string Ganadero { get; set; } = "";
            public string Telefono { get; set; } = "";
            public string Municipio { get; set; } = "";
            public int TotalAnimales { get; set; }
            public double UGM { get; set; }
            public decimal LitrosAcumulados { get; set; }
            public int Tratamientos { get; set; }
            public bool ConRetiroActivo { get; set; }
        }

        public class MunicipioConsolidadoDto
        {
            public string Municipio { get; set; } = "";
            public int Fincas { get; set; }
            public int Ganado { get; set; }
            public double UGM { get; set; }
            public decimal Litros { get; set; }
        }

        public class MedicamentoReportDto
        {
            public string Nombre { get; set; } = "";
            public string PrincipioActivo { get; set; } = "";
            public int DiasRetiro { get; set; }
            public int Aplicaciones { get; set; }
        }

        public class EnfermedadReportDto
        {
            public string Nombre { get; set; } = "";
            public int Casos { get; set; }
            public double Porcentaje { get; set; }
        }

        public async Task OnGetAsync()
        {
            var ahoraLocal = ZootecniaHelper.AhoraNicaragua();
            var hoyLocal = ahoraLocal.Date;
            FechaEmision = ahoraLocal;
            ReporteCodigo = $"REP-PEC-{ahoraLocal:yyyyMMdd-HHmm}";

            // 1. Fincas, Animales y último pesaje conocido vía agregación SQL
            var fincas = await _context.Fincas
                .Include(f => f.UsuarioApp)
                .Include(f => f.Municipio)
                .Include(f => f.Animales.Where(a => !a.IsDeleted))
                .Where(f => !f.IsDeleted)
                .AsSplitQuery()
                .AsNoTracking()
                .ToListAsync();

            TotalFincas = fincas.Count;
            TotalGanaderosApp = await _context.UsuariosApp.Where(u => !u.IsDeleted).CountAsync();

            var todosAnimales = fincas.SelectMany(f => f.Animales).ToList();
            TotalGanado = todosAnimales.Count;

            var animalIdsActivos = todosAnimales.Select(a => a.Id).ToHashSet();

            var pesosRecientes = animalIdsActivos.Count == 0
                ? new Dictionary<Guid, decimal>()
                : await _context.Pesajes
                    .Where(p => !p.IsDeleted && animalIdsActivos.Contains(p.AnimalId))
                    .GroupBy(p => p.AnimalId)
                    .Select(g => new
                    {
                        AnimalId = g.Key,
                        PesoKg = g.OrderByDescending(x => x.FechaPesaje)
                                  .ThenByDescending(x => x.CreatedAt)
                                  .Select(x => x.PesoKg)
                                  .FirstOrDefault()
                    })
                    .ToDictionaryAsync(x => x.AnimalId, x => x.PesoKg);

            var totalPesajesActivos = animalIdsActivos.Count == 0
                ? 0
                : await _context.Pesajes.CountAsync(p => !p.IsDeleted && animalIdsActivos.Contains(p.AnimalId));

            int hembras = 0, machos = 0, vacas = 0, toros = 0, novillos = 0, terneros = 0;
            double ugmVacas = 0, ugmToros = 0, ugmNovillos = 0, ugmTerneros = 0;

            foreach (var a in todosAnimales)
            {
                if (a.Sexo == SexoAnimal.Hembra) hembras++;
                else machos++;

                decimal? ultimoPeso = pesosRecientes.TryGetValue(a.Id, out var pk) && pk > 0m ? pk : null;
                double ugmAnimal = ZootecniaHelper.CalcularUgm(a, ahoraLocal, ultimoPeso);

                var edad = (ahoraLocal - a.FechaNacimiento).TotalDays / 30.4375;
                if (edad >= 24)
                {
                    if (a.Sexo == SexoAnimal.Macho)
                    {
                        toros++;
                        ugmToros += ugmAnimal;
                    }
                    else
                    {
                        vacas++;
                        ugmVacas += ugmAnimal;
                    }
                }
                else if (edad >= 12)
                {
                    novillos++;
                    ugmNovillos += ugmAnimal;
                }
                else
                {
                    terneros++;
                    ugmTerneros += ugmAnimal;
                }
            }

            TotalHembras = hembras;
            TotalMachos = machos;
            VacasAdultas = vacas;
            TorosAdultos = toros;
            NovillosVaquillas = novillos;
            Terneros = terneros;
            UgmVacas = Math.Round(ugmVacas, 1);
            UgmToros = Math.Round(ugmToros, 1);
            UgmNovillos = Math.Round(ugmNovillos, 1);
            UgmTerneros = Math.Round(ugmTerneros, 1);
            TotalUGM = Math.Round(UgmVacas + UgmToros + UgmNovillos + UgmTerneros, 1);
            PromedioUgmFinca = TotalFincas > 0 ? Math.Round(TotalUGM / TotalFincas, 1) : 0;

            // 2. Farmacovigilancia y Bioseguridad (primero para excluir leche en retiro de facturación)
            var tratamientosBase = _context.Tratamientos
                .Where(t => t.RegistroSalud != null && !t.RegistroSalud.IsDeleted && animalIdsActivos.Contains(t.RegistroSalud.AnimalId));

            TotalTratamientos = await tratamientosBase.CountAsync();

            var maxDiasRetiro = Math.Max(120, await _context.Medicamentos.Select(m => (int?)m.DiasRetiroLeche).MaxAsync() ?? 120);
            var tratamientosRetiroTodos = animalIdsActivos.Count == 0
                ? new List<Tratamiento>()
                : await tratamientosBase
                    .Include(t => t.Medicamento)
                    .Include(t => t.RegistroSalud)
                        .ThenInclude(r => r!.Animal)
                    .Where(t => t.Medicamento != null && t.Medicamento.DiasRetiroLeche > 0)
                    .AsNoTracking()
                    .ToListAsync();

            var tratamientosRetiroPorAnimal = tratamientosRetiroTodos
                .Where(t => t.RegistroSalud != null)
                .GroupBy(t => t.RegistroSalud!.AnimalId)
                .ToDictionary(g => g.Key, g => g.ToList());

            var haceVentanaRetiro = hoyLocal.AddDays(-(maxDiasRetiro + 1));
            var retirosActivos = ZootecniaHelper.EvaluarRetirosActivos(
                tratamientosRetiroTodos.Where(t => t.RegistroSalud!.FechaDeteccion >= haceVentanaRetiro),
                hoyLocal);
            var animalIdsEnRetiro = retirosActivos.Keys.ToHashSet();

            AnimalesEnRetiroActivo = animalIdsEnRetiro.Count;
            IndiceInocuidad = TotalGanado > 0 ? ZootecniaHelper.SafePct(TotalGanado - AnimalesEnRetiroActivo, TotalGanado) : 100.0;

            // 3. Acopio Lácteo (excluye leche en retiro sanitario + rendimiento real L/vaca/día)
            var prodsActivas = animalIdsActivos.Count == 0
                ? new List<(Guid AnimalId, DateTime Fecha, decimal VolumenLitros)>()
                : (await _context.ProduccionLeche
                    .Where(p => !p.IsDeleted && animalIdsActivos.Contains(p.AnimalId))
                    .Select(p => new { p.AnimalId, p.Fecha, p.VolumenLitros })
                    .AsNoTracking()
                    .ToListAsync())
                    .Select(p => (p.AnimalId, p.Fecha, p.VolumenLitros))
                    .ToList();

            var prodsPorAnimal = new Dictionary<Guid, decimal>();
            decimal totalLitrosAptos = 0m;
            foreach (var p in prodsActivas)
            {
                bool enRetiro = tratamientosRetiroPorAnimal.TryGetValue(p.AnimalId, out var tl) &&
                                ZootecniaHelper.EsFechaEnRetiro(tl, p.Fecha.Date);
                if (!enRetiro)
                {
                    totalLitrosAptos += p.VolumenLitros;
                    prodsPorAnimal[p.AnimalId] = (prodsPorAnimal.TryGetValue(p.AnimalId, out var acc) ? acc : 0m) + p.VolumenLitros;
                }
            }

            TotalLitrosHistoricos = Math.Round(totalLitrosAptos, 1);
            TotalKgHistoricos = Math.Round(TotalLitrosHistoricos * ZootecniaHelper.FactorDensidadLecheKgPorL, 1);
            FacturacionUsdTotal = Math.Round((double)TotalLitrosHistoricos * (double)ZootecniaHelper.PrecioLitroLecheRefUsd, 2);
            FacturacionNioTotal = Math.Round(FacturacionUsdTotal * (double)ZootecniaHelper.TipoCambioNioPorUsd, 2);

            var rendPorVacaDia = prodsActivas
                .GroupBy(p => (p.AnimalId, p.Fecha.Date))
                .Select(g => (double)g.Sum(x => x.VolumenLitros))
                .ToList();
            PromedioLitrosVaca = rendPorVacaDia.Count > 0 ? Math.Round(rendPorVacaDia.Average(), 1) : 0;

            TopMedicamentos = await tratamientosBase
                .GroupBy(t => new
                {
                    Nombre = t.Medicamento != null ? t.Medicamento.NombreComercial : "Medicamento Genérico",
                    Principio = t.Medicamento != null ? (t.Medicamento.PrincipioActivo ?? "N/D") : "N/D",
                    Dias = t.Medicamento != null ? t.Medicamento.DiasRetiroLeche : 0
                })
                .Select(g => new MedicamentoReportDto
                {
                    Nombre = g.Key.Nombre,
                    PrincipioActivo = g.Key.Principio,
                    DiasRetiro = g.Key.Dias,
                    Aplicaciones = g.Count()
                })
                .OrderByDescending(m => m.Aplicaciones)
                .Take(5)
                .ToListAsync();

            // Agrupación correcta por RegistroSalud (casos clínicos reales, sin duplicar por múltiples medicamentos)
            var saludActivaBase = _context.RegistrosSalud
                .Where(r => !r.IsDeleted && animalIdsActivos.Contains(r.AnimalId));
            var totalCasosSalud = await saludActivaBase.CountAsync();
            var enfGrupos = await saludActivaBase
                .GroupBy(r => r.Enfermedad != null ? r.Enfermedad.Nombre : "Diagnóstico General")
                .Select(g => new { Nombre = g.Key, Casos = g.Count() })
                .OrderByDescending(x => x.Casos)
                .Take(5)
                .ToListAsync();

            TopEnfermedades = enfGrupos.Select(e => new EnfermedadReportDto
            {
                Nombre = e.Nombre,
                Casos = e.Casos,
                Porcentaje = ZootecniaHelper.SafePct(e.Casos, totalCasosSalud)
            }).ToList();

            // 4. Eficiencia Reproductiva (ventana 420d y denominador hembras >= 15m)
            try
            {
                var hace420DiasLocal = hoyLocal.AddDays(-420);
                TotalEventosReproductivos = await _context.RegistrosReproductivos
                    .CountAsync(r => !r.IsDeleted && animalIdsActivos.Contains(r.AnimalId));

                var reprosRecientes = await _context.RegistrosReproductivos
                    .Include(r => r.Animal)
                    .Where(r => !r.IsDeleted && animalIdsActivos.Contains(r.AnimalId) && r.FechaEvento >= hace420DiasLocal)
                    .AsNoTracking()
                    .ToListAsync();

                var estadosRepro = ZootecniaHelper.EvaluarReproduccion(reprosRecientes, hoyLocal);
                var hembrasVientre = todosAnimales.Count(a => a.Sexo == SexoAnimal.Hembra && ZootecniaHelper.CalcularEdadMeses(a.FechaNacimiento, ahoraLocal) >= 15.0);

                GestacionesActivas = estadosRepro.Count(e => e.ConfirmadaPrenez);
                TasaPrenez = ZootecniaHelper.SafePct(GestacionesActivas, hembrasVientre, cap: 100);
                ProximosPartos30d = estadosRepro.Count(e => e.DiasRestantesParto >= 0 && e.DiasRestantesParto <= 30);
                VacasEnSecado = estadosRepro.Count(e => hoyLocal >= e.FechaEstimadaSecado && e.DiasRestantesParto > 0);
            }
            catch (Exception ex)
            {
                Console.WriteLine($"[LOG REPRO REPORTE]: {ex.Message}");
            }

            // 5. Pesajes (promedio sobre el último peso vigente por animal activo, sin sobreponderar históricos)
            TotalPesajes = totalPesajesActivos;
            PesoPromedioKg = pesosRecientes.Count > 0 ? Math.Round((double)pesosRecientes.Values.Average(), 1) : 0;

            // 6. Auditoría y Cobertura Sync en Campo (conteos directos en SQL)
            TotalTransaccionesSync = await _context.AuditoriaLogs.CountAsync();
            RegistrosConGps = await _context.AuditoriaLogs.CountAsync(s => s.Latitud.HasValue && s.Longitud.HasValue);

            // 7. Consolidado por Finca y Municipio (tratamientos agregados en SQL)
            var tratPorAnimal = await tratamientosBase
                .GroupBy(t => t.RegistroSalud!.AnimalId)
                .Select(g => new { AnimalId = g.Key, Conteo = g.Count() })
                .ToDictionaryAsync(x => x.AnimalId, x => x.Conteo);

            FincasConsolidado = fincas.Select(f =>
            {
                double ugmFinca = 0;
                decimal litsFinca = 0;
                int tratFinca = 0;
                bool conRetiro = false;

                foreach (var a in f.Animales)
                {
                    decimal? ultimoPeso = pesosRecientes.TryGetValue(a.Id, out var pk) && pk > 0m ? pk : null;
                    ugmFinca += ZootecniaHelper.CalcularUgm(a, ahoraLocal, ultimoPeso);

                    if (prodsPorAnimal.TryGetValue(a.Id, out var l)) litsFinca += l;
                    if (tratPorAnimal.TryGetValue(a.Id, out var tr)) tratFinca += tr;
                    if (animalIdsEnRetiro.Contains(a.Id)) conRetiro = true;
                }

                return new FincaConsolidadoDto
                {
                    Nombre = f.Nombre,
                    Ganadero = f.UsuarioApp?.Nombre ?? "N/D",
                    Telefono = f.UsuarioApp?.Telefono ?? "N/D",
                    Municipio = f.Municipio?.Nombre ?? "Chinandega",
                    TotalAnimales = f.Animales.Count,
                    UGM = Math.Round(ugmFinca, 1),
                    LitrosAcumulados = litsFinca,
                    Tratamientos = tratFinca,
                    ConRetiroActivo = conRetiro
                };
            }).OrderByDescending(f => f.LitrosAcumulados).ToList();

            MunicipiosConsolidado = FincasConsolidado
                .GroupBy(f => f.Municipio)
                .Select(g => new MunicipioConsolidadoDto
                {
                    Municipio = g.Key,
                    Fincas = g.Count(),
                    Ganado = g.Sum(x => x.TotalAnimales),
                    UGM = Math.Round(g.Sum(x => x.UGM), 1),
                    Litros = g.Sum(x => x.LitrosAcumulados)
                })
                .OrderByDescending(m => m.Ganado)
                .ToList();

            var digestPayload = $"{ReporteCodigo}|{FechaEmision:O}|{TotalFincas}|{TotalGanado}|{TotalUGM.ToString("F1", CultureInfo.InvariantCulture)}|{TotalLitrosHistoricos.ToString("F1", CultureInfo.InvariantCulture)}|{TotalTratamientos}";
            VerificacionSha256 = Convert.ToHexString(SHA256.HashData(Encoding.UTF8.GetBytes(digestPayload)))[..16];
        }

        public async Task<IActionResult> OnGetExportCsvAsync()
        {
            var ahoraLocal = ZootecniaHelper.AhoraNicaragua();
            var hoyLocal = ahoraLocal.Date;
            var hace120DiasLocal = hoyLocal.AddDays(-120);
            var reporteCodigo = $"REP-PEC-{ahoraLocal:yyyyMMdd-HHmm}";

            var fincas = await _context.Fincas
                .Include(f => f.UsuarioApp)
                .Include(f => f.Municipio)
                .Include(f => f.Animales.Where(a => !a.IsDeleted))
                .Where(f => !f.IsDeleted)
                .AsSplitQuery()
                .AsNoTracking()
                .ToListAsync();

            var pesosRecientes = await _context.Pesajes
                .Where(p => !p.IsDeleted)
                .GroupBy(p => p.AnimalId)
                .Select(g => new
                {
                    AnimalId = g.Key,
                    PesoKg = g.OrderByDescending(x => x.FechaPesaje).Select(x => x.PesoKg).FirstOrDefault()
                })
                .ToDictionaryAsync(x => x.AnimalId, x => x.PesoKg);

            var prodsPorAnimal = await _context.ProduccionLeche
                .Where(p => !p.IsDeleted)
                .GroupBy(p => p.AnimalId)
                .Select(g => new { AnimalId = g.Key, Litros = g.Sum(p => p.VolumenLitros) })
                .ToDictionaryAsync(x => x.AnimalId, x => x.Litros);

            var tratamientosBase = _context.Tratamientos
                .Where(t => t.RegistroSalud != null && !t.RegistroSalud.IsDeleted);

            var tratPorAnimal = await tratamientosBase
                .GroupBy(t => t.RegistroSalud!.AnimalId)
                .Select(g => new { AnimalId = g.Key, Conteo = g.Count() })
                .ToDictionaryAsync(x => x.AnimalId, x => x.Conteo);

            var tratamientosRetiro = await tratamientosBase
                .Include(t => t.Medicamento)
                .Include(t => t.RegistroSalud)
                    .ThenInclude(r => r!.Animal)
                .Where(t => t.Medicamento != null &&
                            t.Medicamento.DiasRetiroLeche > 0 &&
                            t.RegistroSalud!.FechaDeteccion >= hace120DiasLocal)
                .AsNoTracking()
                .ToListAsync();

            var animalIdsEnRetiro = ZootecniaHelper.EvaluarRetirosActivos(tratamientosRetiro, hoyLocal).Keys.ToHashSet();

            var filas = fincas.Select(f =>
            {
                double ugmFinca = 0;
                decimal litsFinca = 0;
                int tratFinca = 0;
                bool conRetiro = false;

                foreach (var a in f.Animales)
                {
                    decimal? ultimoPeso = pesosRecientes.TryGetValue(a.Id, out var pk) && pk > 0m ? pk : null;
                    ugmFinca += ZootecniaHelper.CalcularUgm(a, ahoraLocal, ultimoPeso);
                    if (prodsPorAnimal.TryGetValue(a.Id, out var l)) litsFinca += l;
                    if (tratPorAnimal.TryGetValue(a.Id, out var tr)) tratFinca += tr;
                    if (animalIdsEnRetiro.Contains(a.Id)) conRetiro = true;
                }

                return new FincaConsolidadoDto
                {
                    Nombre = f.Nombre,
                    Ganadero = f.UsuarioApp?.Nombre ?? "N/D",
                    Telefono = f.UsuarioApp?.Telefono ?? "N/D",
                    Municipio = f.Municipio?.Nombre ?? "Chinandega",
                    TotalAnimales = f.Animales.Count,
                    UGM = Math.Round(ugmFinca, 1),
                    LitrosAcumulados = litsFinca,
                    Tratamientos = tratFinca,
                    ConRetiroActivo = conRetiro
                };
            }).OrderByDescending(f => f.LitrosAcumulados).ToList();

            var totalUgm = Math.Round(filas.Sum(x => x.UGM), 1);
            var totalLitros = filas.Sum(x => x.LitrosAcumulados);
            var totalTrat = filas.Sum(x => x.Tratamientos);
            var digestPayload = $"{reporteCodigo}|{ahoraLocal:O}|{filas.Count}|{filas.Sum(x => x.TotalAnimales)}|{totalUgm.ToString("F1", CultureInfo.InvariantCulture)}|{totalLitros.ToString("F1", CultureInfo.InvariantCulture)}|{totalTrat}";
            var hash = Convert.ToHexString(SHA256.HashData(Encoding.UTF8.GetBytes(digestPayload)))[..16];

            var sb = new StringBuilder();
            sb.AppendLine("Reporte Consolidado Pecuario - Ganadería NIC");
            sb.AppendLine($"Codigo: {reporteCodigo}");
            sb.AppendLine($"Fecha Emision: {ahoraLocal:yyyy-MM-dd HH:mm:ss} CST (UTC-6)");
            sb.AppendLine($"Hash SHA-256: {hash}");
            sb.AppendLine();
            sb.AppendLine("Finca,Ganadero,Telefono,Municipio,Animales_Cabezas,Carga_UGM,Litros_Acumulados,Tratamientos,Retiro_Sanitario");

            foreach (var f in filas)
            {
                sb.AppendLine($"{WebUiHelpers.EscapeCsv(f.Nombre)},{WebUiHelpers.EscapeCsv(f.Ganadero)},{WebUiHelpers.EscapeCsv(f.Telefono)},{WebUiHelpers.EscapeCsv(f.Municipio)},{f.TotalAnimales},{f.UGM.ToString(CultureInfo.InvariantCulture)},{f.LitrosAcumulados.ToString(CultureInfo.InvariantCulture)},{f.Tratamientos},{(f.ConRetiroActivo ? "ACTIVO" : "LIBRE")}");
            }

            var bytes = Encoding.UTF8.GetPreamble().Concat(Encoding.UTF8.GetBytes(sb.ToString())).ToArray();
            return File(bytes, "text/csv", $"reporte_ejecutivo_pecuario_{ahoraLocal:yyyyMMdd_HHmm}.csv");
        }

        public async Task<IActionResult> OnGetExportWordAsync()
        {
            await OnGetAsync();

            var doc = new WordDocumentBuilder($"Informe Ejecutivo Pecuario — {ReporteCodigo}", landscape: false)
                .AddInstitutionalBanner(
                    "Informe Ejecutivo & Balance Zootécnico Regional",
                    "Departamento de Chinandega (NI-CI) · Ganadería NIC (.NET 9)",
                    $"Código: {ReporteCodigo}",
                    $"Emisión: {FechaEmision:dd/MM/yyyy HH:mm} CST · SHA-256: {VerificacionSha256}")
                .AddKpiStrip(new[]
                {
                    ("Unidades Productivas", $"{TotalFincas} fincas", $"{TotalGanaderosApp} ganaderos app"),
                    ("Censo Bovino", $"{TotalGanado:N0} cab.", $"H: {TotalHembras} · M: {TotalMachos}"),
                    ("Carga Zootécnica", $"{TotalUGM:N1} UGM", $"{PromedioUgmFinca:N1} UGM / finca"),
                    ("Acopio Apto", $"{TotalLitrosHistoricos:N1} L", $"{PromedioLitrosVaca:0.0} L/vaca/día"),
                    ("Inocuidad Láctea", $"{IndiceInocuidad:0.0}%", $"{AnimalesEnRetiroActivo} en retiro")
                })
                .AddInfoNote($"Facturación comercializable estimada: ${FacturacionUsdTotal:N2} USD (C$ {FacturacionNioTotal:N2} NIO) · Tasa de preñez confirmada: {TasaPrenez:0.0}% ({GestacionesActivas} vientres) · Peso promedio vigente: {PesoPromedioKg:0.0} kg ({TotalPesajes} pesajes).")
                .AddSectionTitle("1. Estructura Demográfica del Hato y Equivalencias UGM", "Estándar FAO/IICA priorizando el último pesaje determinista por animal activo.")
                .AddTable(
                    headers: new[] { "Categoría Zootécnica", "Rango Etario / Sexo", "Factor Estándar", "Cabezas", "Carga (UGM)" },
                    rows: new List<IReadOnlyList<string>>
                    {
                        new[] { "Vacas Adultas", "Hembras ≥ 24 meses", "1.0 UGM / peso", VacasAdultas.ToString("N0"), UgmVacas.ToString("N1") },
                        new[] { "Toros Reproductores", "Machos ≥ 24 meses", "1.2 UGM / peso", TorosAdultos.ToString("N0"), UgmToros.ToString("N1") },
                        new[] { "Novillos / Vaquillas", "12 a 24 meses", "0.7 UGM / peso", NovillosVaquillas.ToString("N0"), UgmNovillos.ToString("N1") },
                        new[] { "Terneros / Terneras", "Menores a 12 meses", "0.4 UGM / peso", Terneros.ToString("N0"), UgmTerneros.ToString("N1") }
                    },
                    rightAlignCols: new[] { false, false, false, true, true },
                    colWeightRatios: new[] { 1.6, 1.4, 1.1, 0.8, 0.9 },
                    totalRow: new[] { "TOTAL CONSOLIDADO REGIONAL", "—", "—", TotalGanado.ToString("N0"), TotalUGM.ToString("N1") }
                )
                .AddSectionTitle("2. Distribución Territorial y Balance Lácteo Municipal")
                .AddTable(
                    headers: new[] { "Municipio", "Fincas", "Ganado (cab.)", "Carga (UGM)", "Acopio Apto (L)" },
                    rows: MunicipiosConsolidado.Select(m => (IReadOnlyList<string>)new[]
                    {
                        m.Municipio, m.Fincas.ToString(), m.Ganado.ToString("N0"), m.UGM.ToString("N1"), m.Litros.ToString("N1")
                    }).ToList(),
                    rightAlignCols: new[] { false, true, true, true, true },
                    colWeightRatios: new[] { 2.0, 0.8, 1.0, 1.0, 1.2 },
                    totalRow: new[] { "TOTAL DEPARTAMENTAL", TotalFincas.ToString(), TotalGanado.ToString("N0"), TotalUGM.ToString("N1"), TotalLitrosHistoricos.ToString("N1") }
                )
                .AddSectionTitle("3. Farmacovigilancia y Perfil Epidemiológico")
                .AddTable(
                    headers: new[] { "Medicamento Aplicado", "Principio Activo", "Días Carencia", "Aplicaciones" },
                    rows: TopMedicamentos.Select(m => (IReadOnlyList<string>)new[]
                    {
                        m.Nombre, m.PrincipioActivo, $"{m.DiasRetiro} d", m.Aplicaciones.ToString()
                    }).ToList(),
                    rightAlignCols: new[] { false, false, true, true },
                    emptyMessage: "Sin tratamientos farmacológicos registrados."
                )
                .AddTable(
                    headers: new[] { "Enfermedad / Diagnóstico Clínico", "Casos Reales", "Participación (%)" },
                    rows: TopEnfermedades.Select(e => (IReadOnlyList<string>)new[]
                    {
                        e.Nombre, e.Casos.ToString(), $"{e.Porcentaje:0.0}%"
                    }).ToList(),
                    rightAlignCols: new[] { false, true, true },
                    emptyMessage: "Sin registros clínicos de morbilidad."
                )
                .AddSectionTitle("4. Matriz Consolidada de Unidades Productivas Pecuarias")
                .AddTable(
                    headers: new[] { "Finca", "Ganadero", "Municipio", "Censo", "UGM", "Acopio (L)", "Estado" },
                    rows: FincasConsolidado.Select(f => (IReadOnlyList<string>)new[]
                    {
                        f.Nombre, f.Ganadero, f.Municipio, f.TotalAnimales.ToString(), f.UGM.ToString("N1"), f.LitrosAcumulados.ToString("N1"), f.ConRetiroActivo ? "En Retiro" : "Conforme"
                    }).ToList(),
                    rightAlignCols: new[] { false, false, false, true, true, true, false },
                    colWeightRatios: new[] { 1.4, 1.3, 1.1, 0.65, 0.65, 0.9, 0.85 },
                    emptyMessage: "Sin fincas activas registradas."
                )
                .AddSignatureBlock(
                    "Dr. Supervisor Médico Veterinario",
                    "Comisión Regional de Sanidad Pecuaria · Reg. VET-NI-2026",
                    "Ing. Director de Gestión Zootécnica",
                    $"Ganadería NIC · Sello SHA-256: {VerificacionSha256}");

            return File(doc.Build(), WordDocumentBuilder.ContentType, $"informe_ejecutivo_pecuario_{FechaEmision:yyyyMMdd_HHmm}.docx");
        }
    }
}
