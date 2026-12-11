using System.Globalization;
using System.Text;
using API.Data;
using API.Models;
using API.Services;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.RazorPages;
using Microsoft.EntityFrameworkCore;
using WEB.Helpers;

namespace WEB.Pages.SyncLogs
{
    public class IndexModel : PageModel
    {
        private readonly AgroDbContext _context;

        public IndexModel(AgroDbContext context)
        {
            _context = context;
        }

        public List<SyncLogItemDto> Logs { get; set; } = new();

        [BindProperty(SupportsGet = true)]
        public string? Search { get; set; }

        [BindProperty(SupportsGet = true)]
        public string? Entidad { get; set; }

        [BindProperty(SupportsGet = true)]
        public int PageNumber { get; set; } = 1;

        public int PageSize => 30;
        public int TotalCount { get; set; }
        public int TotalPages { get; set; }

        public int SyncUltimos7Dias { get; set; }
        public double PorcentajeGps { get; set; }
        public int FincasSincronizadas { get; set; }
        public List<string> Sync14dLabels { get; set; } = new();
        public List<int> Sync14dCounts { get; set; } = new();
        public List<string> EntidadLabels { get; set; } = new();
        public List<int> EntidadCounts { get; set; } = new();

        public class SyncLogItemDto
        {
            public Guid Id { get; set; }
            public string Ganadero { get; set; } = "";
            public string Telefono { get; set; } = "";
            public string Finca { get; set; } = "";
            public string TipoEntidad { get; set; } = "";
            public string Accion { get; set; } = "";
            public double? Latitud { get; set; }
            public double? Longitud { get; set; }
            public DateTime FechaSincronizacion { get; set; }
        }

        private IQueryable<AuditoriaSync> BuildFilteredQuery()
        {
            var query = _context.AuditoriaLogs
                .Include(a => a.UsuarioApp)
                .Include(a => a.Finca)
                .AsQueryable();

            if (!string.IsNullOrWhiteSpace(Search))
            {
                var term = Search.Trim()
                    .Replace("\\", "\\\\")
                    .Replace("%", "\\%")
                    .Replace("_", "\\_");
                var pattern = $"%{term}%";
                query = query.Where(a => (a.UsuarioApp != null && EF.Functions.ILike(a.UsuarioApp.Nombre, pattern)) ||
                                         (a.Finca != null && EF.Functions.ILike(a.Finca.Nombre, pattern)));
            }

            if (!string.IsNullOrWhiteSpace(Entidad) && Entidad != "All")
            {
                query = query.Where(a => a.TipoEntidad == Entidad);
            }

            return query;
        }

        public async Task OnGetAsync()
        {
            if (PageNumber < 1) PageNumber = 1;

            var query = BuildFilteredQuery();

            TotalCount = await query.CountAsync();
            TotalPages = Math.Max(1, (int)Math.Ceiling(TotalCount / (double)PageSize));
            if (PageNumber > TotalPages) PageNumber = TotalPages;

            var hoyLocal = ZootecniaHelper.HoyNicaragua();
            var hace7dUtc = hoyLocal.AddDays(-6).AddHours(6);
            SyncUltimos7Dias = await query.CountAsync(a => a.FechaSincronizacion >= hace7dUtc);
            var conGps = await query.CountAsync(a => a.Latitud.HasValue && a.Longitud.HasValue);
            PorcentajeGps = TotalCount > 0 ? Math.Round(conGps * 100.0 / TotalCount, 1) : 0;
            FincasSincronizadas = await query.Where(a => a.FincaId != null).Select(a => a.FincaId).Distinct().CountAsync();

            var inicio14dLocal = hoyLocal.AddDays(-13);
            var inicio14dUtc = inicio14dLocal.AddHours(6);
            var timestamps14d = await query
                .Where(a => a.FechaSincronizacion >= inicio14dUtc)
                .Select(a => a.FechaSincronizacion)
                .ToListAsync();
            var conteoPorDia = timestamps14d
                .GroupBy(dt => ZootecniaHelper.ConvertirANicaragua(dt).Date)
                .ToDictionary(g => g.Key, g => g.Count());
            for (int i = 0; i < 14; i++)
            {
                var d = inicio14dLocal.AddDays(i);
                Sync14dLabels.Add(d.ToString("dd/MM"));
                Sync14dCounts.Add(conteoPorDia.GetValueOrDefault(d));
            }

            var entidadesAgrupadas = await query
                .GroupBy(a => a.TipoEntidad)
                .Select(g => new { Key = g.Key, Count = g.Count() })
                .OrderByDescending(x => x.Count)
                .ToListAsync();
            EntidadLabels = entidadesAgrupadas.Select(x => x.Key).ToList();
            EntidadCounts = entidadesAgrupadas.Select(x => x.Count).ToList();

            var entities = await query
                .OrderByDescending(a => a.FechaSincronizacion)
                .Skip((PageNumber - 1) * PageSize)
                .Take(PageSize)
                .AsNoTracking()
                .ToListAsync();

            Logs = entities.Select(a => new SyncLogItemDto
            {
                Id = a.Id,
                Ganadero = a.UsuarioApp?.Nombre ?? "Ganadero",
                Telefono = a.UsuarioApp?.Telefono ?? "N/D",
                Finca = a.Finca?.Nombre ?? "Finca General",
                TipoEntidad = a.TipoEntidad,
                Accion = a.Accion,
                Latitud = a.Latitud,
                Longitud = a.Longitud,
                FechaSincronizacion = ZootecniaHelper.ConvertirANicaragua(a.FechaSincronizacion)
            }).ToList();
        }

        public async Task<IActionResult> OnGetExportCsvAsync()
        {
            var entities = await BuildFilteredQuery()
                .OrderByDescending(a => a.FechaSincronizacion)
                .Take(5000)
                .AsNoTracking()
                .ToListAsync();

            var sb = new StringBuilder();
            sb.AppendLine("Fecha_Hora_CST,Ganadero,Telefono,Finca,Entidad,Operacion,Canal,Latitud,Longitud");
            foreach (var a in entities)
            {
                var fechaLocal = ZootecniaHelper.ConvertirANicaragua(a.FechaSincronizacion);
                var canal = a.Accion == "ResetPasswordWeb" ? "Portal Web" : "App Movil";
                sb.AppendLine($"{fechaLocal:yyyy-MM-dd HH:mm:ss},{WebUiHelpers.EscapeCsv(a.UsuarioApp?.Nombre ?? "Ganadero")},{WebUiHelpers.EscapeCsv(a.UsuarioApp?.Telefono ?? "N/D")},{WebUiHelpers.EscapeCsv(a.Finca?.Nombre ?? "Finca General")},{WebUiHelpers.EscapeCsv(a.TipoEntidad)},{WebUiHelpers.EscapeCsv(a.Accion)},{canal},{(a.Latitud.HasValue ? a.Latitud.Value.ToString("F6", CultureInfo.InvariantCulture) : "")},{(a.Longitud.HasValue ? a.Longitud.Value.ToString("F6", CultureInfo.InvariantCulture) : "")}");
            }

            var bytes = Encoding.UTF8.GetPreamble().Concat(Encoding.UTF8.GetBytes(sb.ToString())).ToArray();
            return File(bytes, "text/csv", $"auditoria_sync_{ZootecniaHelper.AhoraNicaragua():yyyyMMdd_HHmm}.csv");
        }
    }
}
