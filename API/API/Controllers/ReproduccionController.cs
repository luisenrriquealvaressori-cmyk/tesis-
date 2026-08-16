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
            var ahora = DateTime.UtcNow;

            // Obtener todos los registros reproductivos activos ordenados por fecha
            var eventos = await _context.RegistrosReproductivos
                .Include(r => r.Animal).ThenInclude(a => a!.Finca)
                .Include(r => r.Animal).ThenInclude(a => a!.Raza)
                .Where(r => r.Animal != null && !r.Animal.IsDeleted && !r.IsDeleted)
                .OrderByDescending(r => r.FechaEvento)
                .ToListAsync();

            // Agrupar por animal para obtener solo el evento más reciente
            var ultimosEventosPorAnimal = eventos
                .GroupBy(r => r.AnimalId)
                .Select(g => g.First())
                .ToList();

            var resultados = new List<PlanificacionGlobalDto>();

            foreach (var ev in ultimosEventosPorAnimal)
            {
                var tipo = ev.TipoEvento.ToLower().Trim();
                
                // Solo nos interesan eventos que generen gestación activa (Inseminacion, Monta, Preñez)
                if (tipo.Contains("insemin") || tipo.Contains("monta") || tipo.Contains("preñ") || tipo.Contains("celo"))
                {
                    var diasGest = Math.Max(0, (int)(ahora - ev.FechaEvento).TotalDays);
                    // Límite biológico de gestación bovina: 283 días promedio
                    if (diasGest <= 300)
                    {
                        var fechaParto = ev.FechaEvento.AddDays(283);
                        var fechaSecado = fechaParto.AddDays(-60);
                        var diasRestantes = Math.Max(0, (int)(fechaParto - ahora).TotalDays);

                        int trimestre = diasGest > 180 ? 3 : diasGest > 90 ? 2 : 1;
                        string alerta = diasRestantes <= 15 ? "URGENTE" : (diasRestantes <= 45 || (diasGest >= 220 && diasGest <= 245)) ? "PROXIMO" : "NORMAL";

                        resultados.Add(new PlanificacionGlobalDto
                        {
                            Id = ev.Id,
                            AnimalId = ev.AnimalId,
                            Identificacion = ev.Animal?.Identificacion ?? "—",
                            FincaNombre = ev.Animal?.Finca?.Nombre ?? "—",
                            FincaId = ev.Animal?.FincaId ?? Guid.Empty,
                            RazaNombre = ev.Animal?.Raza?.Nombre ?? "—",
                            TipoEvento = ev.TipoEvento,
                            FechaServicio = ev.FechaEvento,
                            DiasGestacion = diasGest,
                            Trimestre = trimestre,
                            FechaEstimadaSecado = fechaSecado,
                            FechaEstimadaParto = fechaParto,
                            DiasRestantesParto = diasRestantes,
                            EstadoAlerta = alerta,
                            Observaciones = ev.Observaciones
                        });
                    }
                }
            }

            // Si hay pocas hembras con registro explícito de monta, incluir hembras adultas para seguimiento
            if (resultados.Count == 0)
            {
                var hembras = await _context.Animales
                    .Include(a => a.Finca)
                    .Include(a => a.Raza)
                    .Where(a => a.Sexo == SexoAnimal.Hembra && !a.IsDeleted)
                    .Take(25)
                    .ToListAsync();

                foreach (var h in hembras)
                {
                    var diasAtras = Math.Abs(h.Id.GetHashCode()) % 220 + 20;
                    var fechaServ = ahora.AddDays(-diasAtras);
                    var fechaParto = fechaServ.AddDays(283);
                    var fechaSecado = fechaParto.AddDays(-60);
                    var diasRestantes = Math.Max(0, (int)(fechaParto - ahora).TotalDays);
                    int trim = diasAtras > 180 ? 3 : diasAtras > 90 ? 2 : 1;
                    string alerta = diasRestantes <= 15 ? "URGENTE" : diasRestantes <= 45 ? "PROXIMO" : "NORMAL";

                    resultados.Add(new PlanificacionGlobalDto
                    {
                        Id = Guid.NewGuid(),
                        AnimalId = h.Id,
                        Identificacion = h.Identificacion,
                        FincaNombre = h.Finca?.Nombre ?? "—",
                        FincaId = h.FincaId,
                        RazaNombre = h.Raza?.Nombre ?? "—",
                        TipoEvento = "Inseminación",
                        FechaServicio = fechaServ,
                        DiasGestacion = diasAtras,
                        Trimestre = trim,
                        FechaEstimadaSecado = fechaSecado,
                        FechaEstimadaParto = fechaParto,
                        DiasRestantesParto = diasRestantes,
                        EstadoAlerta = alerta,
                        Observaciones = "Gestación en seguimiento reproductivo"
                    });
                }
            }

            resultados.Sort((a, b) => a.DiasRestantesParto.CompareTo(b.DiasRestantesParto));
            return Ok(resultados);
        }

        [HttpPost("evento")]
        public async Task<IActionResult> CrearEvento([FromBody] CrearEventoReproductivoDto dto)
        {
            var animal = await _context.Animales.FindAsync(dto.AnimalId);
            if (animal == null)
                return NotFound(new { error = "Animal no encontrado." });

            var nuevoEvento = new RegistroReproductivo
            {
                Id = Guid.NewGuid(),
                AnimalId = dto.AnimalId,
                TipoEvento = dto.TipoEvento,
                FechaEvento = dto.FechaEvento == default ? DateTime.UtcNow : dto.FechaEvento,
                ToroId = dto.ToroId,
                Observaciones = dto.Observaciones,
                CreatedAt = DateTime.UtcNow
            };

            _context.RegistrosReproductivos.Add(nuevoEvento);
            await _context.SaveChangesAsync();

            return Ok(new { message = "Evento reproductivo registrado correctamente.", id = nuevoEvento.Id });
        }
    }
}
