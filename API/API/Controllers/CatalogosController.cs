using System;
using System.Linq;
using System.Threading.Tasks;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using API.Data;
using API.Models;
using API.DTOs;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Hosting;
using Microsoft.Extensions.Hosting;

namespace API.Controllers
{
    [ApiController]
    [Route("api/[controller]")]
    [Authorize]
    public class CatalogosController : ControllerBase
    {
        private readonly AgroDbContext _context;
        private readonly IWebHostEnvironment _env;

        public CatalogosController(AgroDbContext context, IWebHostEnvironment env)
        {
            _context = context;
            _env = env;
        }

        [HttpGet("enfermedades")]
        public async Task<IActionResult> GetEnfermedades()
        {
            var enfermedades = await _context.Enfermedades
                .Include(e => e.EnfermedadSintomas)
                    .ThenInclude(es => es.Sintoma)
                .OrderBy(e => e.Nombre)
                .Select(e => new EnfermedadResponseDto
                {
                    Id = e.Id,
                    Nombre = e.Nombre,
                    Descripcion = e.Descripcion,
                    NotificacionObligatoria = e.NotificacionObligatoria,
                    Sintomas = e.EnfermedadSintomas.Select(es => es.Sintoma!.Nombre).ToList()
                })
                .ToListAsync();

            return Ok(enfermedades);
        }

        [HttpPost("enfermedades")]
        [Authorize(Roles = "Administrador,Admin")]
        public async Task<IActionResult> CrearEnfermedad([FromBody] CrearEnfermedadDto dto)
        {
            var nombre = dto.Nombre.Trim();
            if (string.IsNullOrWhiteSpace(nombre))
                return BadRequest(new { error = "El nombre de la enfermedad es requerido." });

            var existe = await _context.Enfermedades.AnyAsync(e => e.Nombre.ToLower() == nombre.ToLower());
            if (existe)
                return Conflict(new { error = $"Ya existe una enfermedad registrada con el nombre '{nombre}'." });

            using var transaction = await _context.Database.BeginTransactionAsync();
            try
            {
                var nuevaEnfermedad = new Enfermedad
                {
                    Id = Guid.NewGuid(),
                    Nombre = nombre,
                    Descripcion = (dto.Descripcion ?? string.Empty).Trim(),
                    NotificacionObligatoria = dto.NotificacionObligatoria
                };

                _context.Enfermedades.Add(nuevaEnfermedad);

                var sintomasUnicos = (dto.Sintomas ?? new List<string>())
                    .Where(s => !string.IsNullOrWhiteSpace(s))
                    .Select(s => s.Trim())
                    .Distinct(StringComparer.OrdinalIgnoreCase);

                foreach (var sintomaNombre in sintomasUnicos)
                {
                    var sintoma = await _context.Sintomas.FirstOrDefaultAsync(s => s.Nombre.ToLower() == sintomaNombre.ToLower());
                    if (sintoma == null)
                    {
                        sintoma = new Sintoma
                        {
                            Id = Guid.NewGuid(),
                            Nombre = sintomaNombre
                        };
                        _context.Sintomas.Add(sintoma);
                    }

                    _context.EnfermedadSintomas.Add(new EnfermedadSintoma
                    {
                        EnfermedadId = nuevaEnfermedad.Id,
                        SintomaId = sintoma.Id
                    });
                }

                await _context.SaveChangesAsync();
                await transaction.CommitAsync();

                return Ok(new { message = "Enfermedad y síntomas creados correctamente.", id = nuevaEnfermedad.Id });
            }
            catch (Exception ex)
            {
                await transaction.RollbackAsync();
                return StatusCode(500, new
                {
                    error = "Fallo al crear la enfermedad",
                    detail = _env.IsDevelopment() ? ex.Message : null
                });
            }
        }

        [HttpPut("enfermedades/{id:guid}")]
        [Authorize(Roles = "Administrador,Admin")]
        public async Task<IActionResult> ActualizarEnfermedad(Guid id, [FromBody] ActualizarEnfermedadDto dto)
        {
            var enfermedad = await _context.Enfermedades
                .Include(e => e.EnfermedadSintomas)
                .FirstOrDefaultAsync(e => e.Id == id);

            if (enfermedad == null) return NotFound(new { error = "Enfermedad no encontrada" });

            var nombreNormalizado = dto.Nombre.Trim();
            if (string.IsNullOrWhiteSpace(nombreNormalizado))
                return BadRequest(new { error = "El nombre de la enfermedad es requerido." });

            var existeOtra = await _context.Enfermedades
                .AnyAsync(e => e.Id != id && e.Nombre.ToLower() == nombreNormalizado.ToLower());
            if (existeOtra)
                return Conflict(new { error = $"Ya existe otra enfermedad registrada con el nombre '{nombreNormalizado}'." });

            using var transaction = await _context.Database.BeginTransactionAsync();
            try
            {
                enfermedad.Nombre = nombreNormalizado;
                enfermedad.Descripcion = (dto.Descripcion ?? string.Empty).Trim();
                enfermedad.NotificacionObligatoria = dto.NotificacionObligatoria;

                var sintomasUnicos = (dto.Sintomas ?? new List<string>())
                    .Where(s => !string.IsNullOrWhiteSpace(s))
                    .Select(s => s.Trim())
                    .Distinct(StringComparer.OrdinalIgnoreCase);

                var targetSintomaIds = new HashSet<Guid>();
                foreach (var sintomaNombre in sintomasUnicos)
                {
                    var sintoma = await _context.Sintomas.FirstOrDefaultAsync(s => s.Nombre.ToLower() == sintomaNombre.ToLower());
                    if (sintoma == null)
                    {
                        sintoma = new Sintoma
                        {
                            Id = Guid.NewGuid(),
                            Nombre = sintomaNombre
                        };
                        _context.Sintomas.Add(sintoma);
                    }
                    targetSintomaIds.Add(sintoma.Id);
                }

                // Diff real para evitar conflicto de Identity Map al mantener relaciones existentes
                var relacionesAEliminar = enfermedad.EnfermedadSintomas
                    .Where(es => !targetSintomaIds.Contains(es.SintomaId))
                    .ToList();
                if (relacionesAEliminar.Count > 0)
                    _context.EnfermedadSintomas.RemoveRange(relacionesAEliminar);

                var existentesIds = enfermedad.EnfermedadSintomas.Select(es => es.SintomaId).ToHashSet();
                foreach (var sintomaId in targetSintomaIds)
                {
                    if (!existentesIds.Contains(sintomaId))
                    {
                        _context.EnfermedadSintomas.Add(new EnfermedadSintoma
                        {
                            EnfermedadId = enfermedad.Id,
                            SintomaId = sintomaId
                        });
                    }
                }

                await _context.SaveChangesAsync();
                await transaction.CommitAsync();
                return Ok(new { message = "Enfermedad actualizada correctamente." });
            }
            catch (Exception ex)
            {
                await transaction.RollbackAsync();
                return StatusCode(500, new
                {
                    error = "Fallo al actualizar la enfermedad",
                    detail = _env.IsDevelopment() ? ex.Message : null
                });
            }
        }

        [HttpGet("medicamentos")]
        public async Task<IActionResult> GetMedicamentos()
        {
            var medicamentos = await _context.Medicamentos
                .OrderBy(m => m.NombreComercial)
                .Select(m => new MedicamentoResponseDto
                {
                    Id = m.Id,
                    NombreComercial = m.NombreComercial,
                    PrincipioActivo = m.PrincipioActivo,
                    ViaAdministracion = m.ViaAdministracion,
                    DiasRetiroLeche = m.DiasRetiroLeche
                })
                .ToListAsync();

            return Ok(medicamentos);
        }

        [HttpPost("medicamentos")]
        [Authorize(Roles = "Administrador,Admin")]
        public async Task<IActionResult> CrearMedicamento([FromBody] CrearMedicamentoDto dto)
        {
            if (dto.DiasRetiroLeche < 0 || dto.DiasRetiroLeche > 365)
                return BadRequest(new { error = "Los días de retiro deben estar entre 0 y 365." });

            var nombre = dto.NombreComercial.Trim();
            if (string.IsNullOrWhiteSpace(nombre))
                return BadRequest(new { error = "El nombre comercial es requerido." });

            var existe = await _context.Medicamentos.AnyAsync(m => m.NombreComercial.ToLower() == nombre.ToLower());
            if (existe)
                return Conflict(new { error = $"Ya existe un medicamento registrado con el nombre comercial '{nombre}'." });

            var med = new Medicamento
            {
                Id = Guid.NewGuid(),
                NombreComercial = nombre,
                PrincipioActivo = dto.PrincipioActivo?.Trim(),
                ViaAdministracion = dto.ViaAdministracion?.Trim() ?? "Inyectable",
                DiasRetiroLeche = dto.DiasRetiroLeche
            };

            _context.Medicamentos.Add(med);
            await _context.SaveChangesAsync();

            return Ok(new { message = "Medicamento registrado correctamente.", id = med.Id });
        }

        [HttpPut("medicamentos/{id:guid}")]
        [Authorize(Roles = "Administrador,Admin")]
        public async Task<IActionResult> ActualizarMedicamento(Guid id, [FromBody] ActualizarMedicamentoDto dto)
        {
            if (dto.DiasRetiroLeche < 0 || dto.DiasRetiroLeche > 365)
                return BadRequest(new { error = "Los días de retiro deben estar entre 0 y 365." });

            var med = await _context.Medicamentos.FirstOrDefaultAsync(m => m.Id == id);
            if (med == null) return NotFound(new { error = "Medicamento no encontrado" });

            var nombre = dto.NombreComercial.Trim();
            if (string.IsNullOrWhiteSpace(nombre))
                return BadRequest(new { error = "El nombre comercial es requerido." });

            var existeOtro = await _context.Medicamentos.AnyAsync(m => m.Id != id && m.NombreComercial.ToLower() == nombre.ToLower());
            if (existeOtro)
                return Conflict(new { error = $"Ya existe otro medicamento registrado con el nombre comercial '{nombre}'." });

            med.NombreComercial = nombre;
            med.PrincipioActivo = dto.PrincipioActivo?.Trim();
            med.ViaAdministracion = dto.ViaAdministracion?.Trim() ?? "Inyectable";
            med.DiasRetiroLeche = dto.DiasRetiroLeche;

            await _context.SaveChangesAsync();
            return Ok(new { message = "Medicamento actualizado correctamente." });
        }

        [HttpGet("razas")]
        public async Task<IActionResult> GetRazas()
        {
            var razas = await _context.Razas
                .OrderBy(r => r.Nombre)
                .Select(r => new RazaResponseDto
                {
                    Id = r.Id,
                    Nombre = r.Nombre,
                    OrigenGenetico = r.OrigenGenetico,
                    Proposito = (int)r.Proposito,
                    Descripcion = r.Descripcion
                })
                .ToListAsync();

            return Ok(razas);
        }

        [HttpPut("razas/{id:guid}")]
        [Authorize(Roles = "Administrador,Admin")]
        public async Task<IActionResult> ActualizarRaza(Guid id, [FromBody] ActualizarRazaDto dto)
        {
            if (!Enum.IsDefined(typeof(PropositoRaza), dto.Proposito))
                return BadRequest(new { error = "Propósito zootécnico inválido (use 1=Leche, 2=Carne, 3=Doble)." });

            var raza = await _context.Razas.FirstOrDefaultAsync(r => r.Id == id);
            if (raza == null) return NotFound(new { error = "Raza no encontrada" });

            var nombre = dto.Nombre.Trim();
            var existeOtra = await _context.Razas.AnyAsync(r => r.Id != id && r.Nombre.ToLower() == nombre.ToLower());
            if (existeOtra)
                return Conflict(new { error = $"Ya existe otra raza con el nombre '{nombre}'." });

            raza.Nombre = nombre;
            raza.OrigenGenetico = dto.OrigenGenetico.Trim();
            raza.Proposito = (PropositoRaza)dto.Proposito;
            raza.Descripcion = dto.Descripcion?.Trim();

            await _context.SaveChangesAsync();
            return Ok(new { message = "Raza actualizada correctamente." });
        }
    }
}
