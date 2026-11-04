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
                Sintomas = await _context.Sintomas.AsNoTracking()
                    .Select(s => new SintomaCatalogDto
                    {
                        Id = s.Id,
                        Nombre = s.Nombre,
                        EnfermedadId = _context.EnfermedadSintomas
                            .Where(es => es.SintomaId == s.Id)
                            .Count() == 1
                            ? _context.EnfermedadSintomas
                                .Where(es => es.SintomaId == s.Id)
                                .Select(es => (Guid?)es.EnfermedadId)
                                .FirstOrDefault()
                            : null
                    })
                    .ToListAsync(),
                Medicamentos = await _context.Medicamentos.AsNoTracking()
                    .Select(m => new MedicamentoCatalogDto { Id = m.Id, NombreComercial = m.NombreComercial, PrincipioActivo = m.PrincipioActivo, ViaAdministracion = m.ViaAdministracion, DiasRetiroLeche = m.DiasRetiroLeche })
                    .ToListAsync()
            };

            return Ok(response);
        }

        /// <summary>
        /// Descarga todos los datos operativos del usuario autenticado.
        /// Usado cuando el usuario inicia sesión en un teléfono nuevo o reinstala la app.
        /// </summary>
        [HttpGet("pull-user-data")]
        public async Task<ActionResult<UserDataPullResponse>> PullUserData()
        {
            var usuarioIdStr = User.FindFirstValue(ClaimTypes.NameIdentifier)
                               ?? User.FindFirstValue("sub");

            if (string.IsNullOrEmpty(usuarioIdStr) || !Guid.TryParse(usuarioIdStr, out var usuarioId))
                return Unauthorized(new { error = "Token inválido o sin usuario identificado." });

            // Se incluyen también los registros con soft-delete (IgnoreQueryFilters) para que
            // el móvil pueda reflejar borrados hechos desde la web u otro dispositivo.
            var fincas = await _context.Fincas
                .IgnoreQueryFilters()
                .Where(f => f.UsuarioAppId == usuarioId)
                .AsNoTracking()
                .ToListAsync();

            var fincaIds = fincas.Select(f => f.Id).ToList();

            var animales = await _context.Animales
                .IgnoreQueryFilters()
                .Where(a => fincaIds.Contains(a.FincaId))
                .AsNoTracking()
                .ToListAsync();

            var animalIds = animales.Select(a => a.Id).ToList();

            var desde = DateTime.UtcNow.AddDays(-60);
            var produccion = await _context.ProduccionLeche
                .IgnoreQueryFilters()
                .Where(p => animalIds.Contains(p.AnimalId) && p.Fecha >= desde)
                .AsNoTracking()
                .ToListAsync();

            var reproduccion = await _context.RegistrosReproductivos
                .IgnoreQueryFilters()
                .Where(r => animalIds.Contains(r.AnimalId))
                .AsNoTracking()
                .ToListAsync();

            var pesajes = await _context.Pesajes
                .IgnoreQueryFilters()
                .Where(p => animalIds.Contains(p.AnimalId))
                .AsNoTracking()
                .ToListAsync();

            var salud = await _context.RegistrosSalud
                .IgnoreQueryFilters()
                .Include(rs => rs.SintomasPresentados)
                .Include(rs => rs.Tratamientos)
                .Where(rs => animalIds.Contains(rs.AnimalId))
                .AsNoTracking()
                .ToListAsync();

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

            using var transaction = await _context.Database.BeginTransactionAsync();
            try
            {
                // Catálogos válidos para sanear referencias en caso de catálogos offline base
                var validMunicipioIds = await _context.Municipios.AsNoTracking().Select(m => m.Id).ToHashSetAsync();
                var defaultMunicipioId = validMunicipioIds.FirstOrDefault();
                var validRazaIds = await _context.Razas.AsNoTracking().Select(r => r.Id).ToHashSetAsync();
                var defaultRazaId = validRazaIds.FirstOrDefault();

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

                // 2. ANIMALES
                var animalesIds = request.AnimalesNuevos.Select(a => a.Id).ToList();
                var existingAnimales = await _context.Animales
                    .IgnoreQueryFilters()
                    .Include(a => a.Finca)
                    .Where(a => animalesIds.Contains(a.Id))
                    .ToDictionaryAsync(a => a.Id);

                foreach (var aDto in request.AnimalesNuevos)
                {
                    var safeRazaId = validRazaIds.Contains(aDto.RazaId) ? aDto.RazaId : defaultRazaId;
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
                            IsDeleted = aDto.IsDeleted
                        });
                    }
                    else
                    {
                        if (existing.Finca == null || existing.Finca.UsuarioAppId != usuarioIdJwt)
                        {
                            return Conflict(new { error = "Violación de seguridad: Intento no autorizado de modificar ganado ajeno." });
                        }
                        existing.RazaId = safeRazaId;
                        existing.Identificacion = aDto.Identificacion;
                        existing.Sexo = aDto.Sexo;
                        existing.FechaNacimiento = aDto.FechaNacimiento;
                        existing.Estado = aDto.Estado;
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
                var existingRS = await _context.RegistrosSalud
                    .IgnoreQueryFilters()
                    .Include(rs => rs.SintomasPresentados)
                    .Include(rs => rs.Tratamientos)
                    .Where(rs => rsIds.Contains(rs.Id))
                    .ToDictionaryAsync(rs => rs.Id);

                foreach (var rsDto in request.RegistrosSaludNuevos)
                {
                    if (!existingRS.TryGetValue(rsDto.Id, out var existing))
                    {
                        var nuevoRegistro = new RegistroSalud
                        {
                            Id = rsDto.Id,
                            AnimalId = rsDto.AnimalId,
                            EnfermedadId = rsDto.EnfermedadId,
                            FechaDeteccion = rsDto.FechaDeteccion,
                            Observaciones = rsDto.Observaciones,
                            IsDeleted = rsDto.IsDeleted
                        };
                        _context.RegistrosSalud.Add(nuevoRegistro);

                        foreach (var sintomaId in rsDto.SintomasIdsMarcados)
                        {
                            _context.RegistroSaludSintomas.Add(new RegistroSaludSintoma
                            {
                                RegistroSaludId = rsDto.Id,
                                SintomaId = sintomaId
                            });
                        }

                        foreach (var tDto in rsDto.TratamientosNuevos)
                        {
                            _context.Tratamientos.Add(new Tratamiento
                            {
                                Id = tDto.Id,
                                RegistroSaludId = rsDto.Id,
                                MedicamentoId = tDto.MedicamentoId,
                                DosisAplicada = tDto.Dosis
                            });
                        }
                    }
                    else
                    {
                        if (!allowedAnimalIds.Contains(existing.AnimalId))
                        {
                            return Conflict(new { error = "Violación de seguridad: Intento no autorizado de modificar registro sanitario de ganado ajeno." });
                        }
                        existing.FechaDeteccion = rsDto.FechaDeteccion;
                        existing.Observaciones = rsDto.Observaciones;
                        existing.IsDeleted = rsDto.IsDeleted;

                        _context.RegistroSaludSintomas.RemoveRange(existing.SintomasPresentados);
                        foreach (var sintomaId in rsDto.SintomasIdsMarcados)
                        {
                            _context.RegistroSaludSintomas.Add(new RegistroSaludSintoma
                            {
                                RegistroSaludId = existing.Id,
                                SintomaId = sintomaId
                            });
                        }

                        _context.Tratamientos.RemoveRange(existing.Tratamientos);
                        foreach (var tDto in rsDto.TratamientosNuevos)
                        {
                            _context.Tratamientos.Add(new Tratamiento
                            {
                                Id = tDto.Id,
                                RegistroSaludId = existing.Id,
                                MedicamentoId = tDto.MedicamentoId,
                                DosisAplicada = tDto.Dosis
                            });
                        }
                    }
                }

                // 5. REGISTROS REPRODUCTIVOS
                var rrIds = request.RegistrosReproductivosNuevos.Select(r => r.Id).ToList();
                var existingRR = await _context.RegistrosReproductivos.IgnoreQueryFilters().Where(r => rrIds.Contains(r.Id)).ToDictionaryAsync(r => r.Id);

                foreach (var rrDto in request.RegistrosReproductivosNuevos)
                {
                    if (!existingRR.TryGetValue(rrDto.Id, out var existing))
                    {
                        _context.RegistrosReproductivos.Add(new RegistroReproductivo
                        {
                            Id = rrDto.Id,
                            AnimalId = rrDto.AnimalId,
                            TipoEvento = rrDto.TipoEvento,
                            FechaEvento = rrDto.FechaEvento,
                            ToroId = rrDto.ToroId,
                            Observaciones = rrDto.Observaciones,
                            IsDeleted = rrDto.IsDeleted
                        });
                    }
                    else
                    {
                        if (!allowedAnimalIds.Contains(existing.AnimalId))
                        {
                            return Conflict(new { error = "Violación de seguridad: Intento no autorizado de modificar registro reproductivo de ganado ajeno." });
                        }
                        existing.TipoEvento = rrDto.TipoEvento;
                        existing.FechaEvento = rrDto.FechaEvento;
                        existing.ToroId = rrDto.ToroId;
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
                            return Conflict(new { error = "Violación de seguridad: Intento no autorizado de modificar pesaje de ganado ajeno." });
                        }
                        existing.FechaPesaje = pDto.FechaPesaje;
                        existing.PesoKg = pDto.PesoKg;
                        existing.MetodoPesaje = pDto.MetodoPesaje;
                        existing.Observaciones = pDto.Observaciones;
                        existing.IsDeleted = pDto.IsDeleted;
                    }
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
