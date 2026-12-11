using API.Data;
using API.Models;
using API.Services;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.RazorPages;
using Microsoft.EntityFrameworkCore;
using WEB.Helpers;

namespace WEB.Pages
{
    public class IndexModel : PageModel
    {
        private readonly AgroDbContext _context;

        public IndexModel(AgroDbContext context)
        {
            _context = context;
        }

        // ── 1. Censo y Demografía Bovino ──────────────────────────────────────
        public int TotalFincas { get; set; }
        public int TotalAnimales { get; set; }
        public int TotalHembras { get; set; }
        public int TotalMachos { get; set; }
        public double PctHembras { get; set; }
        public double PctMachos { get; set; }

        public int TorosAdultos { get; set; }
        public int VacasAdultas { get; set; }
        public int Vaquillas { get; set; }
        public int Novillos { get; set; }
        public int NovillosVaquillas { get; set; }
        public int Terneros { get; set; }
        public int HembrasVientre { get; set; } // Hembras >= 15 meses
        public double? ProporcionVacaToro { get; set; }
        public double TasaReemplazoPct { get; set; }
        public double ProporcionVacasOrdeno7dPct { get; set; }

        // ── 2. Carga Zootécnica UGM & Pasturas Reales ─────────────────────────
        public double TotalUGM { get; set; }
        public double PromedioUgmPorFinca { get; set; }
        public double AreaTotalManzanas { get; set; }
        public double AreaTotalHectareas { get; set; }
        public double CapacidadTotalUgmPotreros { get; set; }
        public int FincasConPotreros { get; set; }
        public double CoberturaPotrerosPct { get; set; }
        public double? CargaAnimalRealUgmMz { get; set; }
        public double? CargaAnimalRealUgmHa { get; set; }
        public double? PresionForrajeraPct { get; set; }
        public int PotrerosListos { get; set; }
        public int PotrerosOcupados { get; set; }
        public int PotrerosDescanso { get; set; }
        public int PotrerosSobreocupados { get; set; }

        // ── 3. Producción Láctea y Rendimiento (Hoy, Ayer, 7d y 30d) ──────────
        public double ProduccionHoyLitros { get; set; }
        public double ProduccionHoyKg { get; set; }
        public double ProduccionAyerLitros { get; set; }
        public double Produccion7dLitros { get; set; }
        public double PromedioDiario7dLitros { get; set; }
        public double Produccion30dLitros { get; set; }
        public int DiasConRegistro7d { get; set; }
        public double? VariacionVsAyerPct { get; set; }
        public double? VariacionVsProm7dPct { get; set; }
        public int VacasOrdenadasHoy { get; set; }
        public double PromedioLitrosVacaHoy { get; set; }
        public double PromedioLitrosVaca7d { get; set; }
        public double MetaRendimientoLitros { get; set; } = ZootecniaHelper.MetaRendimientoLitrosVaca;
        public double CumplimientoMetaPct { get; set; }
        public double PctJornadaAm30d { get; set; }
        public double PctJornadaPm30d { get; set; }
        public double FacturacionEstimadaUsd { get; set; }
        public double FacturacionEstimadaNio { get; set; }
        public double LecheDescarteEstimadaLitros { get; set; }
        public double LecheDescarte30dLitros { get; set; }

        // ── 4. Bioseguridad, Retiro Sanitario y Morbilidad ────────────────────
        public int AlertasMedicasCount { get; set; }
        public int RetirosHembrasProdCount { get; set; }
        public int RetirosNoLactantesCount { get; set; }
        public double IndiceInocuidadPct { get; set; } // Inocuidad hato lechero o volumen
        public double InocuidadVolumenHoyPct { get; set; }
        public int AnimalesClinicosActivos { get; set; }
        public double PrevalenciaClinicaPct { get; set; }
        public double Morbilidad30dPct { get; set; }
        public double Morbilidad12mPct { get; set; }
        public int CasosNotifObligatoria30d { get; set; }
        public int CasosEnfermedadesHistoricos { get; set; }
        public List<AlertaSanitariaDto> AlertasActivas { get; set; } = new();
        public List<AlertaAccionableDto> AlertasPrioritarias { get; set; } = new();

        // ── 5. Eficiencia Reproductiva y Crecimiento Ponderal (GDP) ───────────
        public int GestacionesActivas { get; set; }
        public int GestacionesConfirmadas { get; set; }
        public int ServiciosPendientesDiag { get; set; }
        public double TasaPrenezConfirmadaPct { get; set; }
        public int ProximosPartos30d { get; set; }
        public int PartosAtrasados { get; set; }
        public int VacasEnSecado { get; set; }
        public int VacasSecadoOrdenadasHoy { get; set; }
        public int NacimientosUltimos12m { get; set; }
        public int PartosRegistrados12m { get; set; }
        public double TasaNatalidadEstimadaPct { get; set; }
        public double? GdpPromedioGramosDia { get; set; }
        public double? GdpJovenesGramosDia { get; set; }
        public int AnimalesConGdp { get; set; }
        public double? PesoPromedioActualKg { get; set; }
        public double CoberturaPesajePct { get; set; }

        // ── 6. Balance Económico Estimado 30d (Modelo Paramétrico Finance) ────
        public decimal IngresosEst30dUsd { get; set; }
        public decimal CostosEst30dUsd { get; set; }
        public decimal PerdidaRetiro30dUsd { get; set; }
        public decimal MargenNetoEst30dUsd { get; set; }
        public decimal MargenNetoEst30dNio { get; set; }
        public double? MargenNetoEst30dPct { get; set; }

        // ── 7. Cobertura Territorial, Adopción Sync & Líderes ─────────────────
        public int MunicipiosActivosCount { get; set; }
        public double CoberturaDepartamentalPct { get; set; }
        public int TotalGanaderosActivos { get; set; }
        public int GanaderosConFinca { get; set; }
        public int GanaderosSinFinca { get; set; }
        public int FincasSync7dCount { get; set; }
        public double AdopcionSync7dPct { get; set; }
        public string MunicipioLiderGanado { get; set; } = "Sin datos";
        public int LiderGanadoCantidad { get; set; }
        public double ConcentracionCr1GanadoPct { get; set; }
        public double ConcentracionCr3GanadoPct { get; set; }
        public string MunicipioLiderGanaderos { get; set; } = "Sin datos";
        public int LiderGanaderosCantidad { get; set; }

        // ── 8. Matrices para Modales y Payload BI Interactivo ─────────────────
        public List<ProduccionDetalleDto> MatrizProduccionHoy { get; set; } = new();
        public List<ProximoPartoDto> MatrizProximosPartos { get; set; } = new();
        public List<MunicipioMasterDto> EstadisticasMunicipios { get; set; } = new();
        public List<FincaPerformanceDto> FincasDesempeno { get; set; } = new();
        public List<string> MunicipiosLista { get; set; } = new();
        public DashboardAnalyticsPayloadDto AnalyticsPayload { get; set; } = new();

        public sealed class DashboardAnalyticsPayloadDto
        {
            public string HoyNicaraguaIso { get; set; } = "";
            public double MetaRendimientoL { get; set; } = ZootecniaHelper.MetaRendimientoLitrosVaca;
            public decimal PrecioLitroUsd { get; set; } = ZootecniaHelper.PrecioLitroLecheRefUsd;
            public decimal CostoAlimUgmDiaUsd { get; set; } = ZootecniaHelper.CostoAlimDiarioUgmRefUsd;
            public decimal CostoTratamientoUsd { get; set; } = ZootecniaHelper.CostoTratamientoRefUsd;
            public decimal TipoCambioNio { get; set; } = ZootecniaHelper.TipoCambioNioPorUsd;
            public decimal DensidadKgL { get; set; } = ZootecniaHelper.FactorDensidadLecheKgPorL;
            public int TotalGanaderosConFincaUnicos { get; set; }
            public int TotalGanaderosSinFinca { get; set; }
            public int TotalGanaderosActivos { get; set; }

            public List<MunicipioMasterDto> Municipios13 { get; set; } = new();
            public List<FincaPerformanceDto> Fincas { get; set; } = new();
            public List<ProduccionDiaMuniDto> Produccion30d { get; set; } = new();
            public List<AnimalAnalyticsPointDto> Animales { get; set; } = new();
            public List<SaludAnalyticsPointDto> CasosSalud { get; set; } = new();
            public List<PartoAnalyticsPointDto> Partos12m { get; set; } = new();
            public List<AlertaAccionableDto> AlertasPrioritarias { get; set; } = new();
        }

        public sealed class AnimalAnalyticsPointDto
        {
            public Guid FId { get; set; }
            public string M { get; set; } = "";
            public string R { get; set; } = "";
            public string Pr { get; set; } = ""; // Leche / Carne / Doble
            public string S { get; set; } = "";  // Hembra / Macho
            public string Cat { get; set; } = ""; // Vaca / Toro / Vaquilla / Novillo / Ternero
            public double Ugm { get; set; }
            public string Ym { get; set; } = "";
            public int Y { get; set; }
            public string Est { get; set; } = "";
            public bool Ret { get; set; }
            public bool HProd { get; set; } // Hembra productiva (>=24m o con ordeños 30d)
            public bool HVien { get; set; } // Hembra en edad reproductiva (>=15m)
            public bool PrC { get; set; }   // Preñez confirmada
            public bool PrS { get; set; }   // Servicio pendiente diagnóstico
            public bool Sec { get; set; }   // En secado
            public int? Dp { get; set; }    // Días restantes parto (<0 atrasado)
            public double? Peso { get; set; }
            public double? Gdp { get; set; }
            public bool Joven { get; set; } // <24m
        }

        public sealed class ProduccionDiaMuniDto
        {
            public string F { get; set; } = ""; // yyyy-MM-dd
            public string M { get; set; } = "";
            public Guid FId { get; set; }
            public double AptL { get; set; }
            public double DesL { get; set; }
            public double AmL { get; set; }
            public double PmL { get; set; }
            public int Vacas { get; set; }
        }

        public sealed class SaludAnalyticsPointDto
        {
            public Guid FId { get; set; }
            public Guid AId { get; set; }
            public string M { get; set; } = "";
            public string E { get; set; } = "";
            public bool Obl { get; set; }
            public string Ym { get; set; } = "";
            public string F { get; set; } = "";
            public int Trats { get; set; }
        }

        public sealed class PartoAnalyticsPointDto
        {
            public string M { get; set; } = "";
            public string Ym { get; set; } = "";
            public string F { get; set; } = "";
        }

        public sealed class AlertaSanitariaDto
        {
            public string IdentificacionAnimal { get; set; } = "";
            public string FincaNombre { get; set; } = "";
            public string Municipio { get; set; } = "";
            public string Enfermedad { get; set; } = "";
            public string Medicamento { get; set; } = "";
            public int DiasRetiro { get; set; }
            public DateTime FechaDeteccion { get; set; }
            public DateTime FechaFinRetiro { get; set; }
            public int DiasRestantes { get; set; }
            public bool EsHembraProductiva { get; set; }
        }

        public sealed class AlertaAccionableDto
        {
            public string Severidad { get; set; } = "MEDIA"; // CRITICA, ALTA, MEDIA
            public string Categoria { get; set; } = "";
            public string Titulo { get; set; } = "";
            public string Detalle { get; set; } = "";
            public string Municipio { get; set; } = "";
            public string Url { get; set; } = "/";
            public string AccionTexto { get; set; } = "Inspeccionar";
        }

        public sealed class ProduccionDetalleDto
        {
            public string Arete { get; set; } = "";
            public string Finca { get; set; } = "";
            public string Municipio { get; set; } = "";
            public string Jornada { get; set; } = "";
            public decimal Litros { get; set; }
            public decimal Kg { get; set; }
            public bool EnRetiro { get; set; }
        }

        public sealed class ProximoPartoDto
        {
            public string Arete { get; set; } = "";
            public string Finca { get; set; } = "";
            public string Municipio { get; set; } = "";
            public string TipoEvento { get; set; } = "";
            public bool Confirmada { get; set; }
            public DateTime FechaEvento { get; set; }
            public DateTime FechaParto { get; set; }
            public int DiasRestantes { get; set; }
        }

        public sealed class MunicipioMasterDto
        {
            public string Municipio { get; set; } = "";
            public bool EsOficialChinandega { get; set; }
            public bool TieneCobertura { get; set; }
            public int TotalFincas { get; set; }
            public int TotalGanaderosOperativos { get; set; }
            public int TotalGanaderosDomiciliados { get; set; }
            public int TotalGanado { get; set; }
            public double ParticipacionHatoPct { get; set; }
            public int VacasAdultas { get; set; }
            public double TotalUGM { get; set; }
            public double UgmPorFinca { get; set; }
            public double AreaPotrerosMz { get; set; }
            public double AreaPotrerosHa { get; set; }
            public double CapacidadPotrerosUgm { get; set; }
            public double? CargaUgmPorMz { get; set; }
            public double? PresionForrajeraPct { get; set; }
            public double ProduccionHoyLitros { get; set; }
            public double Produccion30dLitros { get; set; }
            public double Rendimiento7dLitrosVaca { get; set; }
            public double InocuidadHatoPct { get; set; }
            public int RetirosActivos { get; set; }
            public int CasosSalud12m { get; set; }
            public double Morbilidad12mPct { get; set; }
            public int Nacimientos12m { get; set; }
            public double TasaPrenezConfirmadaPct { get; set; }
            public double? GdpPromedioGramosDia { get; set; }
            public string RazaPrincipal { get; set; } = "N/D";
        }

        public sealed class FincaPerformanceDto
        {
            public Guid FincaId { get; set; }
            public string Nombre { get; set; } = "";
            public string Ganadero { get; set; } = "";
            public string Telefono { get; set; } = "";
            public string Municipio { get; set; } = "";
            public string Comarca { get; set; } = "";
            public int TotalAnimales { get; set; }
            public int VacasAdultas { get; set; }
            public double TotalUGM { get; set; }
            public double AreaMz { get; set; }
            public double? CargaUgmPorMz { get; set; }
            public double? PresionForrajeraPct { get; set; }
            public double LitrosHoyAptos { get; set; }
            public double Litros30dAptos { get; set; }
            public double Litros30dDescarte { get; set; }
            public double Rendimiento7dLitrosVaca { get; set; }
            public decimal IngresosEst30dUsd { get; set; }
            public decimal CostosEst30dUsd { get; set; }
            public decimal MargenEst30dUsd { get; set; }
            public double? MargenEst30dPct { get; set; }
            public int RetirosActivos { get; set; }
            public int AnimalesEnfermos { get; set; }
            public int NotifObligatoria30d { get; set; }
            public int PartosUrgentes15d { get; set; }
            public int PartosAtrasados { get; set; }
            public double? GdpGramosDia { get; set; }
            public int? DiasSinSync { get; set; }
            public string UltimoSyncTexto { get; set; } = "Sin sync";
            public int ScoreRiesgo { get; set; }
            public double InocuidadHatoPct { get; set; }
        }

        public async Task OnGetAsync()
        {
            var ahoraUtc = DateTime.UtcNow;
            var ahoraLocal = ZootecniaHelper.AhoraNicaragua();
            var hoyLocal = ahoraLocal.Date;
            var mananaLocal = hoyLocal.AddDays(1);
            var ayerLocal = hoyLocal.AddDays(-1);
            var hace7DiasLocal = hoyLocal.AddDays(-6);
            var hace30DiasLocal = hoyLocal.AddDays(-29);
            var hace12MesesLocal = hoyLocal.AddMonths(-12);
            var hace420DiasLocal = hoyLocal.AddDays(-420);

            // 1. Universo maestro de fincas y animales activos (fuente única)
            var fincasConGanado = await _context.Fincas
                .Include(f => f.Municipio)
                .Include(f => f.UsuarioApp)
                .Include(f => f.Animales.Where(a => !a.IsDeleted))
                    .ThenInclude(a => a.Raza)
                .Where(f => !f.IsDeleted)
                .AsSplitQuery()
                .AsNoTracking()
                .ToListAsync();

            TotalFincas = fincasConGanado.Count;
            var fincaIdsActivas = fincasConGanado.Select(f => f.Id).ToHashSet();

            var animalFincaMap = new Dictionary<Guid, (Animal Animal, Finca Finca, string Municipio)>();
            foreach (var f in fincasConGanado)
            {
                var muniCanon = ZootecniaHelper.ResolverMunicipioOficial(f.Municipio?.Nombre);
                foreach (var a in f.Animales)
                {
                    animalFincaMap[a.Id] = (a, f, muniCanon);
                }
            }

            var todosAnimales = animalFincaMap.Values.Select(v => v.Animal).ToList();
            var animalIdsActivos = animalFincaMap.Keys.ToHashSet();
            TotalAnimales = todosAnimales.Count;

            // 2. Pesajes en un solo viaje (determinista FechaPesaje DESC, CreatedAt DESC) -> UGM + Peso Actual + GDP
            var pesajesRaw = animalIdsActivos.Count == 0
                ? new List<(Guid AnimalId, DateTime Fecha, decimal PesoKg, DateTime CreatedAt)>()
                : (await _context.Pesajes
                    .Where(p => !p.IsDeleted && animalIdsActivos.Contains(p.AnimalId))
                    .Select(p => new { p.AnimalId, p.FechaPesaje, p.PesoKg, p.CreatedAt })
                    .AsNoTracking()
                    .ToListAsync())
                    .Select(p => (p.AnimalId, Fecha: p.FechaPesaje, p.PesoKg, p.CreatedAt))
                    .ToList();

            var ultimoPesoPorAnimal = new Dictionary<Guid, decimal>();
            var gdpPorAnimal = new Dictionary<Guid, double>();

            foreach (var grp in pesajesRaw.GroupBy(p => p.AnimalId))
            {
                var ordenados = grp
                    .OrderByDescending(x => x.Fecha)
                    .ThenByDescending(x => x.CreatedAt)
                    .Select(x => (x.Fecha, x.PesoKg))
                    .ToList();

                if (ordenados.Count > 0 && ordenados[0].PesoKg > 0m)
                {
                    ultimoPesoPorAnimal[grp.Key] = ordenados[0].PesoKg;
                }

                var gdp = ZootecniaHelper.CalcularGdpGramosDia(ordenados);
                if (gdp.HasValue)
                {
                    gdpPorAnimal[grp.Key] = gdp.Value;
                }
            }

            PesoPromedioActualKg = ultimoPesoPorAnimal.Count > 0
                ? Math.Round((double)ultimoPesoPorAnimal.Values.Average(), 1)
                : null;
            CoberturaPesajePct = ZootecniaHelper.SafePct(ultimoPesoPorAnimal.Count, TotalAnimales);

            // 3. Potreros activos (Carga Real UGM/mz, UGM/ha y Presión Forrajera)
            var potrerosActivos = fincaIdsActivas.Count == 0
                ? new List<Potrero>()
                : await _context.Potreros
                    .Where(p => !p.IsDeleted && fincaIdsActivas.Contains(p.FincaId))
                    .AsNoTracking()
                    .ToListAsync();

            var potrerosPorFinca = potrerosActivos
                .GroupBy(p => p.FincaId)
                .ToDictionary(g => g.Key, g => g.ToList());

            foreach (var p in potrerosActivos)
            {
                var fechaCambioLocal = ZootecniaHelper.ConvertirANicaragua(p.FechaUltimoCambioEstado).Date;
                var diasEnEstado = Math.Max(0, (hoyLocal - fechaCambioLocal).Days);
                var estado = (p.EstadoRotacion ?? "Listo").Trim();

                if (estado.Equals("En Descanso", StringComparison.OrdinalIgnoreCase))
                {
                    if (diasEnEstado >= Math.Max(1, p.DiasDescansoObjetivo)) PotrerosListos++;
                    else PotrerosDescanso++;
                }
                else if (estado.Equals("Ocupado", StringComparison.OrdinalIgnoreCase))
                {
                    PotrerosOcupados++;
                    if (diasEnEstado >= 7) PotrerosSobreocupados++;
                }
                else
                {
                    PotrerosListos++;
                }
            }

            AreaTotalManzanas = Math.Round((double)potrerosActivos.Sum(p => p.AreaManzanas), 1);
            AreaTotalHectareas = Math.Round(AreaTotalManzanas * (double)ZootecniaHelper.HectareasPorManzana, 1);
            CapacidadTotalUgmPotreros = Math.Round((double)potrerosActivos.Sum(p => p.AreaManzanas * p.CapacidadUgmPorMz), 1);
            FincasConPotreros = potrerosPorFinca.Count;
            CoberturaPotrerosPct = ZootecniaHelper.SafePct(FincasConPotreros, TotalFincas);

            // 4. Ventana dinámica de retiros sanitarios (respeta medicamentos hasta 365d)
            var maxDiasRetiro = Math.Max(120, await _context.Medicamentos
                .Select(m => (int?)m.DiasRetiroLeche)
                .MaxAsync() ?? 120);
            var corteTratamientosLocal = hace30DiasLocal.AddDays(-(maxDiasRetiro + 1));

            var tratamientosRetiro = animalIdsActivos.Count == 0
                ? new List<Tratamiento>()
                : await _context.Tratamientos
                    .Include(t => t.Medicamento)
                    .Include(t => t.RegistroSalud)
                        .ThenInclude(r => r!.Animal)
                            .ThenInclude(a => a!.Finca)
                                .ThenInclude(f => f!.Municipio)
                    .Include(t => t.RegistroSalud)
                        .ThenInclude(r => r!.Enfermedad)
                    .Where(t => t.Medicamento != null &&
                                t.Medicamento.DiasRetiroLeche > 0 &&
                                t.RegistroSalud != null &&
                                !t.RegistroSalud.IsDeleted &&
                                animalIdsActivos.Contains(t.RegistroSalud.AnimalId) &&
                                t.RegistroSalud.FechaDeteccion >= corteTratamientosLocal &&
                                t.RegistroSalud.FechaDeteccion < mananaLocal)
                    .AsNoTracking()
                    .ToListAsync();

            var tratamientosRetiroPorAnimal = tratamientosRetiro
                .Where(t => t.RegistroSalud != null)
                .GroupBy(t => t.RegistroSalud!.AnimalId)
                .ToDictionary(g => g.Key, g => g.ToList());

            bool EnRetiroEnFecha(Guid animalId, DateTime fechaLocal) =>
                tratamientosRetiroPorAnimal.TryGetValue(animalId, out var list) &&
                ZootecniaHelper.EsFechaEnRetiro(list, fechaLocal);

            var retirosActivos = ZootecniaHelper.EvaluarRetirosActivos(tratamientosRetiro, hoyLocal);
            var animalIdsEnRetiro = retirosActivos.Keys.ToHashSet();

            // 5. Producción Láctea de los últimos 30 días (un solo viaje, acotado superiormente)
            var prods30dRaw = animalIdsActivos.Count == 0
                ? new List<(Guid AnimalId, DateTime Fecha, JornadaOrdeno Jornada, decimal VolumenLitros)>()
                : (await _context.ProduccionLeche
                    .Where(p => !p.IsDeleted &&
                                animalIdsActivos.Contains(p.AnimalId) &&
                                p.Fecha >= hace30DiasLocal &&
                                p.Fecha < mananaLocal)
                    .Select(p => new { p.AnimalId, p.Fecha, p.Jornada, p.VolumenLitros })
                    .AsNoTracking()
                    .ToListAsync())
                    .Select(p => (p.AnimalId, p.Fecha, p.Jornada, p.VolumenLitros))
                    .ToList();

            var animalesOrdenados30d = prods30dRaw.Select(p => p.AnimalId).ToHashSet();
            var animalesOrdenados7d = prods30dRaw.Where(p => p.Fecha.Date >= hace7DiasLocal).Select(p => p.AnimalId).ToHashSet();

            // 6. Clasificación Demográfica, UGM por animal/finca, GDP y Hembras Productivas
            int toros = 0, vacas = 0, vaquillas = 0, novillos = 0, terneros = 0;
            int hembras = 0, machos = 0, hembrasVientre = 0, clinicosActivos = 0;
            double ugmTotal = 0;
            var ugmPorAnimal = new Dictionary<Guid, double>(todosAnimales.Count);
            var ugmPorFinca = new Dictionary<Guid, double>(fincasConGanado.Count);
            var hembrasProductivasIds = new HashSet<Guid>();
            var gdpTodosValores = new List<double>();
            var gdpJovenesValores = new List<double>();

            foreach (var f in fincasConGanado)
            {
                double ugmFinca = 0;
                foreach (var a in f.Animales)
                {
                    if (a.Sexo == SexoAnimal.Hembra) hembras++;
                    else machos++;

                    if (a.Estado == EstadoSalud.Enferma || a.Estado == EstadoSalud.EnTratamiento)
                        clinicosActivos++;

                    var edadMeses = ZootecniaHelper.CalcularEdadMeses(a.FechaNacimiento, ahoraLocal);
                    if (a.Sexo == SexoAnimal.Hembra && edadMeses >= 15.0)
                        hembrasVientre++;

                    if (a.Sexo == SexoAnimal.Hembra && (edadMeses >= 24.0 || animalesOrdenados30d.Contains(a.Id)))
                        hembrasProductivasIds.Add(a.Id);

                    if (edadMeses >= 24.0)
                    {
                        if (a.Sexo == SexoAnimal.Macho) toros++;
                        else vacas++;
                    }
                    else if (edadMeses >= 12.0)
                    {
                        if (a.Sexo == SexoAnimal.Hembra) vaquillas++;
                        else novillos++;
                    }
                    else
                    {
                        terneros++;
                    }

                    decimal? ultimoPeso = ultimoPesoPorAnimal.TryGetValue(a.Id, out var pk) && pk > 0m ? pk : null;
                    var ugmA = ZootecniaHelper.CalcularUgm(a, ahoraLocal, ultimoPeso);
                    ugmPorAnimal[a.Id] = ugmA;
                    ugmFinca += ugmA;

                    if (gdpPorAnimal.TryGetValue(a.Id, out var gVal))
                    {
                        gdpTodosValores.Add(gVal);
                        if (edadMeses < 24.0) gdpJovenesValores.Add(gVal);
                    }
                }
                ugmPorFinca[f.Id] = ugmFinca;
                ugmTotal += ugmFinca;
            }

            TotalHembras = hembras;
            TotalMachos = machos;
            PctHembras = ZootecniaHelper.SafePct(hembras, TotalAnimales);
            PctMachos = ZootecniaHelper.SafePct(machos, TotalAnimales);
            TorosAdultos = toros;
            VacasAdultas = vacas;
            Vaquillas = vaquillas;
            Novillos = novillos;
            NovillosVaquillas = vaquillas + novillos;
            Terneros = terneros;
            HembrasVientre = hembrasVientre;
            ProporcionVacaToro = toros > 0 ? Math.Round((double)vacas / toros, 1) : null;
            TasaReemplazoPct = ZootecniaHelper.SafePct(vaquillas, vacas);
            ProporcionVacasOrdeno7dPct = ZootecniaHelper.SafePct(animalesOrdenados7d.Count, vacas, cap: 100);
            AnimalesClinicosActivos = clinicosActivos;
            PrevalenciaClinicaPct = ZootecniaHelper.SafePct(clinicosActivos, TotalAnimales);

            TotalUGM = Math.Round(ugmTotal, 1);
            PromedioUgmPorFinca = TotalFincas > 0 ? Math.Round(TotalUGM / TotalFincas, 1) : 0;

            // Carga Animal Real y Presión Forrajera SOLO sobre fincas con potreros
            var ugmEnFincasConPotreros = potrerosPorFinca.Keys.Sum(fid => ugmPorFinca.TryGetValue(fid, out var u) ? u : 0.0);
            if (AreaTotalManzanas > 0)
            {
                CargaAnimalRealUgmMz = Math.Round(ugmEnFincasConPotreros / AreaTotalManzanas, 2);
                CargaAnimalRealUgmHa = Math.Round(CargaAnimalRealUgmMz.Value / (double)ZootecniaHelper.HectareasPorManzana, 2);
            }
            if (CapacidadTotalUgmPotreros > 0)
            {
                PresionForrajeraPct = ZootecniaHelper.SafePct(ugmEnFincasConPotreros, CapacidadTotalUgmPotreros);
            }

            AnimalesConGdp = gdpTodosValores.Count;
            GdpPromedioGramosDia = gdpTodosValores.Count > 0 ? Math.Round(gdpTodosValores.Average(), 0) : null;
            GdpJovenesGramosDia = gdpJovenesValores.Count > 0 ? Math.Round(gdpJovenesValores.Average(), 0) : null;

            // 7. Alertas de Retiro Sanitario (separando Hembras Productivas vs No-Lactantes)
            AlertasActivas = retirosActivos.Values
                .OrderBy(r => r.DiasRestantes)
                .Select(r => new AlertaSanitariaDto
                {
                    IdentificacionAnimal = r.Identificacion,
                    FincaNombre = r.FincaNombre,
                    Municipio = ZootecniaHelper.ResolverMunicipioOficial(r.Municipio),
                    Enfermedad = r.Enfermedad,
                    Medicamento = r.Medicamento,
                    DiasRetiro = r.DiasRetiro,
                    FechaDeteccion = r.FechaDeteccion,
                    FechaFinRetiro = r.FechaFinRetiro,
                    DiasRestantes = r.DiasRestantes,
                    EsHembraProductiva = hembrasProductivasIds.Contains(r.AnimalId)
                })
                .ToList();

            AlertasMedicasCount = AlertasActivas.Count;
            RetirosHembrasProdCount = AlertasActivas.Count(a => a.EsHembraProductiva);
            RetirosNoLactantesCount = AlertasMedicasCount - RetirosHembrasProdCount;

            IndiceInocuidadPct = hembrasProductivasIds.Count > 0
                ? ZootecniaHelper.SafePct(hembrasProductivasIds.Count - RetirosHembrasProdCount, hembrasProductivasIds.Count)
                : (TotalAnimales > 0 ? ZootecniaHelper.SafePct(TotalAnimales - AlertasMedicasCount, TotalAnimales) : 100.0);

            // 8. Agregaciones de Producción Láctea (Hoy, Ayer, 7d, 30d + granularidad Fecha/Municipio/FincaId)
            var prodsHoy = prods30dRaw.Where(p => p.Fecha.Date == hoyLocal).ToList();
            var prodsAyer = prods30dRaw.Where(p => p.Fecha.Date == ayerLocal).ToList();
            var prods7d = prods30dRaw.Where(p => p.Fecha.Date >= hace7DiasLocal).ToList();

            decimal litrosHoyAptos = 0m, litrosHoyDescarte = 0m;
            foreach (var p in prodsHoy)
            {
                if (animalIdsEnRetiro.Contains(p.AnimalId)) litrosHoyDescarte += p.VolumenLitros;
                else litrosHoyAptos += p.VolumenLitros;
            }

            decimal litrosAyerAptos = prodsAyer
                .Where(p => !EnRetiroEnFecha(p.AnimalId, ayerLocal))
                .Sum(p => p.VolumenLitros);

            decimal litros7dAptos = 0m;
            var fechasConRegistro7d = new HashSet<DateTime>();
            foreach (var p in prods7d)
            {
                fechasConRegistro7d.Add(p.Fecha.Date);
                if (!EnRetiroEnFecha(p.AnimalId, p.Fecha.Date))
                    litros7dAptos += p.VolumenLitros;
            }

            decimal litros30dAptos = 0m, litros30dDescarte = 0m, litrosAm30d = 0m, litrosPm30d = 0m;
            var prodDiariaFincaDict = new Dictionary<(DateTime Fecha, Guid FincaId), (string Muni, double Apt, double Des, double Am, double Pm, HashSet<Guid> Vacas)>();
            var litros30dAptosPorFinca = new Dictionary<Guid, double>();
            var litros30dDescPorFinca = new Dictionary<Guid, double>();
            var litrosHoyAptosPorFinca = new Dictionary<Guid, double>();

            foreach (var p in prods30dRaw)
            {
                if (!animalFincaMap.TryGetValue(p.AnimalId, out var af)) continue;

                bool enRet = EnRetiroEnFecha(p.AnimalId, p.Fecha.Date);
                double vol = (double)p.VolumenLitros;

                if (enRet)
                {
                    litros30dDescarte += p.VolumenLitros;
                    litros30dDescPorFinca[af.Finca.Id] = (litros30dDescPorFinca.TryGetValue(af.Finca.Id, out var d) ? d : 0) + vol;
                }
                else
                {
                    litros30dAptos += p.VolumenLitros;
                    litros30dAptosPorFinca[af.Finca.Id] = (litros30dAptosPorFinca.TryGetValue(af.Finca.Id, out var a30) ? a30 : 0) + vol;
                    if (p.Fecha.Date == hoyLocal)
                    {
                        litrosHoyAptosPorFinca[af.Finca.Id] = (litrosHoyAptosPorFinca.TryGetValue(af.Finca.Id, out var ah) ? ah : 0) + vol;
                    }
                }

                if (p.Jornada == JornadaOrdeno.AM) litrosAm30d += p.VolumenLitros;
                else litrosPm30d += p.VolumenLitros;

                var key = (p.Fecha.Date, af.Finca.Id);
                if (!prodDiariaFincaDict.TryGetValue(key, out var acc))
                {
                    acc = (af.Municipio, 0, 0, 0, 0, new HashSet<Guid>());
                }
                if (enRet) acc.Des += vol; else acc.Apt += vol;
                if (p.Jornada == JornadaOrdeno.AM) acc.Am += vol; else acc.Pm += vol;
                acc.Vacas.Add(p.AnimalId);
                prodDiariaFincaDict[key] = acc;
            }

            ProduccionHoyLitros = Math.Round((double)litrosHoyAptos, 1);
            ProduccionHoyKg = Math.Round(ProduccionHoyLitros * (double)ZootecniaHelper.FactorDensidadLecheKgPorL, 1);
            LecheDescarteEstimadaLitros = Math.Round((double)litrosHoyDescarte, 1);
            LecheDescarte30dLitros = Math.Round((double)litros30dDescarte, 1);
            ProduccionAyerLitros = Math.Round((double)litrosAyerAptos, 1);
            Produccion7dLitros = Math.Round((double)litros7dAptos, 1);
            PromedioDiario7dLitros = Math.Round((double)litros7dAptos / 7.0, 1);
            DiasConRegistro7d = fechasConRegistro7d.Count;
            Produccion30dLitros = Math.Round((double)litros30dAptos, 1);

            VariacionVsAyerPct = ZootecniaHelper.SafeDeltaPct(ProduccionHoyLitros, ProduccionAyerLitros);
            VariacionVsProm7dPct = ZootecniaHelper.SafeDeltaPct(ProduccionHoyLitros, PromedioDiario7dLitros);

            var volHoyTotal = (double)(litrosHoyAptos + litrosHoyDescarte);
            InocuidadVolumenHoyPct = volHoyTotal > 0 ? ZootecniaHelper.SafePct((double)litrosHoyAptos, volHoyTotal) : IndiceInocuidadPct;

            VacasOrdenadasHoy = prodsHoy.Select(p => p.AnimalId).Distinct().Count();
            // Rendimiento biológico real (incluye producción física de vacas ordeñadas hoy)
            PromedioLitrosVacaHoy = VacasOrdenadasHoy > 0 ? Math.Round(volHoyTotal / VacasOrdenadasHoy, 1) : 0.0;

            // Rendimiento promedio 7d por vaca/día (agrupado por AnimalId + Fecha)
            var animalDia7d = prods7d
                .GroupBy(p => (p.AnimalId, p.Fecha.Date))
                .Select(g => new { g.Key.AnimalId, Litros = (double)g.Sum(x => x.VolumenLitros) })
                .ToList();
            PromedioLitrosVaca7d = animalDia7d.Count > 0 ? Math.Round(animalDia7d.Average(x => x.Litros), 1) : 0.0;

            var rendReferencia = VacasOrdenadasHoy > 0 ? PromedioLitrosVacaHoy : PromedioLitrosVaca7d;
            CumplimientoMetaPct = ZootecniaHelper.SafePct(rendReferencia, MetaRendimientoLitros);

            var totalAmPm = (double)(litrosAm30d + litrosPm30d);
            PctJornadaAm30d = ZootecniaHelper.SafePct((double)litrosAm30d, totalAmPm);
            PctJornadaPm30d = totalAmPm > 0 ? Math.Round(100.0 - PctJornadaAm30d, 1) : 0.0;

            FacturacionEstimadaUsd = Math.Round(ProduccionHoyLitros * (double)ZootecniaHelper.PrecioLitroLecheRefUsd, 2);
            FacturacionEstimadaNio = Math.Round(FacturacionEstimadaUsd * (double)ZootecniaHelper.TipoCambioNioPorUsd, 2);

            MatrizProduccionHoy = prodsHoy.Select(p =>
            {
                animalFincaMap.TryGetValue(p.AnimalId, out var af);
                return new ProduccionDetalleDto
                {
                    Arete = af.Animal?.Identificacion ?? "S/N",
                    Finca = af.Finca?.Nombre ?? "Finca",
                    Municipio = af.Municipio ?? "Chinandega",
                    Jornada = p.Jornada.ToString(),
                    Litros = p.VolumenLitros,
                    Kg = Math.Round(p.VolumenLitros * ZootecniaHelper.FactorDensidadLecheKgPorL, 1),
                    EnRetiro = animalIdsEnRetiro.Contains(p.AnimalId)
                };
            }).OrderByDescending(x => x.EnRetiro).ThenByDescending(x => x.Litros).ToList();

            // 9. Eficiencia Reproductiva (ventana 420d, confirmadas vs pendientes, partos atrasados vs próximos)
            var estadoReproPorAnimal = new Dictionary<Guid, ZootecniaHelper.EstadoReproductivoAnimal>();
            var partos12mSlim = new List<PartoAnalyticsPointDto>();
            var secadoIds = new HashSet<Guid>();

            try
            {
                var eventosRepro = animalIdsActivos.Count == 0
                    ? new List<RegistroReproductivo>()
                    : await _context.RegistrosReproductivos
                        .Include(r => r.Animal)
                            .ThenInclude(a => a!.Finca)
                                .ThenInclude(f => f!.Municipio)
                        .Where(r => !r.IsDeleted &&
                                    animalIdsActivos.Contains(r.AnimalId) &&
                                    r.FechaEvento >= hace420DiasLocal &&
                                    r.FechaEvento < mananaLocal)
                        .AsNoTracking()
                        .ToListAsync();

                var estadosRepro = ZootecniaHelper.EvaluarReproduccion(eventosRepro, hoyLocal);
                foreach (var e in estadosRepro)
                {
                    estadoReproPorAnimal[e.AnimalId] = e;
                    if (hoyLocal >= e.FechaEstimadaSecado && e.DiasRestantesParto > 0)
                        secadoIds.Add(e.AnimalId);
                }

                GestacionesActivas = estadosRepro.Count;
                GestacionesConfirmadas = estadosRepro.Count(e => e.ConfirmadaPrenez);
                ServiciosPendientesDiag = GestacionesActivas - GestacionesConfirmadas;
                TasaPrenezConfirmadaPct = ZootecniaHelper.SafePct(GestacionesConfirmadas, HembrasVientre, cap: 100);
                PartosAtrasados = estadosRepro.Count(e => e.DiasRestantesParto < 0);
                ProximosPartos30d = estadosRepro.Count(e => e.DiasRestantesParto >= 0 && e.DiasRestantesParto <= 30);
                VacasEnSecado = secadoIds.Count;
                VacasSecadoOrdenadasHoy = prodsHoy.Select(p => p.AnimalId).Distinct().Count(id => secadoIds.Contains(id));

                MatrizProximosPartos = estadosRepro
                    .Where(e => e.DiasRestantesParto <= 30)
                    .OrderBy(e => e.DiasRestantesParto)
                    .Select(e => new ProximoPartoDto
                    {
                        Arete = e.Identificacion,
                        Finca = e.FincaNombre,
                        Municipio = animalFincaMap.TryGetValue(e.AnimalId, out var af) ? af.Municipio : "Chinandega",
                        TipoEvento = e.TipoEvento,
                        Confirmada = e.ConfirmadaPrenez,
                        FechaEvento = e.FechaServicio,
                        FechaParto = e.FechaEstimadaParto,
                        DiasRestantes = e.DiasRestantesParto
                    })
                    .ToList();

                // Partos registrados últimos 12m
                foreach (var r in eventosRepro.Where(x => x.FechaEvento.Date >= hace12MesesLocal && (x.TipoEvento ?? "").Contains("parto", StringComparison.OrdinalIgnoreCase)))
                {
                    var muni = animalFincaMap.TryGetValue(r.AnimalId, out var af) ? af.Municipio : "Sin Municipio";
                    partos12mSlim.Add(new PartoAnalyticsPointDto
                    {
                        M = muni,
                        Ym = r.FechaEvento.ToString("yyyy-MM"),
                        F = r.FechaEvento.ToString("yyyy-MM-dd")
                    });
                }
                PartosRegistrados12m = partos12mSlim.Count;
            }
            catch (Exception ex)
            {
                Console.WriteLine($"[LOG REPRODUCCION]: {ex.Message}");
            }

            // 10. Registros de Salud (casos reales, NO tratamientos, + Notificación Obligatoria IPSA)
            var saludRaw = animalIdsActivos.Count == 0
                ? new List<SaludAnalyticsPointDto>()
                : (await _context.RegistrosSalud
                    .Where(r => !r.IsDeleted && animalIdsActivos.Contains(r.AnimalId) && r.FechaDeteccion < mananaLocal)
                    .Select(r => new
                    {
                        r.AnimalId,
                        Enfermedad = r.Enfermedad != null ? r.Enfermedad.Nombre : "Diagnóstico General",
                        Obligatoria = r.Enfermedad != null && r.Enfermedad.NotificacionObligatoria,
                        r.FechaDeteccion,
                        TratamientosCount = r.Tratamientos.Count
                    })
                    .AsNoTracking()
                    .ToListAsync())
                    .Select(r =>
                    {
                        var af = animalFincaMap[r.AnimalId];
                        return new SaludAnalyticsPointDto
                        {
                            FId = af.Finca.Id,
                            AId = r.AnimalId,
                            M = af.Municipio,
                            E = r.Enfermedad,
                            Obl = r.Obligatoria,
                            Ym = r.FechaDeteccion.ToString("yyyy-MM"),
                            F = r.FechaDeteccion.ToString("yyyy-MM-dd"),
                            Trats = r.TratamientosCount
                        };
                    })
                    .ToList();

            CasosEnfermedadesHistoricos = saludRaw.Count;

            var salud30d = saludRaw.Where(s => DateTime.TryParse(s.F, out var dt) && dt >= hace30DiasLocal).ToList();
            var salud12m = saludRaw.Where(s => DateTime.TryParse(s.F, out var dt) && dt >= hace12MesesLocal).ToList();

            CasosNotifObligatoria30d = salud30d.Count(s => s.Obl);
            Morbilidad30dPct = ZootecniaHelper.SafePct(salud30d.Select(s => s.AId).Distinct().Count(), TotalAnimales);
            Morbilidad12mPct = ZootecniaHelper.SafePct(salud12m.Select(s => s.AId).Distinct().Count(), TotalAnimales);

            // 11. Finanzas Estimadas 30d (consistente con WEB/Pages/Finance/Index.cshtml.cs)
            var tratamientos30dCount = salud30d.Sum(s => s.Trats);
            IngresosEst30dUsd = Math.Round(litros30dAptos * ZootecniaHelper.PrecioLitroLecheRefUsd, 2);
            PerdidaRetiro30dUsd = Math.Round(litros30dDescarte * ZootecniaHelper.PrecioLitroLecheRefUsd, 2);
            CostosEst30dUsd = Math.Round((decimal)TotalUGM * ZootecniaHelper.CostoAlimDiarioUgmRefUsd * 30m + (tratamientos30dCount * ZootecniaHelper.CostoTratamientoRefUsd), 2);
            MargenNetoEst30dUsd = Math.Round(IngresosEst30dUsd - CostosEst30dUsd, 2);
            MargenNetoEst30dNio = Math.Round(MargenNetoEst30dUsd * ZootecniaHelper.TipoCambioNioPorUsd, 2);
            MargenNetoEst30dPct = IngresosEst30dUsd > 0m
                ? Math.Round((double)(MargenNetoEst30dUsd / IngresosEst30dUsd) * 100.0, 1)
                : null;

            // 12. Ganaderos activos y Auditoría Sync por finca (adopción <= 7 días)
            var ganaderosActivos = await _context.UsuariosApp
                .Include(u => u.Municipio)
                .Where(u => !u.IsDeleted)
                .Select(u => new { u.Id, Municipio = u.Municipio != null ? u.Municipio.Nombre : "Sin Municipio" })
                .AsNoTracking()
                .ToListAsync();

            TotalGanaderosActivos = ganaderosActivos.Count;
            var ganaderosActivosIds = ganaderosActivos.Select(g => g.Id).ToHashSet();

            var ganaderosDomiciliadosPorMuni = ganaderosActivos
                .GroupBy(u => ZootecniaHelper.ResolverMunicipioOficial(u.Municipio), StringComparer.OrdinalIgnoreCase)
                .ToDictionary(g => g.Key, g => g.Select(x => x.Id).ToHashSet(), StringComparer.OrdinalIgnoreCase);

            var ganaderosConFincaUnicos = fincasConGanado
                .Where(f => f.UsuarioApp != null && !f.UsuarioApp.IsDeleted && ganaderosActivosIds.Contains(f.UsuarioAppId))
                .Select(f => f.UsuarioAppId)
                .ToHashSet();
            GanaderosConFinca = ganaderosConFincaUnicos.Count;
            GanaderosSinFinca = Math.Max(0, TotalGanaderosActivos - GanaderosConFinca);

            var ultimoSyncPorFinca = fincaIdsActivas.Count == 0
                ? new Dictionary<Guid, DateTime>()
                : await _context.AuditoriaLogs
                    .Where(a => a.FincaId != null && fincaIdsActivas.Contains(a.FincaId.Value))
                    .GroupBy(a => a.FincaId!.Value)
                    .Select(g => new { FincaId = g.Key, UltimoSyncUtc = g.Max(x => x.FechaSincronizacion) })
                    .ToDictionaryAsync(x => x.FincaId, x => x.UltimoSyncUtc);

            var hace7DiasUtc = ahoraUtc.AddDays(-7);
            FincasSync7dCount = ultimoSyncPorFinca.Count(kv => kv.Value >= hace7DiasUtc);
            AdopcionSync7dPct = ZootecniaHelper.SafePct(FincasSync7dCount, TotalFincas);

            // 13. Payload Slim de Animales + Ranking de Fincas (con Score de Riesgo 0-100)
            var animalesSlim = new List<AnimalAnalyticsPointDto>(todosAnimales.Count);
            var animalDia7dPorFinca = prods7d
                .Where(p => animalFincaMap.ContainsKey(p.AnimalId))
                .GroupBy(p => (FincaId: animalFincaMap[p.AnimalId].Finca.Id, p.AnimalId, p.Fecha.Date))
                .Select(g => new { g.Key.FincaId, Litros = (double)g.Sum(x => x.VolumenLitros) })
                .GroupBy(x => x.FincaId)
                .ToDictionary(g => g.Key, g => Math.Round(g.Average(x => x.Litros), 1));

            var salud30dPorFinca = salud30d
                .GroupBy(s => s.FId)
                .ToDictionary(g => g.Key, g => g.ToList());

            var alertasList = new List<AlertaAccionableDto>();

            foreach (var f in fincasConGanado)
            {
                var muniCanon = ZootecniaHelper.ResolverMunicipioOficial(f.Municipio?.Nombre);
                var ugmF = ugmPorFinca.TryGetValue(f.Id, out var uf) ? uf : 0.0;
                int vacasF = 0, retirosHProdF = 0, enfermosF = 0, partosUrgF = 0, partosAtrF = 0;
                var gdpsF = new List<double>();
                int hembrasProdF = 0;

                foreach (var a in f.Animales)
                {
                    var edadM = ZootecniaHelper.CalcularEdadMeses(a.FechaNacimiento, ahoraLocal);
                    string cat = edadM >= 24.0
                        ? (a.Sexo == SexoAnimal.Hembra ? "Vaca" : "Toro")
                        : (edadM >= 12.0 ? (a.Sexo == SexoAnimal.Hembra ? "Vaquilla" : "Novillo") : "Ternero");

                    bool hProd = hembrasProductivasIds.Contains(a.Id);
                    bool hVien = a.Sexo == SexoAnimal.Hembra && edadM >= 15.0;
                    bool enRet = animalIdsEnRetiro.Contains(a.Id);

                    if (cat == "Vaca") vacasF++;
                    if (hProd)
                    {
                        hembrasProdF++;
                        if (enRet) retirosHProdF++;
                    }
                    if (a.Estado == EstadoSalud.Enferma || a.Estado == EstadoSalud.EnTratamiento) enfermosF++;

                    estadoReproPorAnimal.TryGetValue(a.Id, out var estRep);
                    bool prC = estRep != null && estRep.ConfirmadaPrenez;
                    bool prS = estRep != null && !estRep.ConfirmadaPrenez;
                    bool sec = secadoIds.Contains(a.Id);
                    int? dp = estRep?.DiasRestantesParto;

                    if (dp.HasValue)
                    {
                        if (dp.Value < 0) partosAtrF++;
                        else if (dp.Value <= 15) partosUrgF++;
                    }

                    double? pesoA = ultimoPesoPorAnimal.TryGetValue(a.Id, out var pk) ? (double?)Math.Round((double)pk, 1) : null;
                    double? gdpA = gdpPorAnimal.TryGetValue(a.Id, out var gv) ? gv : null;
                    if (gdpA.HasValue) gdpsF.Add(gdpA.Value);

                    animalesSlim.Add(new AnimalAnalyticsPointDto
                    {
                        FId = f.Id,
                        M = muniCanon,
                        R = a.Raza?.Nombre ?? "Mestizo",
                        Pr = a.Raza?.Proposito.ToString() ?? "Doble",
                        S = a.Sexo.ToString(),
                        Cat = cat,
                        Ugm = Math.Round(ugmPorAnimal[a.Id], 2),
                        Ym = a.FechaNacimiento.ToString("yyyy-MM"),
                        Y = a.FechaNacimiento.Year,
                        Est = a.Estado.ToString(),
                        Ret = enRet,
                        HProd = hProd,
                        HVien = hVien,
                        PrC = prC,
                        PrS = prS,
                        Sec = sec,
                        Dp = dp,
                        Peso = pesoA,
                        Gdp = gdpA,
                        Joven = edadM < 24.0
                    });
                }

                double areaMzF = 0, capUgmF = 0;
                double? cargaMzF = null, presionF = null;
                if (potrerosPorFinca.TryGetValue(f.Id, out var potsF) && potsF.Count > 0)
                {
                    areaMzF = Math.Round((double)potsF.Sum(p => p.AreaManzanas), 1);
                    capUgmF = Math.Round((double)potsF.Sum(p => p.AreaManzanas * p.CapacidadUgmPorMz), 1);
                    if (areaMzF > 0) cargaMzF = Math.Round(ugmF / areaMzF, 2);
                    if (capUgmF > 0) presionF = ZootecniaHelper.SafePct(ugmF, capUgmF);
                }

                double lHoyF = Math.Round(litrosHoyAptosPorFinca.TryGetValue(f.Id, out var lh) ? lh : 0, 1);
                double l30F = Math.Round(litros30dAptosPorFinca.TryGetValue(f.Id, out var l30) ? l30 : 0, 1);
                double l30DescF = Math.Round(litros30dDescPorFinca.TryGetValue(f.Id, out var l30d) ? l30d : 0, 1);
                double rend7dF = animalDia7dPorFinca.TryGetValue(f.Id, out var r7) ? r7 : 0.0;

                var salud30F = salud30dPorFinca.TryGetValue(f.Id, out var s30l) ? s30l : new List<SaludAnalyticsPointDto>();
                int notifOblF = salud30F.Count(s => s.Obl);
                int trats30F = salud30F.Sum(s => s.Trats);

                decimal ing30F = Math.Round((decimal)l30F * ZootecniaHelper.PrecioLitroLecheRefUsd, 2);
                decimal cos30F = Math.Round((decimal)ugmF * ZootecniaHelper.CostoAlimDiarioUgmRefUsd * 30m + (trats30F * ZootecniaHelper.CostoTratamientoRefUsd), 2);
                decimal mar30F = Math.Round(ing30F - cos30F, 2);
                double? marPctF = ing30F > 0m ? Math.Round((double)(mar30F / ing30F) * 100.0, 1) : null;

                int? diasSinSync = null;
                string ultimoSyncTxt = "Sin sync";
                if (ultimoSyncPorFinca.TryGetValue(f.Id, out var syncUtc))
                {
                    var syncLocal = ZootecniaHelper.ConvertirANicaragua(syncUtc);
                    diasSinSync = Math.Max(0, (hoyLocal - syncLocal.Date).Days);
                    ultimoSyncTxt = diasSinSync == 0 ? "Hoy" : $"Hace {diasSinSync}d";
                }

                int scoreRiesgo = Math.Min(100,
                    (notifOblF > 0 ? 40 : 0) +
                    Math.Min(25, retirosHProdF * 10) +
                    (presionF.HasValue && presionF.Value > 105 ? 15 : 0) +
                    (partosAtrF > 0 ? 10 : 0) +
                    (rend7dF > 0 && rend7dF < 3.2 ? 10 : 0) +
                    (!diasSinSync.HasValue || diasSinSync.Value > 7 ? 10 : 0));

                var inocuidadF = hembrasProdF > 0
                    ? ZootecniaHelper.SafePct(hembrasProdF - retirosHProdF, hembrasProdF)
                    : 100.0;

                FincasDesempeno.Add(new FincaPerformanceDto
                {
                    FincaId = f.Id,
                    Nombre = f.Nombre,
                    Ganadero = f.UsuarioApp?.Nombre ?? "Productor",
                    Telefono = f.UsuarioApp?.Telefono ?? "N/D",
                    Municipio = muniCanon,
                    Comarca = f.Comarca ?? "",
                    TotalAnimales = f.Animales.Count,
                    VacasAdultas = vacasF,
                    TotalUGM = Math.Round(ugmF, 1),
                    AreaMz = areaMzF,
                    CargaUgmPorMz = cargaMzF,
                    PresionForrajeraPct = presionF,
                    LitrosHoyAptos = lHoyF,
                    Litros30dAptos = l30F,
                    Litros30dDescarte = l30DescF,
                    Rendimiento7dLitrosVaca = rend7dF,
                    IngresosEst30dUsd = ing30F,
                    CostosEst30dUsd = cos30F,
                    MargenEst30dUsd = mar30F,
                    MargenEst30dPct = marPctF,
                    RetirosActivos = retirosHProdF,
                    AnimalesEnfermos = enfermosF,
                    NotifObligatoria30d = notifOblF,
                    PartosUrgentes15d = partosUrgF,
                    PartosAtrasados = partosAtrF,
                    GdpGramosDia = gdpsF.Count > 0 ? Math.Round(gdpsF.Average(), 0) : null,
                    DiasSinSync = diasSinSync,
                    UltimoSyncTexto = ultimoSyncTxt,
                    ScoreRiesgo = scoreRiesgo,
                    InocuidadHatoPct = inocuidadF
                });

                // Alertas Accionables por Finca
                if (notifOblF > 0)
                {
                    alertasList.Add(new AlertaAccionableDto
                    {
                        Severidad = "CRITICA",
                        Categoria = "Bioseguridad IPSA",
                        Titulo = $"{notifOblF} caso(s) de notificación obligatoria en {f.Nombre}",
                        Detalle = $"Patología de reporte obligatorio detectada en los últimos 30 días ({muniCanon}).",
                        Municipio = muniCanon,
                        Url = $"/Farms/Details?id={f.Id}",
                        AccionTexto = "Revisar Finca"
                    });
                }

                if (presionF.HasValue && presionF.Value > 105)
                {
                    alertasList.Add(new AlertaAccionableDto
                    {
                        Severidad = "ALTA",
                        Categoria = "Sobrepastoreo",
                        Titulo = $"Presión forrajera al {presionF.Value:0.0}% en {f.Nombre}",
                        Detalle = $"{ugmF:0.1} UGM sobre capacidad de {capUgmF:0.1} UGM ({areaMzF:0.1} mz en {muniCanon}).",
                        Municipio = muniCanon,
                        Url = $"/Pastures/Index?FincaFilter={f.Id}",
                        AccionTexto = "Ver Potreros"
                    });
                }

                if (!diasSinSync.HasValue || diasSinSync.Value > 7)
                {
                    alertasList.Add(new AlertaAccionableDto
                    {
                        Severidad = "MEDIA",
                        Categoria = "Sincronización App",
                        Titulo = $"{f.Nombre} sin sincronizar ({ultimoSyncTxt})",
                        Detalle = $"Productor {f.UsuarioApp?.Nombre ?? "N/D"} · {muniCanon}. Verificar envío móvil.",
                        Municipio = muniCanon,
                        Url = "/SyncLogs/Index",
                        AccionTexto = "Auditoría Sync"
                    });
                }
            }

            // Alertas por Retiro en Hembras Productivas, Partos Atrasados y Secado Ordeñadas
            foreach (var al in AlertasActivas.Where(a => a.EsHembraProductiva).Take(6))
            {
                alertasList.Add(new AlertaAccionableDto
                {
                    Severidad = "CRITICA",
                    Categoria = "Retiro Lácteo",
                    Titulo = $"Arete {al.IdentificacionAnimal} en retiro ({al.DiasRestantes}d restantes)",
                    Detalle = $"{al.FincaNombre} ({al.Municipio}) · {al.Medicamento} por {al.Enfermedad}. Libre el {al.FechaFinRetiro.AddDays(1):dd/MM/yyyy}.",
                    Municipio = al.Municipio,
                    Url = "/Animals/Index?Estado=EnTratamiento",
                    AccionTexto = "Ver Hato"
                });
            }

            if (VacasSecadoOrdenadasHoy > 0)
            {
                alertasList.Add(new AlertaAccionableDto
                {
                    Severidad = "ALTA",
                    Categoria = "Inconsistencia Secado",
                    Titulo = $"{VacasSecadoOrdenadasHoy} vaca(s) en período de secado ordeñadas hoy",
                    Detalle = "Detener ordeño para proteger la recuperación de la glándula mamaria y calidad de calostro.",
                    Municipio = "TODOS",
                    Url = "/Reproduction/Index",
                    AccionTexto = "Revisar Secado"
                });
            }

            if (PartosAtrasados > 0)
            {
                alertasList.Add(new AlertaAccionableDto
                {
                    Severidad = "ALTA",
                    Categoria = "Obstetricia",
                    Titulo = $"{PartosAtrasados} parto(s) atrasado(s) sin cierre de evento",
                    Detalle = "Verificar nacimiento en campo y registrar el evento Parto para actualizar natalidad y lactancia.",
                    Municipio = "TODOS",
                    Url = "/Reproduction/Index",
                    AccionTexto = "Plan Reproductivo"
                });
            }

            AlertasPrioritarias = alertasList
                .OrderBy(a => a.Severidad == "CRITICA" ? 0 : (a.Severidad == "ALTA" ? 1 : 2))
                .ThenBy(a => a.Categoria)
                .Take(16)
                .ToList();

            FincasDesempeno = FincasDesempeno
                .OrderByDescending(f => f.ScoreRiesgo)
                .ThenByDescending(f => f.Litros30dAptos)
                .ToList();

            // 14. Matriz Maestra de los 13 Municipios Oficiales de Chinandega (+ cualquier externo si existiera)
            var fincasPorMuni = fincasConGanado
                .GroupBy(f => ZootecniaHelper.ResolverMunicipioOficial(f.Municipio?.Nombre), StringComparer.OrdinalIgnoreCase)
                .ToDictionary(g => g.Key, g => g.ToList(), StringComparer.OrdinalIgnoreCase);

            var salud12mPorMuni = salud12m
                .GroupBy(s => s.M, StringComparer.OrdinalIgnoreCase)
                .ToDictionary(g => g.Key, g => g.ToList(), StringComparer.OrdinalIgnoreCase);

            var animalDia7dPorMuni = prods7d
                .Where(p => animalFincaMap.ContainsKey(p.AnimalId))
                .GroupBy(p => (Muni: animalFincaMap[p.AnimalId].Municipio, p.AnimalId, p.Fecha.Date))
                .Select(g => new { g.Key.Muni, Litros = (double)g.Sum(x => x.VolumenLitros) })
                .GroupBy(x => x.Muni, StringComparer.OrdinalIgnoreCase)
                .ToDictionary(g => g.Key, g => Math.Round(g.Average(x => x.Litros), 1), StringComparer.OrdinalIgnoreCase);

            var oficialesSet = new HashSet<string>(ZootecniaHelper.MunicipiosOficialesChinandega, StringComparer.OrdinalIgnoreCase);
            var nombresMunicipios = ZootecniaHelper.MunicipiosOficialesChinandega
                .Concat(fincasPorMuni.Keys.Where(k => !oficialesSet.Contains(k) && !k.Equals("Sin Municipio", StringComparison.OrdinalIgnoreCase)))
                .Distinct(StringComparer.OrdinalIgnoreCase)
                .ToList();

            EstadisticasMunicipios = nombresMunicipios
                .Select(muniName =>
                {
                    fincasPorMuni.TryGetValue(muniName, out var fList);
                    fList ??= new List<Finca>();

                    var ganaderosOp = fList
                        .Where(f => f.UsuarioApp != null && !f.UsuarioApp.IsDeleted && ganaderosActivosIds.Contains(f.UsuarioAppId))
                        .Select(f => f.UsuarioAppId)
                        .Distinct()
                        .Count();

                    var ganaderosDom = ganaderosDomiciliadosPorMuni.TryGetValue(muniName, out var gd) ? gd.Count : 0;

                    double ugmMuni = 0, areaMzM = 0, capUgmM = 0, ugmConPotM = 0;
                    int totalGanadoM = 0, vacasM = 0, hembrasVientreM = 0, hembrasProdM = 0, retirosProdM = 0, nac12M = 0, prenezConfM = 0;
                    var razasConteo = new Dictionary<string, int>(StringComparer.OrdinalIgnoreCase);
                    var gdpsM = new List<double>();
                    double lHoyM = 0, l30M = 0;

                    foreach (var f in fList)
                    {
                        var ugmF = ugmPorFinca.TryGetValue(f.Id, out var uf) ? uf : 0.0;
                        ugmMuni += ugmF;
                        lHoyM += litrosHoyAptosPorFinca.TryGetValue(f.Id, out var lh) ? lh : 0;
                        l30M += litros30dAptosPorFinca.TryGetValue(f.Id, out var l30) ? l30 : 0;

                        if (potrerosPorFinca.TryGetValue(f.Id, out var potsF) && potsF.Count > 0)
                        {
                            areaMzM += (double)potsF.Sum(p => p.AreaManzanas);
                            capUgmM += (double)potsF.Sum(p => p.AreaManzanas * p.CapacidadUgmPorMz);
                            ugmConPotM += ugmF;
                        }

                        foreach (var a in f.Animales)
                        {
                            totalGanadoM++;
                            var edadM = ZootecniaHelper.CalcularEdadMeses(a.FechaNacimiento, ahoraLocal);
                            if (a.Sexo == SexoAnimal.Hembra && edadM >= 24.0) vacasM++;
                            if (a.Sexo == SexoAnimal.Hembra && edadM >= 15.0) hembrasVientreM++;
                            if (hembrasProductivasIds.Contains(a.Id))
                            {
                                hembrasProdM++;
                                if (animalIdsEnRetiro.Contains(a.Id)) retirosProdM++;
                            }
                            if (a.FechaNacimiento.Date >= hace12MesesLocal) nac12M++;
                            if (estadoReproPorAnimal.TryGetValue(a.Id, out var er) && er.ConfirmadaPrenez) prenezConfM++;
                            if (gdpPorAnimal.TryGetValue(a.Id, out var gv)) gdpsM.Add(gv);

                            var razaNom = a.Raza?.Nombre ?? "Mestizo";
                            razasConteo[razaNom] = (razasConteo.TryGetValue(razaNom, out var rc) ? rc : 0) + 1;
                        }
                    }

                    var salud12M = salud12mPorMuni.TryGetValue(muniName, out var s12) ? s12 : new List<SaludAnalyticsPointDto>();
                    var morb12Pct = ZootecniaHelper.SafePct(salud12M.Select(s => s.AId).Distinct().Count(), totalGanadoM);

                    return new MunicipioMasterDto
                    {
                        Municipio = muniName,
                        EsOficialChinandega = oficialesSet.Contains(muniName),
                        TieneCobertura = fList.Count > 0,
                        TotalFincas = fList.Count,
                        TotalGanaderosOperativos = ganaderosOp,
                        TotalGanaderosDomiciliados = ganaderosDom,
                        TotalGanado = totalGanadoM,
                        ParticipacionHatoPct = ZootecniaHelper.SafePct(totalGanadoM, TotalAnimales),
                        VacasAdultas = vacasM,
                        TotalUGM = Math.Round(ugmMuni, 1),
                        UgmPorFinca = fList.Count > 0 ? Math.Round(ugmMuni / fList.Count, 1) : 0,
                        AreaPotrerosMz = Math.Round(areaMzM, 1),
                        AreaPotrerosHa = Math.Round(areaMzM * (double)ZootecniaHelper.HectareasPorManzana, 1),
                        CapacidadPotrerosUgm = Math.Round(capUgmM, 1),
                        CargaUgmPorMz = areaMzM > 0 ? Math.Round(ugmConPotM / areaMzM, 2) : null,
                        PresionForrajeraPct = capUgmM > 0 ? ZootecniaHelper.SafePct(ugmConPotM, capUgmM) : null,
                        ProduccionHoyLitros = Math.Round(lHoyM, 1),
                        Produccion30dLitros = Math.Round(l30M, 1),
                        Rendimiento7dLitrosVaca = animalDia7dPorMuni.TryGetValue(muniName, out var rm7) ? rm7 : 0.0,
                        InocuidadHatoPct = hembrasProdM > 0 ? ZootecniaHelper.SafePct(hembrasProdM - retirosProdM, hembrasProdM) : 100.0,
                        RetirosActivos = retirosProdM,
                        CasosSalud12m = salud12M.Count,
                        Morbilidad12mPct = morb12Pct,
                        Nacimientos12m = nac12M,
                        TasaPrenezConfirmadaPct = ZootecniaHelper.SafePct(prenezConfM, hembrasVientreM, cap: 100),
                        GdpPromedioGramosDia = gdpsM.Count > 0 ? Math.Round(gdpsM.Average(), 0) : null,
                        RazaPrincipal = razasConteo.Count > 0 ? razasConteo.OrderByDescending(kv => kv.Value).First().Key : "N/D"
                    };
                })
                .OrderByDescending(m => m.TotalGanado)
                .ThenByDescending(m => m.TotalFincas)
                .ThenBy(m => m.Municipio)
                .ToList();

            MunicipiosActivosCount = EstadisticasMunicipios.Count(m => m.EsOficialChinandega && m.TieneCobertura);
            CoberturaDepartamentalPct = ZootecniaHelper.SafePct(MunicipiosActivosCount, ZootecniaHelper.MunicipiosOficialesChinandega.Length);

            NacimientosUltimos12m = EstadisticasMunicipios.Sum(m => m.Nacimientos12m);
            TasaNatalidadEstimadaPct = ZootecniaHelper.SafePct(NacimientosUltimos12m, VacasAdultas);

            var liderGanado = EstadisticasMunicipios.OrderByDescending(m => m.TotalGanado).FirstOrDefault();
            if (liderGanado != null && liderGanado.TotalGanado > 0)
            {
                MunicipioLiderGanado = liderGanado.Municipio;
                LiderGanadoCantidad = liderGanado.TotalGanado;
                ConcentracionCr1GanadoPct = ZootecniaHelper.SafePct(liderGanado.TotalGanado, TotalAnimales);
                ConcentracionCr3GanadoPct = ZootecniaHelper.SafePct(EstadisticasMunicipios.Take(3).Sum(m => m.TotalGanado), TotalAnimales);
            }

            var liderGanaderos = EstadisticasMunicipios.OrderByDescending(m => m.TotalGanaderosOperativos).FirstOrDefault();
            if (liderGanaderos != null && liderGanaderos.TotalGanaderosOperativos > 0)
            {
                MunicipioLiderGanaderos = liderGanaderos.Municipio;
                LiderGanaderosCantidad = liderGanaderos.TotalGanaderosOperativos;
            }

            MunicipiosLista = EstadisticasMunicipios
                .OrderByDescending(m => m.TieneCobertura)
                .ThenBy(m => m.Municipio)
                .Select(m => m.Municipio)
                .ToList();

            var prod30dSlim = prodDiariaFincaDict
                .OrderBy(kv => kv.Key.Fecha)
                .Select(kv => new ProduccionDiaMuniDto
                {
                    F = kv.Key.Fecha.ToString("yyyy-MM-dd"),
                    M = kv.Value.Muni,
                    FId = kv.Key.FincaId,
                    AptL = Math.Round(kv.Value.Apt, 2),
                    DesL = Math.Round(kv.Value.Des, 2),
                    AmL = Math.Round(kv.Value.Am, 2),
                    PmL = Math.Round(kv.Value.Pm, 2),
                    Vacas = kv.Value.Vacas.Count
                })
                .ToList();

            AnalyticsPayload = new DashboardAnalyticsPayloadDto
            {
                HoyNicaraguaIso = hoyLocal.ToString("yyyy-MM-dd"),
                TotalGanaderosConFincaUnicos = GanaderosConFinca,
                TotalGanaderosSinFinca = GanaderosSinFinca,
                TotalGanaderosActivos = TotalGanaderosActivos,
                Municipios13 = EstadisticasMunicipios,
                Fincas = FincasDesempeno,
                Produccion30d = prod30dSlim,
                Animales = animalesSlim,
                CasosSalud = saludRaw,
                Partos12m = partos12mSlim,
                AlertasPrioritarias = AlertasPrioritarias
            };
        }

        public async Task<IActionResult> OnGetExportWordAsync()
        {
            await OnGetAsync();
            var ahoraLocal = ZootecniaHelper.AhoraNicaragua();

            var doc = new WordDocumentBuilder("Reporte Ejecutivo Dashboard — Chinandega (NI-CI)", landscape: true)
                .AddInstitutionalBanner(
                    "Torre de Control Pecuaria · Reporte Ejecutivo",
                    "Análisis Comparativo de los 13 Municipios de Chinandega y Desempeño de Fincas",
                    $"Emisión: {ahoraLocal:dd/MM/yyyy HH:mm} CST",
                    $"Cobertura: {MunicipiosActivosCount}/13 municipios ({CoberturaDepartamentalPct:0.0}%)")
                .AddKpiStrip(new[]
                {
                    ("Producción Hoy", $"{ProduccionHoyLitros:N1} L", $"Prom 7d: {PromedioDiario7dLitros:N1} L/d · {PromedioLitrosVaca7d:0.0} L/vaca"),
                    ("Censo Bovino", $"{TotalAnimales:N0} cab.", $"{TotalFincas} fincas · {GanaderosConFinca} prod. activos"),
                    ("Carga UGM", $"{TotalUGM:N1} UGM", AreaTotalManzanas > 0 ? $"{AreaTotalManzanas:N1} mz · Presión {PresionForrajeraPct:0.0}%" : $"{PromedioUgmPorFinca:N1} UGM/finca"),
                    ("Inocuidad & Preñez", $"{IndiceInocuidadPct:0.0}% / {TasaPrenezConfirmadaPct:0.0}%", $"Retiros: {RetirosHembrasProdCount} · GDP: {(GdpPromedioGramosDia.HasValue ? $"{GdpPromedioGramosDia.Value:0} g/d" : "N/D")}"),
                    ("Margen Est. 30d", $"${MargenNetoEst30dUsd:N2}", $"Ing: ${IngresosEst30dUsd:N2} · Cos: ${CostosEst30dUsd:N2}")
                })
                .AddSectionTitle("1. Matriz Comparativa de los 13 Municipios Oficiales de Chinandega", "Líder en ganado: " + MunicipioLiderGanado + $" ({LiderGanadoCantidad} cab., CR1 {ConcentracionCr1GanadoPct:0.0}%) · Líder en ganaderos: {MunicipioLiderGanaderos} ({LiderGanaderosCantidad} prod.).")
                .AddTable(
                    headers: new[] { "Municipio", "Fincas", "Ganad.", "Cabezas (%)", "UGM", "Área (mz)", "Leche 30d (L)", "L/Vaca 7d", "Inocuidad", "Morb. 12m", "Crías 12m", "Raza Top" },
                    rows: EstadisticasMunicipios.Select(m => (IReadOnlyList<string>)new[]
                    {
                        m.TieneCobertura ? m.Municipio : $"{m.Municipio} (s/c)",
                        m.TotalFincas.ToString(),
                        m.TotalGanaderosOperativos.ToString(),
                        $"{m.TotalGanado} ({m.ParticipacionHatoPct:0.0}%)",
                        m.TotalUGM.ToString("N1"),
                        m.AreaPotrerosMz.ToString("N1"),
                        m.Produccion30dLitros.ToString("N1"),
                        m.Rendimiento7dLitrosVaca > 0 ? m.Rendimiento7dLitrosVaca.ToString("0.0") : "—",
                        $"{m.InocuidadHatoPct:0.0}%",
                        $"{m.Morbilidad12mPct:0.0}%",
                        m.Nacimientos12m.ToString(),
                        m.RazaPrincipal
                    }).ToList(),
                    rightAlignCols: new[] { false, true, true, true, true, true, true, true, true, true, true, false },
                    colWeightRatios: new[] { 1.5, 0.55, 0.6, 0.95, 0.65, 0.65, 0.9, 0.7, 0.75, 0.75, 0.65, 1.0 },
                    totalRow: new[] { "CONSOLIDADO (13)", TotalFincas.ToString(), GanaderosConFinca.ToString(), $"{TotalAnimales} (100%)", TotalUGM.ToString("N1"), AreaTotalManzanas.ToString("N1"), Produccion30dLitros.ToString("N1"), PromedioLitrosVaca7d.ToString("0.0"), $"{IndiceInocuidadPct:0.0}%", $"{Morbilidad12mPct:0.0}%", NacimientosUltimos12m.ToString(), "Chinandega" }
                )
                .AddSectionTitle("2. Ranking Operativo de Fincas (Score de Riesgo y Desempeño 30d)")
                .AddTable(
                    headers: new[] { "Finca", "Ganadero", "Municipio", "Cabezas", "UGM", "Leche 30d (L)", "L/Vaca 7d", "Margen Est. 30d", "Score Riesgo", "Último Sync" },
                    rows: FincasDesempeno.Select(f => (IReadOnlyList<string>)new[]
                    {
                        f.Nombre, f.Ganadero, f.Municipio, f.TotalAnimales.ToString(), f.TotalUGM.ToString("N1"),
                        f.Litros30dAptos.ToString("N1"), f.Rendimiento7dLitrosVaca.ToString("0.0"),
                        $"${f.MargenEst30dUsd:N2}", $"{f.ScoreRiesgo}/100", f.UltimoSyncTexto
                    }).ToList(),
                    rightAlignCols: new[] { false, false, false, true, true, true, true, true, true, true },
                    colWeightRatios: new[] { 1.3, 1.2, 1.0, 0.6, 0.6, 0.9, 0.7, 0.95, 0.75, 0.8 },
                    emptyMessage: "No hay fincas registradas."
                )
                .AddInfoNote($"Nota metodológica: Ganaderos únicos con finca = {GanaderosConFinca} (+ {GanaderosSinFinca} registrados en app sin finca = {TotalGanaderosActivos} activos). Modelo económico de referencia: $0.45/L · $0.80/UGM·día · $8.50/tratamiento · C$ 36.62/USD · 1 mz = 0.7026 ha.");

            return File(doc.Build(), WordDocumentBuilder.ContentType, $"reporte_dashboard_chinandega_{ahoraLocal:yyyyMMdd_HHmm}.docx");
        }
    }
}
