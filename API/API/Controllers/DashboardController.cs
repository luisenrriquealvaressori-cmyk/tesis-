using System;
using System.Collections.Generic;
using System.Linq;
using System.Threading.Tasks;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using API.Data;
using API.DTOs;
using API.Models;
using API.Services;
using Microsoft.AspNetCore.Authorization;

namespace API.Controllers
{
    [ApiController]
    [Route("api/[controller]")]
    [Authorize(Roles = "Supervisor,Administrador,Admin")]
    public class DashboardController : ControllerBase
    {
        private readonly AgroDbContext _context;

        public DashboardController(AgroDbContext context)
        {
            _context = context;
        }

        [HttpGet("kpis")]
        public async Task<IActionResult> GetKpis()
        {
            var totalFincas = await _context.Fincas.AsNoTracking().CountAsync();
            var animales = await _context.Animales.AsNoTracking().ToListAsync();
            var totalVacas = animales.Count;

            var ahoraLocal = ZootecniaHelper.AhoraNicaragua();
            var hoyLocal = ahoraLocal.Date;

            var ultimosPesosPorAnimal = await _context.Pesajes
                .AsNoTracking()
                .GroupBy(p => p.AnimalId)
                .Select(g => new
                {
                    AnimalId = g.Key,
                    PesoKg = g.OrderByDescending(p => p.FechaPesaje).Select(p => (decimal?)p.PesoKg).FirstOrDefault()
                })
                .ToDictionaryAsync(x => x.AnimalId, x => x.PesoKg);

            double totalUGM = 0;
            foreach (var a in animales)
            {
                decimal? ultimoPeso = ultimosPesosPorAnimal.TryGetValue(a.Id, out var peso) && peso.HasValue && peso.Value > 0m
                    ? peso.Value
                    : null;
                totalUGM += ZootecniaHelper.CalcularUgm(a, ahoraLocal, ultimoPeso);
            }

            var fechaCorteRetiro = hoyLocal.AddDays(-125);
            var tratamientosRecientes = await _context.Tratamientos
                .Include(t => t.Medicamento)
                .Include(t => t.RegistroSalud)
                    .ThenInclude(r => r!.Animal)
                .Where(t =>
                    t.Medicamento != null &&
                    t.Medicamento.DiasRetiroLeche > 0 &&
                    t.RegistroSalud != null &&
                    !t.RegistroSalud.IsDeleted &&
                    t.RegistroSalud.FechaDeteccion >= fechaCorteRetiro)
                .AsNoTracking()
                .ToListAsync();

            var retirosActivos = ZootecniaHelper.EvaluarRetirosActivos(tratamientosRecientes, hoyLocal);
            var animalIdsEnRetiro = retirosActivos.Keys.ToHashSet();

            var produccionHoy = await _context.ProduccionLeche
                .AsNoTracking()
                .Where(p => p.Fecha >= hoyLocal && p.Fecha < hoyLocal.AddDays(1))
                .ToListAsync();

            var produccionComercializableHoy = produccionHoy
                .Where(p => !animalIdsEnRetiro.Contains(p.AnimalId))
                .ToList();

            var litrosHoy = Math.Round((double)produccionComercializableHoy.Sum(p => p.VolumenLitros), 1);
            var kgHoy = Math.Round(litrosHoy * (double)ZootecniaHelper.FactorDensidadLecheKgPorL, 1);

            var vacasOrdenadasHoy = produccionComercializableHoy.Select(p => p.AnimalId).Distinct().Count();
            var promedioLitrosVaca = vacasOrdenadasHoy > 0 ? Math.Round(litrosHoy / vacasOrdenadasHoy, 1) : 0.0;

            return Ok(new DashboardKpiDto
            {
                TotalFincas = totalFincas,
                TotalVacas = totalVacas,
                TotalUGM = Math.Round(totalUGM, 1),
                AlertasMedicas = retirosActivos.Count,
                ProduccionHoyLitros = litrosHoy,
                ProduccionHoyKg = kgHoy,
                PromedioLitrosVaca = promedioLitrosVaca
            });
        }

        [HttpGet("produccion-tendencia")]
        public async Task<IActionResult> GetProduccionTendencia()
        {
            var hoyLocal = ZootecniaHelper.HoyNicaragua();
            var hace7Dias = hoyLocal.AddDays(-6);
            var corteTratamientos = hace7Dias.AddDays(-125);

            var producciones = await _context.ProduccionLeche
                .AsNoTracking()
                .Where(p => p.Fecha >= hace7Dias && p.Fecha < hoyLocal.AddDays(1))
                .ToListAsync();

            var tratamientosPorAnimal = (await _context.Tratamientos
                .Include(t => t.Medicamento)
                .Include(t => t.RegistroSalud)
                .Where(t =>
                    t.Medicamento != null &&
                    t.Medicamento.DiasRetiroLeche > 0 &&
                    t.RegistroSalud != null &&
                    !t.RegistroSalud.IsDeleted &&
                    t.RegistroSalud.FechaDeteccion >= corteTratamientos)
                .AsNoTracking()
                .ToListAsync())
                .GroupBy(t => t.RegistroSalud!.AnimalId)
                .ToDictionary(g => g.Key, g => g.ToList());

            var result = new List<ProduccionTendenciaDto>();
            for (int i = 0; i < 7; i++)
            {
                var targetDate = hace7Dias.AddDays(i);
                var prodDia = producciones
                    .Where(p =>
                        p.Fecha.Date == targetDate.Date &&
                        (!tratamientosPorAnimal.TryGetValue(p.AnimalId, out var ts) || !ZootecniaHelper.EsFechaEnRetiro(ts, targetDate)))
                    .Sum(p => (double)p.VolumenLitros);
                result.Add(new ProduccionTendenciaDto
                {
                    Fecha = targetDate.ToString("dd/MM"),
                    Litros = Math.Round(prodDia, 1),
                    Kg = Math.Round(prodDia * (double)ZootecniaHelper.FactorDensidadLecheKgPorL, 1)
                });
            }

            return Ok(result);
        }

        [HttpGet("mapa-fincas")]
        public async Task<IActionResult> GetMapaFincas()
        {
            var ahoraLocal = ZootecniaHelper.AhoraNicaragua();
            var hoyLocal = ahoraLocal.Date;
            var corteTrat = hoyLocal.AddDays(-125);

            var fincas = await _context.Fincas
                .Include(f => f.UsuarioApp)
                .Include(f => f.Municipio)
                .Include(f => f.Animales)
                .AsNoTracking()
                .ToListAsync();

            var ultimosPesos = await _context.Pesajes
                .AsNoTracking()
                .GroupBy(p => p.AnimalId)
                .Select(g => new
                {
                    AnimalId = g.Key,
                    PesoKg = g.OrderByDescending(p => p.FechaPesaje).Select(p => (decimal?)p.PesoKg).FirstOrDefault()
                })
                .ToDictionaryAsync(x => x.AnimalId, x => x.PesoKg);

            var tratamientosRetiro = await _context.Tratamientos
                .Include(t => t.Medicamento)
                .Include(t => t.RegistroSalud)
                    .ThenInclude(r => r!.Animal)
                .Where(t =>
                    t.Medicamento != null &&
                    t.Medicamento.DiasRetiroLeche > 0 &&
                    t.RegistroSalud != null &&
                    !t.RegistroSalud.IsDeleted &&
                    t.RegistroSalud.FechaDeteccion >= corteTrat)
                .AsNoTracking()
                .ToListAsync();

            var fincasConRetiro = ZootecniaHelper.EvaluarRetirosActivos(tratamientosRetiro, hoyLocal)
                .Values
                .Where(r => r.FincaId != Guid.Empty)
                .Select(r => r.FincaId)
                .ToHashSet();

            var ultimasEnfermedades = await _context.RegistrosSalud
                .Include(rs => rs.Enfermedad)
                .Include(rs => rs.Animal)
                .Where(rs => rs.Animal != null)
                .GroupBy(rs => rs.Animal!.FincaId)
                .Select(g => new
                {
                    FincaId = g.Key,
                    Enfermedad = g.OrderByDescending(rs => rs.FechaDeteccion)
                        .Select(rs => rs.Enfermedad != null ? rs.Enfermedad.Nombre : null)
                        .FirstOrDefault()
                })
                .AsNoTracking()
                .ToDictionaryAsync(x => x.FincaId, x => x.Enfermedad);

            var fincasData = fincas.Select(f =>
            {
                double ugm = 0;
                foreach (var a in f.Animales)
                {
                    decimal? peso = ultimosPesos.TryGetValue(a.Id, out var pk) && pk.HasValue && pk.Value > 0m ? pk.Value : null;
                    ugm += ZootecniaHelper.CalcularUgm(a, ahoraLocal, peso);
                }

                bool tieneAlertas = fincasConRetiro.Contains(f.Id) || f.Animales.Any(a => a.Estado != EstadoSalud.Sana);
                ultimasEnfermedades.TryGetValue(f.Id, out var ultimaAlerta);

                return new MapaFincaDto
                {
                    Id = f.Id,
                    Nombre = f.Nombre,
                    GanaderoNombre = f.UsuarioApp != null ? f.UsuarioApp.Nombre : "No asignado",
                    Municipio = f.Municipio != null ? f.Municipio.Nombre : "",
                    Comarca = f.Comarca,
                    Latitud = f.Latitud,
                    Longitud = f.Longitud,
                    TotalGanado = f.Animales.Count,
                    TotalUGM = Math.Round(ugm, 1),
                    TieneAlertasSanitarias = tieneAlertas,
                    UltimaAlerta = ultimaAlerta
                };
            }).ToList();

            return Ok(fincasData);
        }

        // ── GET /api/dashboard/finca/{id} — Detalle completo de una finca ─────
        [HttpGet("finca/{id:guid}")]
        public async Task<IActionResult> GetFincaDetalle(Guid id)
        {
            var finca = await _context.Fincas
                .Include(f => f.UsuarioApp).ThenInclude(u => u!.Municipio)
                .Include(f => f.Municipio)
                .Include(f => f.Animales).ThenInclude(a => a.Raza)
                .AsNoTracking()
                .FirstOrDefaultAsync(f => f.Id == id);

            if (finca == null) return NotFound(new { error = "Finca no encontrada" });

            var ahoraLocal = ZootecniaHelper.AhoraNicaragua();
            var hoyLocal = ahoraLocal.Date;
            var hace30Dias = hoyLocal.AddDays(-29);
            var corteTratamientos = hace30Dias.AddDays(-125);

            var animales = finca.Animales.ToList();
            var animalIds = animales.Select(a => a.Id).ToList();

            var ultimosPesos = animalIds.Count == 0
                ? new Dictionary<Guid, decimal?>()
                : await _context.Pesajes
                    .AsNoTracking()
                    .Where(p => animalIds.Contains(p.AnimalId))
                    .GroupBy(p => p.AnimalId)
                    .Select(g => new
                    {
                        AnimalId = g.Key,
                        PesoKg = g.OrderByDescending(p => p.FechaPesaje).Select(p => (decimal?)p.PesoKg).FirstOrDefault()
                    })
                    .ToDictionaryAsync(x => x.AnimalId, x => x.PesoKg);

            double totalUgm = 0;
            var animalItems = animales.Select(a =>
            {
                var edadMeses = (int)Math.Floor((ahoraLocal - a.FechaNacimiento).TotalDays / 30.4375);
                decimal? peso = ultimosPesos.TryGetValue(a.Id, out var pk) && pk.HasValue && pk.Value > 0m ? pk.Value : null;
                double ugm = ZootecniaHelper.CalcularUgm(a, ahoraLocal, peso);
                totalUgm += ugm;

                return new AnimalItemDto
                {
                    Id = a.Id,
                    Identificacion = a.Identificacion,
                    Sexo = a.Sexo == SexoAnimal.Macho ? "Macho" : "Hembra",
                    Raza = a.Raza?.Nombre ?? "—",
                    EdadMeses = edadMeses,
                    Estado = a.Estado == EstadoSalud.Sana ? "Sana"
                           : a.Estado == EstadoSalud.Enferma ? "Enferma" : "En Tratamiento",
                    Ugm = Math.Round(ugm, 1)
                };
            }).ToList();

            var tratamientosFinca = animalIds.Count == 0
                ? new List<Tratamiento>()
                : await _context.Tratamientos
                    .Include(t => t.Medicamento)
                    .Include(t => t.RegistroSalud)
                        .ThenInclude(r => r!.Animal)
                    .Where(t =>
                        t.Medicamento != null &&
                        t.Medicamento.DiasRetiroLeche > 0 &&
                        t.RegistroSalud != null &&
                        !t.RegistroSalud.IsDeleted &&
                        animalIds.Contains(t.RegistroSalud.AnimalId) &&
                        t.RegistroSalud.FechaDeteccion >= corteTratamientos)
                    .AsNoTracking()
                    .ToListAsync();

            var retirosFinca = ZootecniaHelper.EvaluarRetirosActivos(tratamientosFinca, hoyLocal);
            var idsEnRetiroHoy = retirosFinca.Keys.ToHashSet();
            var tratamientosPorAnimal = tratamientosFinca
                .GroupBy(t => t.RegistroSalud!.AnimalId)
                .ToDictionary(g => g.Key, g => g.ToList());

            var prodsHoyRaw = animalIds.Count == 0
                ? new List<ProduccionLeche>()
                : await _context.ProduccionLeche
                    .AsNoTracking()
                    .Where(p => animalIds.Contains(p.AnimalId) && p.Fecha >= hoyLocal && p.Fecha < hoyLocal.AddDays(1))
                    .ToListAsync();

            var produccionHoy = (double)prodsHoyRaw
                .Where(p => !idsEnRetiroHoy.Contains(p.AnimalId))
                .Sum(p => p.VolumenLitros);

            var salud = animalIds.Count == 0
                ? new List<RegistroSaludItemDto>()
                : await _context.RegistrosSalud
                    .Include(rs => rs.Animal)
                    .Include(rs => rs.Enfermedad)
                    .Include(rs => rs.Tratamientos).ThenInclude(t => t.Medicamento)
                    .Where(rs => animalIds.Contains(rs.AnimalId))
                    .OrderByDescending(rs => rs.FechaDeteccion)
                    .Take(20)
                    .AsNoTracking()
                    .Select(rs => new RegistroSaludItemDto
                    {
                        Id = rs.Id,
                        AnimalIdentificacion = rs.Animal != null ? rs.Animal.Identificacion : "—",
                        Enfermedad = rs.Enfermedad != null ? rs.Enfermedad.Nombre : "—",
                        Observaciones = rs.Observaciones,
                        FechaDeteccion = rs.FechaDeteccion,
                        Medicamentos = rs.Tratamientos
                            .Where(t => t.Medicamento != null)
                            .Select(t => t.Medicamento!.NombreComercial)
                            .ToList()
                    })
                    .ToListAsync();

            var producciones30 = animalIds.Count == 0
                ? new List<ProduccionLeche>()
                : await _context.ProduccionLeche
                    .AsNoTracking()
                    .Where(p => animalIds.Contains(p.AnimalId) && p.Fecha >= hace30Dias && p.Fecha < hoyLocal.AddDays(1))
                    .ToListAsync();

            var tendencia = Enumerable.Range(0, 30).Select(i =>
            {
                var d = hace30Dias.AddDays(i);
                var l = producciones30
                    .Where(p =>
                        p.Fecha.Date == d.Date &&
                        (!tratamientosPorAnimal.TryGetValue(p.AnimalId, out var ts) || !ZootecniaHelper.EsFechaEnRetiro(ts, d)))
                    .Sum(p => (double)p.VolumenLitros);
                return new ProduccionTendenciaDto
                {
                    Fecha = d.ToString("dd/MM"),
                    Litros = Math.Round(l, 1),
                    Kg = Math.Round(l * (double)ZootecniaHelper.FactorDensidadLecheKgPorL, 1)
                };
            }).ToList();

            var dto = new FincaDetalleDto
            {
                Id = finca.Id,
                Nombre = finca.Nombre,
                GanaderoNombre = finca.UsuarioApp?.Nombre ?? "—",
                GanaderoTelefono = finca.UsuarioApp?.Telefono ?? "—",
                Municipio = finca.Municipio?.Nombre ?? "—",
                Comarca = finca.Comarca,
                Latitud = finca.Latitud,
                Longitud = finca.Longitud,
                TotalAnimales = animales.Count,
                TotalHembras = animales.Count(a => a.Sexo == SexoAnimal.Hembra),
                TotalMachos = animales.Count(a => a.Sexo == SexoAnimal.Macho),
                AnimalesEnfermos = animales.Count(a => a.Estado != EstadoSalud.Sana),
                TotalUGM = Math.Round(totalUgm, 1),
                ProduccionHoyLitros = Math.Round(produccionHoy, 1),
                ProduccionHoyKg = Math.Round(produccionHoy * (double)ZootecniaHelper.FactorDensidadLecheKgPorL, 1),
                TieneAlertasSanitarias = retirosFinca.Count > 0 || animales.Any(a => a.Estado != EstadoSalud.Sana),
                Animales = animalItems,
                UltimosSalud = salud,
                Tendencia30Dias = tendencia
            };

            return Ok(dto);
        }

        // ── GET /api/dashboard/animales — Lista global de todos los animales ──
        [HttpGet("animales")]
        public async Task<IActionResult> GetAnimalesGlobal()
        {
            var ahoraLocal = ZootecniaHelper.AhoraNicaragua();

            var ultimosPesos = await _context.Pesajes
                .AsNoTracking()
                .GroupBy(p => p.AnimalId)
                .Select(g => new
                {
                    AnimalId = g.Key,
                    PesoKg = g.OrderByDescending(p => p.FechaPesaje).Select(p => (double?)p.PesoKg).FirstOrDefault()
                })
                .ToDictionaryAsync(x => x.AnimalId, x => x.PesoKg);

            var raw = await _context.Animales
                .Include(a => a.Finca).ThenInclude(f => f!.UsuarioApp)
                .Include(a => a.Raza)
                .AsNoTracking()
                .OrderBy(a => a.Finca!.Nombre).ThenBy(a => a.Identificacion)
                .ToListAsync();

            var animales = raw.Select(a => new AnimalGlobalDto
            {
                Id = a.Id,
                Identificacion = a.Identificacion,
                Finca = a.Finca != null ? a.Finca.Nombre : "—",
                FincaId = a.FincaId,
                Ganadero = a.Finca != null && a.Finca.UsuarioApp != null ? a.Finca.UsuarioApp.Nombre : "—",
                Raza = a.Raza != null ? a.Raza.Nombre : "—",
                Sexo = a.Sexo == SexoAnimal.Macho ? "Macho" : "Hembra",
                EdadMeses = (int)Math.Floor((ahoraLocal - a.FechaNacimiento).TotalDays / 30.4375),
                Estado = a.Estado == EstadoSalud.Sana ? "Sana"
                       : a.Estado == EstadoSalud.Enferma ? "Enferma" : "En Tratamiento",
                FechaNacimiento = a.FechaNacimiento,
                UltimoPesoKg = ultimosPesos.TryGetValue(a.Id, out var pk) ? pk : null
            }).ToList();

            return Ok(animales);
        }

        // ── GET /api/dashboard/reportes — Resumen de reportes estadísticos ───
        [HttpGet("reportes")]
        public async Task<IActionResult> GetReportes()
        {
            var ahoraLocal = ZootecniaHelper.AhoraNicaragua();
            var hace12Meses = new DateTime(ahoraLocal.Year, ahoraLocal.Month, 1).AddMonths(-11);

            // Producción mensual agregada en SQL (últimos 12 meses)
            var prodsPorMes = await _context.ProduccionLeche
                .AsNoTracking()
                .Where(p => p.Fecha >= hace12Meses)
                .GroupBy(p => new { p.Fecha.Year, p.Fecha.Month })
                .Select(g => new { g.Key.Year, g.Key.Month, Total = (double)g.Sum(x => x.VolumenLitros) })
                .ToDictionaryAsync(x => (x.Year, x.Month), x => x.Total);

            var produccionMensual = Enumerable.Range(0, 12).Select(i =>
            {
                var mes = hace12Meses.AddMonths(i);
                var l = prodsPorMes.TryGetValue((mes.Year, mes.Month), out var tot) ? tot : 0.0;
                return new ProduccionMensualDto
                {
                    Mes = mes.ToString("MMM yy"),
                    Litros = Math.Round(l, 1),
                    Kg = Math.Round(l * (double)ZootecniaHelper.FactorDensidadLecheKgPorL, 1)
                };
            }).ToList();

            // Enfermedades más frecuentes
            var enfermedades = await _context.RegistrosSalud
                .AsNoTracking()
                .GroupBy(rs => rs.Enfermedad!.Nombre)
                .Select(g => new EnfermedadFrecuenciaDto
                {
                    Enfermedad = g.Key ?? "Desconocida",
                    TotalCasos = g.Count()
                })
                .OrderByDescending(e => e.TotalCasos)
                .Take(10)
                .ToListAsync();

            // Ranking de fincas por producción
            var fincasList = await _context.Fincas
                .Include(f => f.UsuarioApp)
                .Include(f => f.Animales)
                .AsNoTracking()
                .ToListAsync();

            var produccionPorAnimal = await _context.ProduccionLeche
                .AsNoTracking()
                .GroupBy(p => p.AnimalId)
                .Select(g => new { AnimalId = g.Key, TotalLitros = (double)g.Sum(x => x.VolumenLitros) })
                .ToDictionaryAsync(x => x.AnimalId, x => x.TotalLitros);

            var ranking = fincasList
                .Select(f =>
                {
                    var animalIds = f.Animales.Select(a => a.Id).ToHashSet();
                    var litros = produccionPorAnimal
                        .Where(kvp => animalIds.Contains(kvp.Key))
                        .Sum(kvp => kvp.Value);

                    return new RankingFincaDto
                    {
                        Finca = f.Nombre,
                        Ganadero = f.UsuarioApp != null ? f.UsuarioApp.Nombre : "—",
                        LitrosTotales = Math.Round(litros, 1),
                        TotalAnimales = f.Animales.Count
                    };
                })
                .OrderByDescending(r => r.LitrosTotales)
                .Take(10)
                .ToList();

            // Censo ganadero proyectando solo campos requeridos
            var animalesCenso = await _context.Animales
                .AsNoTracking()
                .Select(a => new
                {
                    a.Sexo,
                    a.FechaNacimiento,
                    Raza = a.Raza != null ? a.Raza.Nombre : "Desconocida"
                })
                .ToListAsync();

            var censo = new CensoGanaderoDto
            {
                TotalHembras = animalesCenso.Count(a => a.Sexo == SexoAnimal.Hembra),
                TotalMachos = animalesCenso.Count(a => a.Sexo == SexoAnimal.Macho),
                Adultos = animalesCenso.Count(a => (ahoraLocal - a.FechaNacimiento).TotalDays / 30.4375 >= 24.0),
                Jovenes = animalesCenso.Count(a =>
                {
                    var m = (ahoraLocal - a.FechaNacimiento).TotalDays / 30.4375;
                    return m >= 12.0 && m < 24.0;
                }),
                Crias = animalesCenso.Count(a => (ahoraLocal - a.FechaNacimiento).TotalDays / 30.4375 < 12.0),
                PorRaza = animalesCenso.GroupBy(a => a.Raza)
                    .Select(g => new RazaDistribucionDto { Raza = g.Key, Total = g.Count() })
                    .OrderByDescending(r => r.Total).ToList()
            };

            return Ok(new ReporteResumenDto
            {
                ProduccionMensual = produccionMensual,
                EnfermedadesFrecuentes = enfermedades,
                RankingFincas = ranking,
                CensoGanadero = censo
            });
        }

        // ── GET /api/dashboard/alertas — Alertas activas del sistema ─────────
        [HttpGet("alertas")]
        public async Task<IActionResult> GetAlertas()
        {
            var alertas = new List<AlertaDto>();
            var ahoraLocal = ZootecniaHelper.AhoraNicaragua();
            var hoyLocal = ahoraLocal.Date;
            var ahoraUtc = DateTime.UtcNow;

            // Retiros sanitarios activos
            var corteTratamientos = hoyLocal.AddDays(-125);
            var tratamientos = await _context.Tratamientos
                .Include(t => t.Medicamento)
                .Include(t => t.RegistroSalud)
                    .ThenInclude(rs => rs!.Animal)
                        .ThenInclude(a => a!.Finca)
                .Include(t => t.RegistroSalud)
                    .ThenInclude(rs => rs!.Enfermedad)
                .Where(t =>
                    t.Medicamento != null &&
                    t.Medicamento.DiasRetiroLeche > 0 &&
                    t.RegistroSalud != null &&
                    !t.RegistroSalud.IsDeleted &&
                    t.RegistroSalud.FechaDeteccion >= corteTratamientos)
                .AsNoTracking()
                .ToListAsync();

            var retiros = ZootecniaHelper.EvaluarRetirosActivos(tratamientos, hoyLocal)
                .Values
                .OrderBy(r => r.DiasRestantes)
                .Take(10);

            alertas.AddRange(retiros.Select(r => new AlertaDto
            {
                Tipo = "sanitaria",
                Titulo = $"Retiro activo ({r.DiasRestantes}d): {r.Enfermedad}",
                Descripcion = $"Animal {r.Identificacion} — Finca {r.FincaNombre} ({r.Medicamento})",
                Fecha = r.FechaDeteccion,
                FincaId = r.FincaId != Guid.Empty ? r.FincaId.ToString() : null
            }));

            // Fincas sin sync en más de 7 días
            var hace7DiasUtc = ahoraUtc.AddDays(-7);
            var fincasSinSync = await _context.Fincas
                .AsNoTracking()
                .Where(f => !_context.AuditoriaLogs
                    .Any(al => al.FincaId == f.Id && al.FechaSincronizacion >= hace7DiasUtc))
                .Take(5)
                .ToListAsync();

            alertas.AddRange(fincasSinSync.Select(f => new AlertaDto
            {
                Tipo = "sync",
                Titulo = "Finca sin sincronizar",
                Descripcion = $"{f.Nombre} no ha sincronizado en más de 7 días",
                Fecha = ahoraLocal,
                FincaId = f.Id.ToString()
            }));

            // Nuevos ganaderos (últimas 24h)
            var hace24hUtc = ahoraUtc.AddHours(-24);
            var nuevosGanaderos = await _context.UsuariosApp
                .AsNoTracking()
                .Where(u => u.CreatedAt >= hace24hUtc)
                .Take(5)
                .ToListAsync();

            alertas.AddRange(nuevosGanaderos.Select(u => new AlertaDto
            {
                Tipo = "nuevo_ganadero",
                Titulo = "Nuevo ganadero registrado",
                Descripcion = $"{u.Nombre} se registró en la app móvil",
                Fecha = ZootecniaHelper.ConvertirANicaragua(u.CreatedAt)
            }));

            return Ok(alertas.OrderByDescending(a => a.Fecha));
        }
    }
}
