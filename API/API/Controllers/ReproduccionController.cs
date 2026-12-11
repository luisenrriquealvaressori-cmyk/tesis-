using System;
using System.Linq;
using System.Threading.Tasks;
using System.Collections.Generic;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using Microsoft.AspNetCore.Authorization;
using API.Data;
using API.DTOs;
using API.Models;
using API.Services;

namespace API.Controllers
{
    [ApiController]
    [Route("api/[controller]")]
    [Authorize(Roles = "Administrador,Supervisor,Admin")]
    public class ReproduccionController : ControllerBase
    {
        private readonly AgroDbContext _context;

        public ReproduccionController(AgroDbContext context)
        {
            _context = context;
        }

        [HttpGet("finca/{fincaId}")]
        public async Task<ActionResult<IEnumerable<object>>> GetByFinca(Guid fincaId)
        {
            var registros = await _context.RegistrosReproductivos
                .Include(r => r.Animal)
                .Where(r => r.Animal != null && r.Animal.FincaId == fincaId && !r.IsDeleted)
                .OrderByDescending(r => r.FechaEvento)
                .Select(r => new
                {
                    r.Id,
                    r.AnimalId,
                    AnimalNombre = r.Animal!.Identificacion,
                    r.TipoEvento,
                    r.FechaEvento,
                    r.ToroId,
                    r.Observaciones
                })
                .ToListAsync();

            return Ok(registros);
        }

        public class PlanificacionGlobalDto
        {
            public Guid Id { get; set; }
            public Guid AnimalId { get; set; }
            public string Identificacion { get; set; } = string.Empty;
            public string FincaNombre { get; set; } = string.Empty;
            public Guid FincaId { get; set; }
            public string RazaNombre { get; set; } = string.Empty;
            public string TipoEvento { get; set; } = string.Empty;
            public DateTime FechaServicio { get; set; }
            public int DiasGestacion { get; set; }
            public int Trimestre { get; set; }
            public DateTime FechaEstimadaSecado { get; set; }
            public DateTime FechaEstimadaParto { get; set; }
            public int DiasRestantesParto { get; set; }
            public string EstadoAlerta { get; set; } = "NORMAL"; // URGENTE, PROXIMO, NORMAL
            public string? Observaciones { get; set; }
        }

        public class CrearEventoReproductivoDto
        {
            public Guid AnimalId { get; set; }
            public required string TipoEvento { get; set; } // Inseminación, Monta, Celo, Preñez, Parto, Aborto
            public DateTime FechaEvento { get; set; }
            public Guid? ToroId { get; set; }
            public string? Observaciones { get; set; }
        }

        [HttpGet("planificacion-global")]
        public async Task<ActionResult<IEnumerable<PlanificacionGlobalDto>>> GetPlanificacionGlobal()
        {
            var hoyLocal = ZootecniaHelper.HoyNicaragua();

            var eventos = await _context.RegistrosReproductivos
                .Include(r => r.Animal).ThenInclude(a => a!.Finca)
                .Include(r => r.Animal).ThenInclude(a => a!.Raza)
                .Where(r => r.Animal != null && !r.Animal.IsDeleted && !r.IsDeleted && r.Animal.Sexo == SexoAnimal.Hembra)
                .ToListAsync();

            var evaluados = ZootecniaHelper.EvaluarReproduccion(eventos, hoyLocal);

            var resultados = evaluados.Select(e => new PlanificacionGlobalDto
            {
                Id = e.Id,
                AnimalId = e.AnimalId,
                Identificacion = e.Identificacion,
                FincaNombre = e.FincaNombre,
                FincaId = e.FincaId,
                RazaNombre = e.RazaNombre,
                TipoEvento = e.TipoEvento,
                FechaServicio = e.FechaServicio,
                DiasGestacion = e.DiasGestacion,
                Trimestre = e.Trimestre,
                FechaEstimadaSecado = e.FechaEstimadaSecado,
                FechaEstimadaParto = e.FechaEstimadaParto,
                DiasRestantesParto = e.DiasRestantesParto,
                EstadoAlerta = e.EstadoAlerta,
                Observaciones = e.Observaciones
            }).ToList();

            return Ok(resultados);
        }

        private static readonly HashSet<string> TiposEventoPermitidos = new(StringComparer.OrdinalIgnoreCase)
        {
            "Celo", "Inseminación", "Inseminacion", "Monta", "Preñez", "Parto", "Aborto"
        };

        [HttpPost("evento")]
        public async Task<IActionResult> CrearEvento([FromBody] CrearEventoReproductivoDto dto)
        {
            var tipoLimpio = (dto.TipoEvento ?? string.Empty).Trim();
            if (!TiposEventoPermitidos.Contains(tipoLimpio))
                return BadRequest(new { error = "Tipo de evento reproductivo no permitido." });

            var animal = await _context.Animales.FindAsync(dto.AnimalId);
            if (animal == null || animal.IsDeleted)
                return NotFound(new { error = "Animal no encontrado." });

            if (animal.Sexo != SexoAnimal.Hembra)
                return BadRequest(new { error = "Solo se pueden registrar eventos reproductivos en hembras." });

            if (dto.ToroId.HasValue)
            {
                var toroValido = await _context.Animales
                    .AnyAsync(t => t.Id == dto.ToroId.Value && !t.IsDeleted && t.Sexo == SexoAnimal.Macho);
                if (!toroValido)
                    return BadRequest(new { error = "El semental seleccionado no existe o no es macho activo." });
            }

            var hoyLocal = ZootecniaHelper.HoyNicaragua();
            if (dto.FechaEvento != default && dto.FechaEvento.Date > hoyLocal)
                return BadRequest(new { error = "La fecha del evento reproductivo no puede ser futura." });

            var fechaGuardar = dto.FechaEvento == default
                ? DateTime.SpecifyKind(hoyLocal, DateTimeKind.Utc)
                : DateTime.SpecifyKind(dto.FechaEvento.Date, DateTimeKind.Utc);

            var nuevoEvento = new RegistroReproductivo
            {
                Id = Guid.NewGuid(),
                AnimalId = dto.AnimalId,
                TipoEvento = tipoLimpio,
                FechaEvento = fechaGuardar,
                ToroId = dto.ToroId,
                Observaciones = dto.Observaciones?.Trim(),
                CreatedAt = DateTime.UtcNow
            };

            _context.RegistrosReproductivos.Add(nuevoEvento);
            await _context.SaveChangesAsync();

            return Ok(new { message = "Evento reproductivo registrado correctamente.", id = nuevoEvento.Id });
        }
    }
}
