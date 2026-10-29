using System;
using System.Linq;
using System.Threading.Tasks;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using API.Data;
using API.Models;
using API.DTOs;
using Microsoft.AspNetCore.Authorization;

namespace API.Controllers
{
    [ApiController]
    [Route("api/[controller]")]
    [Authorize]
    public class CatalogosController : ControllerBase
    {
        private readonly AgroDbContext _context;

        public CatalogosController(AgroDbContext context)
        {
            _context = context;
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
            using var transaction = await _context.Database.BeginTransactionAsync();
            try
            {
                var nuevaEnfermedad = new Enfermedad
                {
                    Id = Guid.NewGuid(),
                    Nombre = dto.Nombre,
                    Descripcion = dto.Descripcion,
                    NotificacionObligatoria = dto.NotificacionObligatoria
                };

                _context.Enfermedades.Add(nuevaEnfermedad);

                foreach (var nombreSintoma in dto.Sintomas)
                {
                    if (!string.IsNullOrWhiteSpace(nombreSintoma))
                    {
                        var sintomaNombre = nombreSintoma.Trim();
                        var sintoma = await _context.Sintomas.FirstOrDefaultAsync(s => s.Nombre == sintomaNombre);
                        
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
                }

                await _context.SaveChangesAsync();
                await transaction.CommitAsync();

                return Ok(new { message = "Enfermedad y síntomas creados correctamente." });
            }
            catch (Exception ex)
            {
                await transaction.RollbackAsync();
                return StatusCode(500, new { error = "Fallo al crear la enfermedad", detail = ex.Message });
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
            var existeOtra = await _context.Enfermedades
                .AnyAsync(e => e.Id != id && e.Nombre.ToLower() == nombreNormalizado.ToLower());
            if (existeOtra)
                return BadRequest(new { error = $"Ya existe otra enfermedad registrada con el nombre '{nombreNormalizado}'." });

            enfermedad.Nombre = nombreNormalizado;
            enfermedad.Descripcion = dto.Descripcion.Trim();
            enfermedad.NotificacionObligatoria = dto.NotificacionObligatoria;

            _context.EnfermedadSintomas.RemoveRange(enfermedad.EnfermedadSintomas);

            foreach (var nombreSintoma in dto.Sintomas)
            {
                if (!string.IsNullOrWhiteSpace(nombreSintoma))
                {
                    var sintomaNombre = nombreSintoma.Trim();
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
                        EnfermedadId = enfermedad.Id,
                        SintomaId = sintoma.Id
                    });
                }
            }

            await _context.SaveChangesAsync();
            return Ok(new { message = "Enfermedad actualizada correctamente." });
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
            var nombre = dto.NombreComercial.Trim();
            var existe = await _context.Medicamentos.AnyAsync(m => m.NombreComercial.ToLower() == nombre.ToLower());
            if (existe)
                return BadRequest(new { error = $"Ya existe un medicamento registrado con el nombre comercial '{nombre}'." });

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
            var med = await _context.Medicamentos.FirstOrDefaultAsync(m => m.Id == id);
            if (med == null) return NotFound(new { error = "Medicamento no encontrado" });

            var nombre = dto.NombreComercial.Trim();
            var existeOtro = await _context.Medicamentos.AnyAsync(m => m.Id != id && m.NombreComercial.ToLower() == nombre.ToLower());
            if (existeOtro)
                return BadRequest(new { error = $"Ya existe otro medicamento registrado con el nombre comercial '{nombre}'." });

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
            var raza = await _context.Razas.FirstOrDefaultAsync(r => r.Id == id);
            if (raza == null) return NotFound(new { error = "Raza no encontrada" });

            var nombre = dto.Nombre.Trim();
            var existeOtra = await _context.Razas.AnyAsync(r => r.Id != id && r.Nombre.ToLower() == nombre.ToLower());
            if (existeOtra)
                return BadRequest(new { error = $"Ya existe otra raza con el nombre '{nombre}'." });

            raza.Nombre = nombre;
            raza.OrigenGenetico = dto.OrigenGenetico.Trim();
            raza.Proposito = (PropositoRaza)dto.Proposito;
            raza.Descripcion = dto.Descripcion?.Trim();

            await _context.SaveChangesAsync();
            return Ok(new { message = "Raza actualizada correctamente." });
        }
    }
}
