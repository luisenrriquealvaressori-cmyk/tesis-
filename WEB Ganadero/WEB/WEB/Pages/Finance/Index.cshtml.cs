using System.Globalization;
using System.Text;
using API.Data;
using API.Models;
using API.Services;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.RazorPages;
using Microsoft.EntityFrameworkCore;
using WEB.Helpers;

namespace WEB.Pages.Finance
{
    public class IndexModel : PageModel
    {
        private readonly AgroDbContext _context;

        public IndexModel(AgroDbContext context)
        {
            _context = context;
        }

        // Parámetros de Precios & Configuración Económica
        [BindProperty(SupportsGet = true)]
        public decimal PrecioLitroLecheUsd { get; set; } = 0.45m; // $0.45 USD por litro

        [BindProperty(SupportsGet = true)]
        public decimal CostoAlimentacionDiarioPorUgm { get; set; } = 0.80m; // $0.80 USD por UGM al día

        [BindProperty(SupportsGet = true)]
        public string? FincaFilter { get; set; }

        public List<FincaOptionDto> FincasDisponibles { get; set; } = new();

        public class FincaOptionDto
        {
            public Guid Id { get; set; }
            public string Nombre { get; set; } = "";
        }

        // Métricas Financieras Agregadas
        public decimal IngresosLecheMesUsd { get; set; }
        public decimal CostosAlimentacionMesUsd { get; set; }
        public decimal CostosOperativosMesUsd { get; set; }
        public decimal CostosTratamientosMesUsd { get; set; }
        public decimal MargenNetoMesUsd { get; set; }
        public decimal MargenNetoMesNio { get; set; }
        public decimal RentabilidadPorVacaMesUsd { get; set; }
        public decimal PerdidaRetiroSanitarioUsd { get; set; }

        public double TotalUGM { get; set; }
        public int TotalVacasEnProduccion { get; set; }
        public decimal ProduccionTotalMesLitros { get; set; }

        public List<TopVacaRentableDto> TopVacasRentables { get; set; } = new();
        public List<FincaFinancieraDto> DesgloseFincas { get; set; } = new();
        public List<string> MesesHistorico { get; set; } = new();
        public List<decimal> IngresosHistorico { get; set; } = new();
        public List<decimal> CostosHistorico { get; set; } = new();
        public List<decimal> MargenHistorico { get; set; } = new();

        public class TopVacaRentableDto
        {
            public Guid AnimalId { get; set; }
            public string Identificacion { get; set; } = "";
            public string Raza { get; set; } = "";
            public string Finca { get; set; } = "";
            public decimal LitrosMes { get; set; }
            public decimal IngresoBrutoUsd { get; set; }
            public decimal CostoTratamientosUsd { get; set; }
            public decimal MargenNetoUsd { get; set; }
            public double RentabilidadPct { get; set; }
        }

        public class FincaFinancieraDto
        {
            public Guid Id { get; set; }
            public string Nombre { get; set; } = "";
            public string Propietario { get; set; } = "";
            public int TotalAnimales { get; set; }
            public double TotalUGM { get; set; }
            public decimal LitrosMes { get; set; }
            public decimal IngresoTotalUsd { get; set; }
            public decimal CostoTotalUsd { get; set; }
            public decimal MargenNetoUsd { get; set; }
        }

        public async Task OnGetAsync()
        {
            if (PrecioLitroLecheUsd < 0) PrecioLitroLecheUsd = 0;
            if (CostoAlimentacionDiarioPorUgm < 0) CostoAlimentacionDiarioPorUgm = 0;

            var ahoraLocal = ZootecniaHelper.AhoraNicaragua();
            var hoyLocal = ahoraLocal.Date;
            var hace30DiasLocal = hoyLocal.AddDays(-29);
            var primerMesVentanaLocal = new DateTime(hoyLocal.Year, hoyLocal.Month, 1).AddMonths(-5);
            var fechaCorteProdLocal = primerMesVentanaLocal;

            Guid? fincaSeleccionadaId = Guid.TryParse(FincaFilter, out var parsedFincaId) ? parsedFincaId : null;

            FincasDisponibles = await _context.Fincas
                .Where(f => !f.IsDeleted)
                .OrderBy(f => f.Nombre)
                .Select(f => new FincaOptionDto { Id = f.Id, Nombre = f.Nombre })
                .AsNoTracking()
                .ToListAsync();

            // 1. Fincas y Animales (filtrando por finca si corresponde)
            var fincasQuery = _context.Fincas
                .Include(f => f.UsuarioApp)
                .Include(f => f.Animales.Where(a => !a.IsDeleted))
                    .ThenInclude(a => a.Raza)
                .Where(f => !f.IsDeleted);

            if (fincaSeleccionadaId.HasValue)
            {
                fincasQuery = fincasQuery.Where(f => f.Id == fincaSeleccionadaId.Value);
            }

            var fincas = await fincasQuery.AsSplitQuery().AsNoTracking().ToListAsync();
            var animalesPorId = fincas
                .SelectMany(f => f.Animales.Select(a => (Animal: a, FincaNombre: f.Nombre, FincaId: f.Id)))
                .ToDictionary(x => x.Animal.Id, x => x);
            var animalIds = animalesPorId.Keys.ToList();

            var pesosRecientes = animalIds.Count == 0
                ? new Dictionary<Guid, decimal>()
                : await _context.Pesajes
                    .Where(p => animalIds.Contains(p.AnimalId) && !p.IsDeleted)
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

            // 2. Producción láctea real (proyección ligera acotada hasta hoy)
            var mananaLocal = hoyLocal.AddDays(1);
            var producciones6m = animalIds.Count == 0
                ? new List<ProduccionLigera>()
                : await _context.ProduccionLeche
                    .Where(p => !p.IsDeleted && animalIds.Contains(p.AnimalId) && p.Fecha >= fechaCorteProdLocal && p.Fecha < mananaLocal)
                    .Select(p => new ProduccionLigera { AnimalId = p.AnimalId, Fecha = p.Fecha, VolumenLitros = p.VolumenLitros })
                    .AsNoTracking()
                    .ToListAsync();

            // 3. Tratamientos reales (ventana dinámica según máximo días de retiro)
            var maxDiasRetiro = Math.Max(120, await _context.Medicamentos.Select(m => (int?)m.DiasRetiroLeche).MaxAsync() ?? 120);
            var fechaCorteTratLocal = primerMesVentanaLocal.AddDays(-(maxDiasRetiro + 1));
            var tratamientosRecientes = animalIds.Count == 0
                ? new List<Tratamiento>()
                : await _context.Tratamientos
                    .Include(t => t.Medicamento)
                    .Include(t => t.RegistroSalud)
                        .ThenInclude(r => r!.Animal)
                    .Where(t =>
                        t.RegistroSalud != null &&
                        !t.RegistroSalud.IsDeleted &&
                        animalIds.Contains(t.RegistroSalud.AnimalId) &&
                        t.RegistroSalud.FechaDeteccion >= fechaCorteTratLocal)
                    .AsNoTracking()
                    .ToListAsync();

            var tratamientosPorAnimal = tratamientosRecientes
                .Where(t => t.RegistroSalud != null)
                .GroupBy(t => t.RegistroSalud!.AnimalId)
                .ToDictionary(g => g.Key, g => g.ToList());

            bool EnRetiroEnFecha(Guid animalId, DateTime fechaLocal) =>
                tratamientosPorAnimal.TryGetValue(animalId, out var lista) &&
                ZootecniaHelper.EsFechaEnRetiro(lista, fechaLocal);

            // 4. Carga Zootécnica UGM real por finca y global usando últimos pesajes
            double totalUgmCalculada = 0;
            int vacasAdultas = 0;
            var ugmPorFinca = new Dictionary<Guid, double>();

            foreach (var f in fincas)
            {
                double ugmFinca = 0;
                foreach (var a in f.Animales)
                {
                    decimal? ultimoPeso = pesosRecientes.TryGetValue(a.Id, out var pk) && pk > 0m ? pk : null;
                    ugmFinca += ZootecniaHelper.CalcularUgm(a, ahoraLocal, ultimoPeso);

                    var edadMeses = (ahoraLocal - a.FechaNacimiento).TotalDays / 30.4375;
                    if (a.Sexo == SexoAnimal.Hembra && edadMeses >= 24.0)
                    {
                        vacasAdultas++;
                    }
                }
                ugmPorFinca[f.Id] = ugmFinca;
                totalUgmCalculada += ugmFinca;
            }

            TotalUGM = Math.Round(totalUgmCalculada, 1);

            // 5. Producción últimos 30 días separando leche comercializable vs descarte real por retiro
            var producciones30d = producciones6m
                .Where(p => p.Fecha.Date >= hace30DiasLocal)
                .ToList();

            var prods30dAptas = new List<ProduccionLigera>();
            decimal litrosDescarte30d = 0m;
            foreach (var p in producciones30d)
            {
                if (EnRetiroEnFecha(p.AnimalId, p.Fecha.Date))
                {
                    litrosDescarte30d += p.VolumenLitros;
                }
                else
                {
                    prods30dAptas.Add(p);
                }
            }

            var tratamientos30d = tratamientosRecientes
                .Where(t => t.RegistroSalud != null && t.RegistroSalud.FechaDeteccion.Date >= hace30DiasLocal)
                .ToList();

            TotalVacasEnProduccion = Math.Max(vacasAdultas, producciones30d.Select(p => p.AnimalId).Distinct().Count());

            ProduccionTotalMesLitros = Math.Round(prods30dAptas.Sum(p => p.VolumenLitros), 1);
            IngresosLecheMesUsd = Math.Round(ProduccionTotalMesLitros * PrecioLitroLecheUsd, 2);
            PerdidaRetiroSanitarioUsd = Math.Round(litrosDescarte30d * PrecioLitroLecheUsd, 2);

            // 6. Costos reales (alimentación por UGM + tratamientos aplicados en los últimos 30d)
            CostosTratamientosMesUsd = Math.Round(tratamientos30d.Count * 8.50m, 2);
            CostosAlimentacionMesUsd = Math.Round((decimal)TotalUGM * CostoAlimentacionDiarioPorUgm * 30m, 2);
            CostosOperativosMesUsd = Math.Round(CostosAlimentacionMesUsd + CostosTratamientosMesUsd, 2);

            MargenNetoMesUsd = Math.Round(IngresosLecheMesUsd - CostosOperativosMesUsd, 2);
            MargenNetoMesNio = Math.Round(MargenNetoMesUsd * ZootecniaHelper.TipoCambioNioPorUsd, 2);
            RentabilidadPorVacaMesUsd = TotalVacasEnProduccion > 0
                ? Math.Round(MargenNetoMesUsd / TotalVacasEnProduccion, 2)
                : 0m;

            // Pre-agrupar 30d en diccionarios O(1) para evitar re-escaneos por finca y por vaca
            var litrosAptosPorFinca = prods30dAptas
                .Where(p => animalesPorId.ContainsKey(p.AnimalId))
                .GroupBy(p => animalesPorId[p.AnimalId].FincaId)
                .ToDictionary(g => g.Key, g => g.Sum(x => x.VolumenLitros));

            var tratCountPorFinca = tratamientos30d
                .Where(t => t.RegistroSalud?.Animal != null)
                .GroupBy(t => t.RegistroSalud!.Animal!.FincaId)
                .ToDictionary(g => g.Key, g => g.Count());

            var tratCountPorAnimal = tratamientos30d
                .Where(t => t.RegistroSalud != null)
                .GroupBy(t => t.RegistroSalud!.AnimalId)
                .ToDictionary(g => g.Key, g => g.Count());

            // 7. Desglose Real por Finca
            foreach (var f in fincas)
            {
                var litrosFinca = litrosAptosPorFinca.TryGetValue(f.Id, out var lf) ? lf : 0m;
                var ugmFinca = ugmPorFinca.TryGetValue(f.Id, out var ugmVal) ? ugmVal : 0.0;
                var tratFincaUsd = (tratCountPorFinca.TryGetValue(f.Id, out var tc) ? tc : 0) * 8.50m;
                var costoFinca = (decimal)ugmFinca * CostoAlimentacionDiarioPorUgm * 30m + tratFincaUsd;
                var ingresoFinca = litrosFinca * PrecioLitroLecheUsd;

                DesgloseFincas.Add(new FincaFinancieraDto
                {
                    Id = f.Id,
                    Nombre = f.Nombre,
                    Propietario = f.UsuarioApp?.Nombre ?? "Productor",
                    TotalAnimales = f.Animales.Count,
                    TotalUGM = Math.Round(ugmFinca, 1),
                    LitrosMes = Math.Round(litrosFinca, 1),
                    IngresoTotalUsd = Math.Round(ingresoFinca, 2),
                    CostoTotalUsd = Math.Round(costoFinca, 2),
                    MargenNetoUsd = Math.Round(ingresoFinca - costoFinca, 2)
                });
            }
            DesgloseFincas = DesgloseFincas.OrderByDescending(f => f.MargenNetoUsd).ToList();

            // 8. Top Vacas Rentables reales desde producciones30d
            TopVacasRentables = prods30dAptas
                .Where(p => animalesPorId.ContainsKey(p.AnimalId))
                .GroupBy(p => p.AnimalId)
                .Select(g =>
                {
                    var info = animalesPorId[g.Key];
                    var vaca = info.Animal;
                    var litrosMes = Math.Round(g.Sum(p => p.VolumenLitros), 1);
                    var ingreso = litrosMes * PrecioLitroLecheUsd;

                    decimal? ultimoPeso = pesosRecientes.TryGetValue(vaca.Id, out var pk) && pk > 0m ? pk : null;
                    var ugmVaca = ZootecniaHelper.CalcularUgm(vaca, ahoraLocal, ultimoPeso);
                    var costoAlim = (decimal)ugmVaca * CostoAlimentacionDiarioPorUgm * 30m;
                    var costoTrat = (tratCountPorAnimal.TryGetValue(vaca.Id, out var ta) ? ta : 0) * 8.50m;
                    var margen = ingreso - (costoAlim + costoTrat);

                    return new TopVacaRentableDto
                    {
                        AnimalId = vaca.Id,
                        Identificacion = vaca.Identificacion,
                        Raza = vaca.Raza?.Nombre ?? "Bovina",
                        Finca = info.FincaNombre,
                        LitrosMes = litrosMes,
                        IngresoBrutoUsd = Math.Round(ingreso, 2),
                        CostoTratamientosUsd = Math.Round(costoTrat, 2),
                        MargenNetoUsd = Math.Round(margen, 2),
                        RentabilidadPct = ingreso > 0m ? Math.Round((double)(margen / ingreso) * 100.0, 1) : 0.0
                    };
                })
                .OrderByDescending(v => v.MargenNetoUsd)
                .Take(6)
                .ToList();

            // 9. Histórico Real de 6 Meses agrupado en un solo recorrido
            var litrosAptosPorMes = new Dictionary<(int Year, int Month), decimal>();
            foreach (var p in producciones6m)
            {
                var fechaLocal = p.Fecha.Date;
                if (fechaLocal < primerMesVentanaLocal || EnRetiroEnFecha(p.AnimalId, fechaLocal))
                    continue;

                var key = (fechaLocal.Year, fechaLocal.Month);
                litrosAptosPorMes[key] = (litrosAptosPorMes.TryGetValue(key, out var acc) ? acc : 0m) + p.VolumenLitros;
            }

            var tratPorMes = new Dictionary<(int Year, int Month), int>();
            foreach (var t in tratamientosRecientes)
            {
                if (t.RegistroSalud == null) continue;
                var fechaLocal = t.RegistroSalud.FechaDeteccion.Date;
                if (fechaLocal < primerMesVentanaLocal) continue;

                var key = (fechaLocal.Year, fechaLocal.Month);
                tratPorMes[key] = (tratPorMes.TryGetValue(key, out var acc) ? acc : 0) + 1;
            }

            for (int i = 5; i >= 0; i--)
            {
                var mesInicio = new DateTime(hoyLocal.Year, hoyLocal.Month, 1).AddMonths(-i);
                var mesKey = (mesInicio.Year, mesInicio.Month);
                MesesHistorico.Add(mesInicio.ToString("MMM yyyy"));

                decimal litrosMes = litrosAptosPorMes.TryGetValue(mesKey, out var lm) ? lm : 0m;
                int tratMesCount = tratPorMes.TryGetValue(mesKey, out var tm) ? tm : 0;

                int diasActivosMes = (i == 0) ? hoyLocal.Day : DateTime.DaysInMonth(mesInicio.Year, mesInicio.Month);
                decimal ingresoMes = Math.Round(litrosMes * PrecioLitroLecheUsd, 2);
                decimal costoMes = totalUgmCalculada > 0 || tratMesCount > 0
                    ? Math.Round((decimal)totalUgmCalculada * CostoAlimentacionDiarioPorUgm * diasActivosMes + (tratMesCount * 8.50m), 2)
                    : 0m;

                IngresosHistorico.Add(ingresoMes);
                CostosHistorico.Add(costoMes);
                MargenHistorico.Add(Math.Round(ingresoMes - costoMes, 2));
            }
        }

        private sealed class ProduccionLigera
        {
            public Guid AnimalId { get; set; }
            public DateTime Fecha { get; set; }
            public decimal VolumenLitros { get; set; }
        }

        public async Task<IActionResult> OnGetExportCsvAsync()
        {
            await OnGetAsync();

            var sb = new StringBuilder();
            sb.AppendLine("Finca,Propietario,Animales,Carga_UGM,Litros_Mes,Ingreso_USD,Costo_Operativo_USD,Margen_Neto_USD,Estado");
            foreach (var f in DesgloseFincas)
            {
                sb.AppendLine($"{WebUiHelpers.EscapeCsv(f.Nombre)},{WebUiHelpers.EscapeCsv(f.Propietario)},{f.TotalAnimales},{f.TotalUGM.ToString(CultureInfo.InvariantCulture)},{f.LitrosMes.ToString(CultureInfo.InvariantCulture)},{f.IngresoTotalUsd.ToString("F2", CultureInfo.InvariantCulture)},{f.CostoTotalUsd.ToString("F2", CultureInfo.InvariantCulture)},{f.MargenNetoUsd.ToString("F2", CultureInfo.InvariantCulture)},{(f.MargenNetoUsd >= 0 ? "Rentable" : "Deficit")}");
            }

            var bytes = Encoding.UTF8.GetPreamble().Concat(Encoding.UTF8.GetBytes(sb.ToString())).ToArray();
            return File(bytes, "text/csv", $"balance_financiero_fincas_{ZootecniaHelper.AhoraNicaragua():yyyyMMdd_HHmm}.csv");
        }
    }
}
