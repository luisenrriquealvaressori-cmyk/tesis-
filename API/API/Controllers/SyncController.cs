using System;
using System.Linq;
using System.Threading.Tasks;
using System.Collections.Generic;
using System.Security.Claims;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Logging;
using Microsoft.AspNetCore.Authorization;
using API.Data;
using API.Models;
using API.DTOs;
using API.Services;

namespace API.Controllers
{
    [ApiController]
    [Route("api/[controller]")]
    [Authorize]
    public class SyncController : ControllerBase
    {
        private readonly AgroDbContext _context;
        private readonly ILogger<SyncController> _logger;
        private readonly IHostEnvironment _env;

        public SyncController(AgroDbContext context, ILogger<SyncController> logger, IHostEnvironment env)
        {
            _context = context;
            _logger = logger;
            _env = env;
        }

        /// <summary>Ping ligero para que la app verifique que el servidor está en línea (sin descargar catálogos).</summary>
        [AllowAnonymous]
        [HttpGet("health")]
        public IActionResult Health() => Ok(new { status = "ok", utc = DateTime.UtcNow });

        [AllowAnonymous]
        [HttpGet("pull")]
        public async Task<ActionResult<SyncPullResponse>> Pull()
        {
            var response = new SyncPullResponse
            {
                Departamentos = await _context.Departamentos.AsNoTracking()
                    .Select(d => new DepartamentoCatalogDto { Id = d.Id, Nombre = d.Nombre })
                    .ToListAsync(),
                Municipios = await _context.Municipios.AsNoTracking()
                    .Select(m => new MunicipioCatalogDto { Id = m.Id, DepartamentoId = m.DepartamentoId, Nombre = m.Nombre })
                    .ToListAsync(),
                Comarcas = await _context.Comarcas.AsNoTracking()
                    .Select(c => new ComarcaCatalogDto { Id = c.Id, MunicipioId = c.MunicipioId, Nombre = c.Nombre })
                    .ToListAsync(),
                Razas = await _context.Razas.AsNoTracking()
                    .Select(r => new RazaCatalogDto { Id = r.Id, Nombre = r.Nombre, OrigenGenetico = r.OrigenGenetico, Proposito = (int)r.Proposito, Descripcion = r.Descripcion })
                    .ToListAsync(),
                Enfermedades = await _context.Enfermedades.AsNoTracking()
                    .Select(e => new EnfermedadCatalogDto { Id = e.Id, Nombre = e.Nombre, Descripcion = e.Descripcion, NotificacionObligatoria = e.NotificacionObligatoria })
                    .ToListAsync(),
                Sintomas = await GetSintomaCatalogDtosAsync(),
                Medicamentos = await _context.Medicamentos.AsNoTracking()
                    .Select(m => new MedicamentoCatalogDto { Id = m.Id, NombreComercial = m.NombreComercial, PrincipioActivo = m.PrincipioActivo, ViaAdministracion = m.ViaAdministracion, DiasRetiroLeche = m.DiasRetiroLeche })
                    .ToListAsync()
            };

            return Ok(response);
        }

        private async Task<List<SintomaCatalogDto>> GetSintomaCatalogDtosAsync()
        {
            var sintomas = await _context.Sintomas.AsNoTracking().ToListAsync();
            // Materializar primero para evitar que Npgsql traduzca Min(Guid) -> SQL min(uuid) inexistente en PostgreSQL.
            var enfermedadSintomas = await _context.EnfermedadSintomas
                .AsNoTracking()
                .ToListAsync();
            var enfermedadMap = enfermedadSintomas
                .GroupBy(es => es.SintomaId)
                .ToDictionary(
                    g => g.Key,
                    g => g.Count() == 1 ? (Guid?)g.First().EnfermedadId : null);

            return sintomas.Select(s => new SintomaCatalogDto
            {
                Id = s.Id,
                Nombre = s.Nombre,
                EnfermedadId = enfermedadMap.TryGetValue(s.Id, out var eid) ? eid : null
            }).ToList();
        }

        /// <summary>
        /// Descarga los datos operativos del usuario autenticado.
        /// Soporta sincronización incremental opcional mediante <paramref name="since"/> (UTC).
        /// </summary>
        [HttpGet("pull-user-data")]
        public async Task<ActionResult<UserDataPullResponse>> PullUserData([FromQuery] DateTime? since = null)
        {
            var usuarioIdStr = User.FindFirstValue(ClaimTypes.NameIdentifier)
                               ?? User.FindFirstValue("sub");

            if (string.IsNullOrEmpty(usuarioIdStr) || !Guid.TryParse(usuarioIdStr, out var usuarioId))
                return Unauthorized(new { error = "Token inválido o sin usuario identificado." });

            DateTime? sinceUtc = since.HasValue
                ? DateTime.SpecifyKind(since.Value.ToUniversalTime(), DateTimeKind.Utc)
                : null;

            // Se incluyen también los registros con soft-delete (IgnoreQueryFilters) para que
            // el móvil pueda reflejar borrados hechos desde la web u otro dispositivo.
            var todasLasFincasIds = await _context.Fincas
                .IgnoreQueryFilters()
                .Where(f => f.UsuarioAppId == usuarioId)
                .Select(f => f.Id)
                .ToListAsync();

            var fincasQuery = _context.Fincas
                .IgnoreQueryFilters()
                .Where(f => f.UsuarioAppId == usuarioId);
            if (sinceUtc.HasValue)
            {
                fincasQuery = fincasQuery.Where(f =>
                    f.CreatedAt >= sinceUtc.Value || (f.UpdatedAt != null && f.UpdatedAt >= sinceUtc.Value));
            }
            var fincas = await fincasQuery.AsNoTracking().ToListAsync();

            var todosLosAnimalesIds = await _context.Animales
                .IgnoreQueryFilters()
                .Where(a => todasLasFincasIds.Contains(a.FincaId))
                .Select(a => a.Id)
                .ToListAsync();

            var animalesQuery = _context.Animales
                .IgnoreQueryFilters()
                .Where(a => todasLasFincasIds.Contains(a.FincaId));
            if (sinceUtc.HasValue)
            {
                animalesQuery = animalesQuery.Where(a =>
                    a.CreatedAt >= sinceUtc.Value || (a.UpdatedAt != null && a.UpdatedAt >= sinceUtc.Value));
            }
            var animales = await animalesQuery.AsNoTracking().ToListAsync();

            var desde = API.Services.ZootecniaHelper.HoyNicaragua().AddDays(-60);
            var prodQuery = _context.ProduccionLeche
                .IgnoreQueryFilters()
                .Where(p => todosLosAnimalesIds.Contains(p.AnimalId) && p.Fecha >= desde);
            if (sinceUtc.HasValue)
            {
                prodQuery = prodQuery.Where(p =>
                    p.CreatedAt >= sinceUtc.Value || (p.UpdatedAt != null && p.UpdatedAt >= sinceUtc.Value));
            }
            var produccion = await prodQuery.AsNoTracking().ToListAsync();

            var reproQuery = _context.RegistrosReproductivos
                .IgnoreQueryFilters()
                .Where(r => todosLosAnimalesIds.Contains(r.AnimalId));
            if (sinceUtc.HasValue)
            {
                reproQuery = reproQuery.Where(r =>
                    r.CreatedAt >= sinceUtc.Value || (r.UpdatedAt != null && r.UpdatedAt >= sinceUtc.Value));
            }
            var reproduccion = await reproQuery.AsNoTracking().ToListAsync();

            var pesajesQuery = _context.Pesajes
                .IgnoreQueryFilters()
                .Where(p => todosLosAnimalesIds.Contains(p.AnimalId));
            if (sinceUtc.HasValue)
            {
                pesajesQuery = pesajesQuery.Where(p =>
                    p.CreatedAt >= sinceUtc.Value || (p.UpdatedAt != null && p.UpdatedAt >= sinceUtc.Value));
            }
            var pesajes = await pesajesQuery.AsNoTracking().ToListAsync();

            var saludQuery = _context.RegistrosSalud
                .IgnoreQueryFilters()
                .Include(rs => rs.SintomasPresentados)
                .Include(rs => rs.Tratamientos)
                .AsSplitQuery()
                .Where(rs => todosLosAnimalesIds.Contains(rs.AnimalId));
            if (sinceUtc.HasValue)
            {
                saludQuery = saludQuery.Where(rs =>
                    rs.CreatedAt >= sinceUtc.Value || (rs.UpdatedAt != null && rs.UpdatedAt >= sinceUtc.Value));
            }
            var salud = await saludQuery.AsNoTracking().ToListAsync();

            var response = new UserDataPullResponse
            {
                Fincas = fincas.Select(f => new FincaPullDto
                {
                    Id = f.Id,
                    Nombre = f.Nombre,
                    MunicipioId = f.MunicipioId,
                    Comarca = f.Comarca,
                    Latitud = f.Latitud,
                    Longitud = f.Longitud,
                    CreatedAt = f.CreatedAt,
                    IsDeleted = f.IsDeleted
                }).ToList(),

                Animales = animales.Select(a => new AnimalPullDto
                {
                    Id = a.Id,
                    FincaId = a.FincaId,
                    RazaId = a.RazaId,
                    Identificacion = a.Identificacion,
                    Sexo = (int)a.Sexo,
                    FechaNacimiento = a.FechaNacimiento,
                    Estado = (int)a.Estado,
                    MadreId = a.MadreId,
                    PadreId = a.PadreId,
                    MotivoBaja = a.MotivoBaja,
                    FechaBaja = a.FechaBaja,
                    CreatedAt = a.CreatedAt,
                    IsDeleted = a.IsDeleted
                }).ToList(),

                Produccion = produccion.Select(p => new ProduccionLechePullDto
                {
                    Id = p.Id,
                    AnimalId = p.AnimalId,
                    Fecha = p.Fecha,
                    Jornada = (int)p.Jornada,
                    VolumenLitros = p.VolumenLitros,
                    IsDeleted = p.IsDeleted
                }).ToList(),

                Reproduccion = reproduccion.Select(r => new RegistroReproductivoPullDto
                {
                    Id = r.Id,
                    AnimalId = r.AnimalId,
                    TipoEvento = r.TipoEvento,
                    FechaEvento = r.FechaEvento,
                    ToroId = r.ToroId,
                    Observaciones = r.Observaciones,
                    IsDeleted = r.IsDeleted
                }).ToList(),

                Pesajes = pesajes.Select(p => new PesajePullDto
                {
                    Id = p.Id,
                    AnimalId = p.AnimalId,
                    FechaPesaje = p.FechaPesaje,
                    PesoKg = p.PesoKg,
                    MetodoPesaje = p.MetodoPesaje,
                    Observaciones = p.Observaciones,
                    CreatedAt = p.CreatedAt,
                    IsDeleted = p.IsDeleted
                }).ToList(),

                Salud = salud.Select(s => new RegistroSaludPullDto
                {
                    Id = s.Id,
                    AnimalId = s.AnimalId,
                    EnfermedadId = s.EnfermedadId,
                    FechaDeteccion = s.FechaDeteccion,
                    Observaciones = s.Observaciones,
                    IsDeleted = s.IsDeleted,
                    SintomasIds = s.SintomasPresentados.Select(sp => sp.SintomaId).ToList(),
                    Tratamientos = s.Tratamientos.Select(t => new TratamientoPullDto
                    {
                        Id = t.Id,
                        MedicamentoId = t.MedicamentoId,
                        DosisAplicada = t.DosisAplicada
                    }).ToList()
                }).ToList()
            };

            return Ok(response);
        }

        /// <summary>
        /// Sincronización Push con soporte de Idempotencia y Soft-Deletes.
        /// </summary>
        [HttpPost("push")]
        public async Task<IActionResult> Push([FromBody] SyncPushRequest request)
        {
            var usuarioIdStr = User.FindFirstValue(ClaimTypes.NameIdentifier)
                               ?? User.FindFirstValue("sub");

            if (string.IsNullOrEmpty(usuarioIdStr) || !Guid.TryParse(usuarioIdStr, out var usuarioIdJwt))
                return Unauthorized(new { error = "Token inválido o sin usuario identificado." });

            var fincasIds = request.FincasNuevas.Select(f => f.Id).ToList();
            if (fincasIds.Any())
            {
                var fincasAjenas = await _context.Fincas
                    .IgnoreQueryFilters()
                    .Where(f => fincasIds.Contains(f.Id) && f.UsuarioAppId != usuarioIdJwt)
                    .AnyAsync();

                if (fincasAjenas)
                    return Conflict(new { error = "Conflicto de propiedad: uno o más IDs de finca pertenecen a otro usuario." });
            }

            // ── SEGURIDAD MULTITENANT & CONTROL DE ACCESO A OBJETOS (IDOR PREVENTION) ──
            // 1. Validar fincas autorizadas para este usuario (existentes + entrantes en el payload)
            var userExistingFincasIds = await _context.Fincas
                .IgnoreQueryFilters()
                .Where(f => f.UsuarioAppId == usuarioIdJwt)
                .Select(f => f.Id)
                .ToListAsync();
            var allowedFincaIds = new HashSet<Guid>(userExistingFincasIds.Concat(fincasIds));

            // Validar que ningún animal apunte a una finca ajena
            if (request.AnimalesNuevos.Any(a => !allowedFincaIds.Contains(a.FincaId)))
            {
                return Conflict(new { error = "Violación de seguridad: Uno o más animales hacen referencia a una finca ajena." });
            }

            // 2. Determinar animales autorizados para este usuario
            var userExistingAnimalIds = await _context.Animales
                .IgnoreQueryFilters()
                .Where(a => allowedFincaIds.Contains(a.FincaId))
                .Select(a => a.Id)
                .ToListAsync();
            var incomingAnimalIds = request.AnimalesNuevos.Select(a => a.Id).ToList();
            var allowedAnimalIds = new HashSet<Guid>(userExistingAnimalIds.Concat(incomingAnimalIds));

            // Validar que registros operativos secundarios no apunten a animales ajenos
            if (request.ProduccionLecheNuevos.Any(p => !allowedAnimalIds.Contains(p.AnimalId)) ||
                request.RegistrosSaludNuevos.Any(s => !allowedAnimalIds.Contains(s.AnimalId)) ||
                request.RegistrosReproductivosNuevos.Any(r => !allowedAnimalIds.Contains(r.AnimalId)) ||
                request.PesajesNuevos.Any(ps => !allowedAnimalIds.Contains(ps.AnimalId)))
            {
                return Conflict(new { error = "Violación de seguridad: Registros operativos vinculados a ganado no autorizado." });
            }

            // 3. Validaciones básicas de integridad zootécnica, rangos GPS/enums y fechas (hora Nicaragua UTC-6 + tolerancia huso +1d)
            var hoyLocal = ZootecniaHelper.HoyNicaragua();
            var limiteFechaUtc = hoyLocal.AddDays(1);

            if (request.FincasNuevas.Any(f => double.IsNaN(f.Lat) || double.IsInfinity(f.Lat) || f.Lat < -90.0 || f.Lat > 90.0 ||
                                              double.IsNaN(f.Lng) || double.IsInfinity(f.Lng) || f.Lng < -180.0 || f.Lng > 180.0))
            {
                return BadRequest(new { error = "Coordenadas GPS de finca fuera de rango válido (Lat [-90, 90], Lng [-180, 180])." });
            }

            if (request.AnimalesNuevos.Any(a => !Enum.IsDefined(typeof(SexoAnimal), a.Sexo) || !Enum.IsDefined(typeof(EstadoSalud), a.Estado)))
                return BadRequest(new { error = "Sexo o estado de salud inválido en uno o más semovientes." });

            if (request.ProduccionLecheNuevos.Any(p => !Enum.IsDefined(typeof(JornadaOrdeno), p.Jornada)))
                return BadRequest(new { error = "Jornada de ordeño inválida (debe ser AM o PM)." });

            if (request.ProduccionLecheNuevos.Any(p => !p.IsDeleted && p.VolumenLitros <= 0m))
                return BadRequest(new { error = "El volumen de leche de cada registro activo debe ser mayor que 0." });

            if (request.PesajesNuevos.Any(ps => !ps.IsDeleted && ps.PesoKg <= 0m))
                return BadRequest(new { error = "El peso corporal de cada pesaje activo debe ser mayor que 0." });

            if (request.ProduccionLecheNuevos.Any(p => p.Fecha.Date > limiteFechaUtc) ||
                request.PesajesNuevos.Any(ps => ps.FechaPesaje.Date > limiteFechaUtc) ||
                request.RegistrosSaludNuevos.Any(rs => rs.FechaDeteccion.Date > limiteFechaUtc) ||
                request.RegistrosReproductivosNuevos.Any(rr => rr.FechaEvento.Date > limiteFechaUtc))
            {
                return BadRequest(new { error = "No se permiten registros operativos con fecha futura." });
            }

            if (request.RegistrosReproductivosNuevos.Any(rr => !rr.IsDeleted))
            {
                var reproAnimalIds = request.RegistrosReproductivosNuevos
                    .Where(rr => !rr.IsDeleted)
                    .Select(rr => rr.AnimalId)
                    .Distinct()
                    .ToList();

                var sexoExistente = await _context.Animales
                    .IgnoreQueryFilters()
                    .Where(a => reproAnimalIds.Contains(a.Id))
                    .Select(a => new { a.Id, a.Sexo })
                    .ToDictionaryAsync(a => a.Id, a => a.Sexo);

                foreach (var aDto in request.AnimalesNuevos)
                    sexoExistente[aDto.Id] = aDto.Sexo;

                if (reproAnimalIds.Any(id => sexoExistente.TryGetValue(id, out var sx) && sx == SexoAnimal.Macho))
                {
                    return BadRequest(new { error = "Solo se permiten eventos reproductivos en semovientes hembras." });
                }
            }

            using var transaction = await _context.Database.BeginTransactionAsync();
            try
            {
                // Catálogos válidos para sanear referencias en caso de catálogos offline base
                var validMunicipioIds = await _context.Municipios.AsNoTracking().Select(m => m.Id).ToHashSetAsync();
                var defaultMunicipioId = validMunicipioIds.FirstOrDefault();
                var validRazaIds = await _context.Razas.AsNoTracking().Select(r => r.Id).ToHashSetAsync();
                var defaultRazaId = validRazaIds.FirstOrDefault();
                var validEnfermedadIds = await _context.Enfermedades.AsNoTracking().Select(e => e.Id).ToHashSetAsync();
                var defaultEnfermedadId = validEnfermedadIds.FirstOrDefault();
                var validSintomaIds = await _context.Sintomas.AsNoTracking().Select(s => s.Id).ToHashSetAsync();
                var validMedicamentoIds = await _context.Medicamentos.AsNoTracking().Select(m => m.Id).ToHashSetAsync();

                // 1. FINCAS
                var existingFincas = await _context.Fincas.IgnoreQueryFilters().Where(f => fincasIds.Contains(f.Id)).ToDictionaryAsync(f => f.Id);

                foreach (var fDto in request.FincasNuevas)
                {
                    var safeMunicipioId = validMunicipioIds.Contains(fDto.MunicipioId) ? fDto.MunicipioId : defaultMunicipioId;
                    if (!existingFincas.TryGetValue(fDto.Id, out var existing))
                    {
                        _context.Fincas.Add(new Finca
                        {
                            Id = fDto.Id,
                            UsuarioAppId = usuarioIdJwt,
                            MunicipioId = safeMunicipioId,
                            Nombre = fDto.Nombre,
                            Comarca = fDto.Comarca,
                            Latitud = fDto.Lat,
                            Longitud = fDto.Lng,
                            IsDeleted = fDto.IsDeleted
                        });
                        
                        _context.AuditoriaLogs.Add(new AuditoriaSync {
                            UsuarioAppId = usuarioIdJwt,
                            FincaId = fDto.Id,
                            TipoEntidad = "Finca",
                            Accion = fDto.IsDeleted ? "SoftDelete" : "Insert",
                            Latitud = fDto.Lat,
                            Longitud = fDto.Lng
                        });
                    }
                    else
                    {
                        existing.MunicipioId = safeMunicipioId;
                        existing.Nombre = fDto.Nombre;
                        existing.Comarca = fDto.Comarca;
                        existing.Latitud = fDto.Lat;
                        existing.Longitud = fDto.Lng;
                        existing.IsDeleted = fDto.IsDeleted;
                        
                        _context.AuditoriaLogs.Add(new AuditoriaSync {
                            UsuarioAppId = usuarioIdJwt,
                            FincaId = existing.Id,
                            TipoEntidad = "Finca",
                            Accion = fDto.IsDeleted ? "SoftDelete" : "Update",
                            Latitud = fDto.Lat,
                            Longitud = fDto.Lng
                        });
                    }
                }

                // 2. ANIMALES (incluye validación previa contra índice único parcial activo (finca_id, identificacion))
                var animalesIds = request.AnimalesNuevos.Select(a => a.Id).ToList();
                var existingAnimales = await _context.Animales
                    .IgnoreQueryFilters()
                    .Include(a => a.Finca)
                    .Where(a => animalesIds.Contains(a.Id))
                    .ToDictionaryAsync(a => a.Id);

                var activeTagsByFinca = await _context.Animales
                    .Where(a => allowedFincaIds.Contains(a.FincaId) && !a.IsDeleted)
                    .Select(a => new { a.Id, a.FincaId, a.Identificacion })
                    .AsNoTracking()
                    .ToListAsync();
                var activeTagOwner = activeTagsByFinca
                    .GroupBy(x => (x.FincaId, Tag: x.Identificacion.Trim().ToUpperInvariant()))
                    .ToDictionary(g => g.Key, g => g.First().Id);

                foreach (var aDto in request.AnimalesNuevos)
                {
                    if (!aDto.IsDeleted && !string.IsNullOrWhiteSpace(aDto.Identificacion))
                    {
                        var key = (aDto.FincaId, aDto.Identificacion.Trim().ToUpperInvariant());
                        if (activeTagOwner.TryGetValue(key, out var existingTagAnimalId) && existingTagAnimalId != aDto.Id)
                        {
                            await transaction.RollbackAsync();
                            return Conflict(new { error = $"Ya existe otro semoviente activo con el arete '{aDto.Identificacion.Trim()}' en esa finca." });
                        }
                        activeTagOwner[key] = aDto.Id;
                    }

                    var safeRazaId = validRazaIds.Contains(aDto.RazaId) ? aDto.RazaId : defaultRazaId;
                    Guid? safeMadreId = aDto.MadreId.HasValue && allowedAnimalIds.Contains(aDto.MadreId.Value) && aDto.MadreId.Value != aDto.Id
                        ? aDto.MadreId.Value
                        : null;
                    Guid? safePadreId = aDto.PadreId.HasValue && allowedAnimalIds.Contains(aDto.PadreId.Value) && aDto.PadreId.Value != aDto.Id
                        ? aDto.PadreId.Value
                        : null;

                    if (!existingAnimales.TryGetValue(aDto.Id, out var existing))
                    {
                        _context.Animales.Add(new Animal
                        {
                            Id = aDto.Id,
                            FincaId = aDto.FincaId,
                            RazaId = safeRazaId,
                            Identificacion = aDto.Identificacion,
                            Sexo = aDto.Sexo,
                            FechaNacimiento = aDto.FechaNacimiento,
                            Estado = aDto.Estado,
                            MadreId = safeMadreId,
                            PadreId = safePadreId,
                            MotivoBaja = aDto.MotivoBaja,
                            FechaBaja = aDto.FechaBaja,
                            IsDeleted = aDto.IsDeleted
                        });
                    }
                    else
                    {
                        if (existing.Finca == null || existing.Finca.UsuarioAppId != usuarioIdJwt)
                        {
                            await transaction.RollbackAsync();
                            return Conflict(new { error = "Violación de seguridad: Intento no autorizado de modificar ganado ajeno." });
                        }
                        if (allowedFincaIds.Contains(aDto.FincaId))
                        {
                            existing.FincaId = aDto.FincaId;
                        }
                        existing.RazaId = safeRazaId;
                        existing.Identificacion = aDto.Identificacion;
                        existing.Sexo = aDto.Sexo;
                        existing.FechaNacimiento = aDto.FechaNacimiento;
                        existing.Estado = aDto.Estado;
                        existing.MadreId = safeMadreId;
                        existing.PadreId = safePadreId;
                        existing.MotivoBaja = aDto.MotivoBaja;
                        existing.FechaBaja = aDto.FechaBaja;
                        existing.IsDeleted = aDto.IsDeleted;
                    }
                }

                // 3. PRODUCCION LECHE
                var produccionIds = request.ProduccionLecheNuevos.Select(p => p.Id).ToList();
                var existingProduccion = await _context.ProduccionLeche.IgnoreQueryFilters().Where(p => produccionIds.Contains(p.Id)).ToDictionaryAsync(p => p.Id);

                foreach (var pDto in request.ProduccionLecheNuevos)
                {
                    if (!existingProduccion.TryGetValue(pDto.Id, out var existing))
                    {
                        _context.ProduccionLeche.Add(new ProduccionLeche
                        {
                            Id = pDto.Id,
                            AnimalId = pDto.AnimalId,
                            Fecha = pDto.Fecha,
                            Jornada = pDto.Jornada,
                            VolumenLitros = pDto.VolumenLitros,
                            IsDeleted = pDto.IsDeleted
                        });
                    }
                    else
                    {
                        if (!allowedAnimalIds.Contains(existing.AnimalId))
                        {
                            await transaction.RollbackAsync();
                            return Conflict(new { error = "Violación de seguridad: Intento no autorizado de modificar producción de ganado ajeno." });
                        }
                        existing.Fecha = pDto.Fecha;
                        existing.Jornada = pDto.Jornada;
                        existing.VolumenLitros = pDto.VolumenLitros;
                        existing.IsDeleted = pDto.IsDeleted;
                    }
                }

                // 4. REGISTROS SALUD
                var rsIds = request.RegistrosSaludNuevos.Select(rs => rs.Id).ToList();
                var incomingTratIds = request.RegistrosSaludNuevos
                    .SelectMany(rs => rs.TratamientosNuevos)
                    .Select(t => t.Id)
                    .Distinct()
                    .ToList();

                if (incomingTratIds.Count > 0)
                {
                    var tratAjenos = await _context.Tratamientos
                        .IgnoreQueryFilters()
                        .Where(t => incomingTratIds.Contains(t.Id) && t.RegistroSalud != null && !allowedAnimalIds.Contains(t.RegistroSalud.AnimalId))
                        .AnyAsync();

                    if (tratAjenos)
                    {
                        await transaction.RollbackAsync();
                        return Conflict(new { error = "Violación de seguridad: Intento no autorizado de sobrescribir tratamiento ajeno." });
                    }
                }

                var existingRS = await _context.RegistrosSalud
                    .IgnoreQueryFilters()
                    .Include(rs => rs.SintomasPresentados)
                    .Include(rs => rs.Tratamientos)
                    .AsSplitQuery()
                    .Where(rs => rsIds.Contains(rs.Id))
                    .ToDictionaryAsync(rs => rs.Id);

                foreach (var rsDto in request.RegistrosSaludNuevos)
                {
                    var hasValidEnfermedad = validEnfermedadIds.Contains(rsDto.EnfermedadId);
                    if (!hasValidEnfermedad && defaultEnfermedadId == Guid.Empty)
                    {
                        continue;
                    }
                    var safeEnfermedadId = hasValidEnfermedad ? rsDto.EnfermedadId : defaultEnfermedadId;
                    var safeSintomaIds = rsDto.SintomasIdsMarcados
                        .Where(sId => validSintomaIds.Contains(sId))
                        .Distinct()
                        .ToList();
                    var safeTratamientos = rsDto.TratamientosNuevos
                        .Where(t => validMedicamentoIds.Contains(t.MedicamentoId))
                        .ToList();

                    if (!existingRS.TryGetValue(rsDto.Id, out var existing))
                    {
                        var nuevoRegistro = new RegistroSalud
                        {
                            Id = rsDto.Id,
                            AnimalId = rsDto.AnimalId,
                            EnfermedadId = safeEnfermedadId,
                            FechaDeteccion = rsDto.FechaDeteccion,
                            Observaciones = rsDto.Observaciones,
                            IsDeleted = rsDto.IsDeleted
                        };
                        _context.RegistrosSalud.Add(nuevoRegistro);

                        foreach (var sintomaId in safeSintomaIds)
                        {
                            _context.RegistroSaludSintomas.Add(new RegistroSaludSintoma
                            {
                                RegistroSaludId = rsDto.Id,
                                SintomaId = sintomaId
                            });
                        }

                        foreach (var tDto in safeTratamientos)
                        {
                            _context.Tratamientos.Add(new Tratamiento
                            {
                                Id = tDto.Id,
                                RegistroSaludId = rsDto.Id,
                                MedicamentoId = tDto.MedicamentoId,
                                DosisAplicada = Math.Clamp(tDto.Dosis, 0m, 1000m)
                            });
                        }
                    }
                    else
                    {
                        if (!allowedAnimalIds.Contains(existing.AnimalId))
                        {
                            await transaction.RollbackAsync();
                            return Conflict(new { error = "Violación de seguridad: Intento no autorizado de modificar registro sanitario de ganado ajeno." });
                        }
                        existing.EnfermedadId = safeEnfermedadId;
                        existing.FechaDeteccion = rsDto.FechaDeteccion;
                        existing.Observaciones = rsDto.Observaciones;
                        existing.IsDeleted = rsDto.IsDeleted;

                        // Diff real de síntomas (evita colisión del ChangeTracker con RemoveRange + Add de la misma PK)
                        var targetSintomaIds = safeSintomaIds.ToHashSet();
                        var sintomasAEliminar = existing.SintomasPresentados
                            .Where(s => !targetSintomaIds.Contains(s.SintomaId))
                            .ToList();
                        if (sintomasAEliminar.Count > 0)
                            _context.RegistroSaludSintomas.RemoveRange(sintomasAEliminar);

                        var existingSintomaIds = existing.SintomasPresentados.Select(s => s.SintomaId).ToHashSet();
                        foreach (var sintomaId in targetSintomaIds)
                        {
                            if (!existingSintomaIds.Contains(sintomaId))
                            {
                                _context.RegistroSaludSintomas.Add(new RegistroSaludSintoma
                                {
                                    RegistroSaludId = existing.Id,
                                    SintomaId = sintomaId
                                });
                            }
                        }

                        // Diff real de tratamientos por PK (actualiza existentes, elimina ausentes, inserta nuevos)
                        var existingTratsById = existing.Tratamientos.ToDictionary(t => t.Id);
                        var targetTratIds = safeTratamientos.Select(t => t.Id).ToHashSet();
                        var tratsAEliminar = existing.Tratamientos
                            .Where(t => !targetTratIds.Contains(t.Id))
                            .ToList();
                        if (tratsAEliminar.Count > 0)
                            _context.Tratamientos.RemoveRange(tratsAEliminar);

                        foreach (var tDto in safeTratamientos)
                        {
                            var dosisSegura = tDto.Dosis < 0m ? 0m : (tDto.Dosis > 1000m ? 1000m : tDto.Dosis);
                            if (existingTratsById.TryGetValue(tDto.Id, out var existingTrat))
                            {
                                existingTrat.MedicamentoId = tDto.MedicamentoId;
                                existingTrat.DosisAplicada = dosisSegura;
                            }
                            else
                            {
                                _context.Tratamientos.Add(new Tratamiento
                                {
                                    Id = tDto.Id,
                                    RegistroSaludId = existing.Id,
                                    MedicamentoId = tDto.MedicamentoId,
                                    DosisAplicada = dosisSegura
                                });
                            }
                        }
                    }
                }

                // 5. REGISTROS REPRODUCTIVOS
                var rrIds = request.RegistrosReproductivosNuevos.Select(r => r.Id).ToList();
                var existingRR = await _context.RegistrosReproductivos.IgnoreQueryFilters().Where(r => rrIds.Contains(r.Id)).ToDictionaryAsync(r => r.Id);

                foreach (var rrDto in request.RegistrosReproductivosNuevos)
                {
                    Guid? safeToroId = rrDto.ToroId.HasValue && allowedAnimalIds.Contains(rrDto.ToroId.Value)
                        ? rrDto.ToroId.Value
                        : null;

                    if (!existingRR.TryGetValue(rrDto.Id, out var existing))
                    {
                        _context.RegistrosReproductivos.Add(new RegistroReproductivo
                        {
                            Id = rrDto.Id,
                            AnimalId = rrDto.AnimalId,
                            TipoEvento = rrDto.TipoEvento,
                            FechaEvento = rrDto.FechaEvento,
                            ToroId = safeToroId,
                            Observaciones = rrDto.Observaciones,
                            IsDeleted = rrDto.IsDeleted
                        });
                    }
                    else
                    {
                        if (!allowedAnimalIds.Contains(existing.AnimalId))
                        {
                            await transaction.RollbackAsync();
                            return Conflict(new { error = "Violación de seguridad: Intento no autorizado de modificar registro reproductivo de ganado ajeno." });
                        }
                        existing.TipoEvento = rrDto.TipoEvento;
                        existing.FechaEvento = rrDto.FechaEvento;
                        existing.ToroId = safeToroId;
                        existing.Observaciones = rrDto.Observaciones;
                        existing.IsDeleted = rrDto.IsDeleted;
                    }
                }

                // 6. PESAJES
                var pesajesIds = request.PesajesNuevos.Select(p => p.Id).ToList();
                var existingPesajes = await _context.Pesajes.IgnoreQueryFilters().Where(p => pesajesIds.Contains(p.Id)).ToDictionaryAsync(p => p.Id);

                foreach (var pDto in request.PesajesNuevos)
                {
                    if (!existingPesajes.TryGetValue(pDto.Id, out var existing))
                    {
                        _context.Pesajes.Add(new Pesaje
                        {
                            Id = pDto.Id,
                            AnimalId = pDto.AnimalId,
                            FechaPesaje = pDto.FechaPesaje,
                            PesoKg = pDto.PesoKg,
                            MetodoPesaje = pDto.MetodoPesaje,
                            Observaciones = pDto.Observaciones,
                            CreatedAt = DateTime.UtcNow,
                            IsDeleted = pDto.IsDeleted
                        });
                    }
                    else
                    {
                        if (!allowedAnimalIds.Contains(existing.AnimalId))
                        {
                            await transaction.RollbackAsync();
                            return Conflict(new { error = "Violación de seguridad: Intento no autorizado de modificar pesaje de ganado ajeno." });
                        }
                        existing.FechaPesaje = pDto.FechaPesaje;
                        existing.PesoKg = pDto.PesoKg;
                        existing.MetodoPesaje = pDto.MetodoPesaje;
                        existing.Observaciones = pDto.Observaciones;
                        existing.IsDeleted = pDto.IsDeleted;
                    }
                }

                var huboOperativos = request.AnimalesNuevos.Count > 0 ||
                                     request.ProduccionLecheNuevos.Count > 0 ||
                                     request.RegistrosSaludNuevos.Count > 0 ||
                                     request.RegistrosReproductivosNuevos.Count > 0 ||
                                     request.PesajesNuevos.Count > 0;

                if (huboOperativos && request.FincasNuevas.Count == 0)
                {
                    Guid? fincaAuditoriaId = userExistingFincasIds.Count > 0 ? userExistingFincasIds[0] : null;
                    _context.AuditoriaLogs.Add(new AuditoriaSync
                    {
                        UsuarioAppId = usuarioIdJwt,
                        FincaId = fincaAuditoriaId,
                        TipoEntidad = "SincronizacionOperativa",
                        Accion = "PushBatch"
                    });
                }

                await _context.SaveChangesAsync();
                await transaction.CommitAsync();
                
                return Ok(new { message = "Sincronización exitosa." });
            }
            catch (Exception ex)
            {
                await transaction.RollbackAsync();
                var errorMsg = ex.InnerException != null ? ex.InnerException.Message : ex.Message;
                _logger.LogError(ex, "Fallo en sincronización. Detalle: {Error}", errorMsg);
                return StatusCode(500, new
                {
                    error = "Fallo en sincronización",
                    // El detalle técnico solo se expone en desarrollo para no filtrar mensajes de la BD.
                    detail = _env.IsDevelopment() ? errorMsg : null
                });
            }
        }

        // =========================================================================
        // RESPALDO Y RECUPERACIÓN ANTE DESASTRES (BACKUP & RESTORE)
        // =========================================================================

        /// <summary>
        /// Exporta un respaldo completo del usuario autenticado en formato JSON.
        /// </summary>
        [HttpGet("backup-export")]
        public async Task<ActionResult<BackupExportResponse>> BackupExport()
        {
            var usuarioIdStr = User.FindFirstValue(ClaimTypes.NameIdentifier)
                               ?? User.FindFirstValue("sub");

            if (string.IsNullOrEmpty(usuarioIdStr) || !Guid.TryParse(usuarioIdStr, out var usuarioId))
                return Unauthorized(new { error = "Token inválido o sin usuario identificado." });

            var fincas = await _context.Fincas
                .Where(f => f.UsuarioAppId == usuarioId)
                .AsNoTracking()
                .ToListAsync();

            var fincaIds = fincas.Select(f => f.Id).ToList();

            var animales = await _context.Animales
                .Where(a => fincaIds.Contains(a.FincaId))
                .AsNoTracking()
                .ToListAsync();

            var animalIds = animales.Select(a => a.Id).ToList();

            var produccion = await _context.ProduccionLeche
                .Where(p => animalIds.Contains(p.AnimalId))
                .AsNoTracking()
                .ToListAsync();

            var reproduccion = await _context.RegistrosReproductivos
                .Where(r => animalIds.Contains(r.AnimalId))
                .AsNoTracking()
                .ToListAsync();

            var pesajes = await _context.Pesajes
                .Where(p => animalIds.Contains(p.AnimalId))
                .AsNoTracking()
                .ToListAsync();

            var salud = await _context.RegistrosSalud
                .Include(rs => rs.SintomasPresentados)
                .Include(rs => rs.Tratamientos)
                .AsSplitQuery()
                .Where(rs => animalIds.Contains(rs.AnimalId))
                .AsNoTracking()
                .ToListAsync();

            var data = new UserDataPullResponse
            {
                Fincas = fincas.Select(f => new FincaPullDto
                {
                    Id = f.Id,
                    Nombre = f.Nombre,
                    MunicipioId = f.MunicipioId,
                    Comarca = f.Comarca,
                    Latitud = f.Latitud,
                    Longitud = f.Longitud,
                    CreatedAt = f.CreatedAt,
                    IsDeleted = f.IsDeleted
                }).ToList(),

                Animales = animales.Select(a => new AnimalPullDto
                {
                    Id = a.Id,
                    FincaId = a.FincaId,
                    RazaId = a.RazaId,
                    Identificacion = a.Identificacion,
                    Sexo = (int)a.Sexo,
                    FechaNacimiento = a.FechaNacimiento,
                    Estado = (int)a.Estado,
                    MadreId = a.MadreId,
                    PadreId = a.PadreId,
                    MotivoBaja = a.MotivoBaja,
                    FechaBaja = a.FechaBaja,
                    CreatedAt = a.CreatedAt,
                    IsDeleted = a.IsDeleted
                }).ToList(),

                Produccion = produccion.Select(p => new ProduccionLechePullDto
                {
                    Id = p.Id,
                    AnimalId = p.AnimalId,
                    Fecha = p.Fecha,
                    Jornada = (int)p.Jornada,
                    VolumenLitros = p.VolumenLitros,
                    IsDeleted = p.IsDeleted
                }).ToList(),

                Reproduccion = reproduccion.Select(r => new RegistroReproductivoPullDto
                {
                    Id = r.Id,
                    AnimalId = r.AnimalId,
                    TipoEvento = r.TipoEvento,
                    FechaEvento = r.FechaEvento,
                    ToroId = r.ToroId,
                    Observaciones = r.Observaciones,
                    IsDeleted = r.IsDeleted
                }).ToList(),

                Pesajes = pesajes.Select(p => new PesajePullDto
                {
                    Id = p.Id,
                    AnimalId = p.AnimalId,
                    FechaPesaje = p.FechaPesaje,
                    PesoKg = p.PesoKg,
                    MetodoPesaje = p.MetodoPesaje,
                    Observaciones = p.Observaciones,
                    CreatedAt = p.CreatedAt,
                    IsDeleted = p.IsDeleted
                }).ToList(),

                Salud = salud.Select(s => new RegistroSaludPullDto
                {
                    Id = s.Id,
                    AnimalId = s.AnimalId,
                    EnfermedadId = s.EnfermedadId,
                    FechaDeteccion = s.FechaDeteccion,
                    Observaciones = s.Observaciones,
                    IsDeleted = s.IsDeleted,
                    SintomasIds = s.SintomasPresentados.Select(sp => sp.SintomaId).ToList(),
                    Tratamientos = s.Tratamientos.Select(t => new TratamientoPullDto
                    {
                        Id = t.Id,
                        MedicamentoId = t.MedicamentoId,
                        DosisAplicada = t.DosisAplicada
                    }).ToList()
                }).ToList()
            };

            var response = new BackupExportResponse
            {
                Metadata = new BackupMetadataDto
                {
                    VersionSistema = "AgroStats 2.0 (Neon PostgreSQL Cloud)",
                    FechaExportacionUtc = DateTime.UtcNow,
                    UsuarioId = usuarioId,
                    TotalFincas = fincas.Count,
                    TotalAnimales = animales.Count,
                    TotalRegistrosProduccion = produccion.Count,
                    TotalRegistrosSalud = salud.Count,
                    TotalRegistrosReproductivos = reproduccion.Count,
                    TotalPesajes = pesajes.Count
                },
                Data = data
            };

            return Ok(response);
        }

        /// <summary>
        /// Restaura un respaldo completo para el usuario autenticado.
        /// </summary>
        [HttpPost("backup-restore")]
        public async Task<IActionResult> BackupRestore([FromBody] BackupRestoreRequest request)
        {
            var usuarioIdStr = User.FindFirstValue(ClaimTypes.NameIdentifier)
                               ?? User.FindFirstValue("sub");

            if (string.IsNullOrEmpty(usuarioIdStr) || !Guid.TryParse(usuarioIdStr, out var usuarioIdJwt))
                return Unauthorized(new { error = "Token inválido o sin usuario identificado." });

            if (request.Data == null)
                return BadRequest(new { error = "El payload no contiene datos de respaldo válidos." });

            var pushRequest = new SyncPushRequest
            {
                UsuarioId = usuarioIdJwt,
                FincasNuevas = request.Data.Fincas.Select(f => new FincaPushDto
                {
                    Id = f.Id,
                    Nombre = f.Nombre,
                    MunicipioId = f.MunicipioId,
                    Comarca = f.Comarca,
                    Lat = f.Latitud,
                    Lng = f.Longitud,
                    IsDeleted = f.IsDeleted
                }).ToList(),

                AnimalesNuevos = request.Data.Animales.Select(a => new AnimalPushDto
                {
                    Id = a.Id,
                    FincaId = a.FincaId,
                    RazaId = a.RazaId,
                    Identificacion = a.Identificacion,
                    Sexo = (SexoAnimal)a.Sexo,
                    FechaNacimiento = a.FechaNacimiento,
                    Estado = (EstadoSalud)a.Estado,
                    MadreId = a.MadreId,
                    PadreId = a.PadreId,
                    MotivoBaja = a.MotivoBaja,
                    FechaBaja = a.FechaBaja,
                    IsDeleted = a.IsDeleted
                }).ToList(),

                ProduccionLecheNuevos = request.Data.Produccion.Select(p => new ProduccionLechePushDto
                {
                    Id = p.Id,
                    AnimalId = p.AnimalId,
                    Fecha = p.Fecha,
                    Jornada = (JornadaOrdeno)p.Jornada,
                    VolumenLitros = p.VolumenLitros,
                    IsDeleted = p.IsDeleted
                }).ToList(),

                RegistrosReproductivosNuevos = request.Data.Reproduccion.Select(r => new RegistroReproductivoPushDto
                {
                    Id = r.Id,
                    AnimalId = r.AnimalId,
                    TipoEvento = r.TipoEvento,
                    FechaEvento = r.FechaEvento,
                    ToroId = r.ToroId,
                    Observaciones = r.Observaciones,
                    IsDeleted = r.IsDeleted
                }).ToList(),

                PesajesNuevos = request.Data.Pesajes.Select(p => new PesajePushDto
                {
                    Id = p.Id,
                    AnimalId = p.AnimalId,
                    FechaPesaje = p.FechaPesaje,
                    PesoKg = p.PesoKg,
                    MetodoPesaje = p.MetodoPesaje,
                    Observaciones = p.Observaciones,
                    IsDeleted = p.IsDeleted
                }).ToList(),

                RegistrosSaludNuevos = request.Data.Salud.Select(s => new RegistroSaludPushDto
                {
                    Id = s.Id,
                    AnimalId = s.AnimalId,
                    EnfermedadId = s.EnfermedadId,
                    FechaDeteccion = s.FechaDeteccion,
                    Observaciones = s.Observaciones,
                    IsDeleted = s.IsDeleted,
                    SintomasIdsMarcados = s.SintomasIds,
                    TratamientosNuevos = s.Tratamientos.Select(t => new TratamientoPushDto
                    {
                        Id = t.Id,
                        MedicamentoId = t.MedicamentoId,
                        Dosis = t.DosisAplicada
                    }).ToList()
                }).ToList()
            };

            return await Push(pushRequest);
        }
    }
}
