using API.Data;
using API.Models;
using API.Services;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.RazorPages;
using Microsoft.EntityFrameworkCore;

namespace WEB.Pages.Traceability
{
    [AllowAnonymous]
    public class DetailsModel : PageModel
    {
        private readonly AgroDbContext _context;

        public DetailsModel(AgroDbContext context)
        {
            _context = context;
        }

        public Animal? Animal { get; set; }
        public Finca? Finca { get; set; }
        public UsuarioApp? Propietario { get; set; }
        public string PropietarioMostrado { get; set; } = "Productor Verificado";
        public string TelefonoContactoMostrado { get; set; } = "";
        public string? MadreArete { get; set; }
        public string? PadreArete { get; set; }
        public string RazaFotoUrl { get; set; } = "/images/breeds/brahman.jpg";

        public bool InocuidadConforme { get; set; } = true;
        public int DiasRetiroRestantes { get; set; } = 0;
        public string SelloCertificacionCodigo { get; set; } = "";
        public string QrSvgMarkup { get; set; } = "";
        public DateTime FechaEmisionCertificado { get; set; } = ZootecniaHelper.AhoraNicaragua();

        public List<TratamientoItemDto> HistorialTratamientos { get; set; } = new();
        public List<PesajeItemDto> HistorialPesajes { get; set; } = new();
        public decimal? UltimoPesoKg { get; set; }
        public double UGMCalculada { get; set; }

        public class TratamientoItemDto
        {
            public DateTime Fecha { get; set; }
            public string Enfermedad { get; set; } = "";
            public string Medicamento { get; set; } = "";
            public decimal Dosis { get; set; }
            public string Via { get; set; } = "";
            public int DiasRetiro { get; set; }
            public bool RetiroVencido { get; set; }
        }

        public class PesajeItemDto
        {
            public DateTime Fecha { get; set; }
            public decimal PesoKg { get; set; }
            public string Metodo { get; set; } = "";
        }

        public async Task<IActionResult> OnGetAsync(Guid? id, string? arete)
        {
            IQueryable<Animal> query = _context.Animales
                .Include(a => a.Raza)
                .Include(a => a.Finca)
                    .ThenInclude(f => f!.UsuarioApp)
                .Include(a => a.Finca)
                    .ThenInclude(f => f!.Municipio)
                .Where(a => !a.IsDeleted);

            if (id.HasValue && id.Value != Guid.Empty)
            {
                Animal = await query.FirstOrDefaultAsync(a => a.Id == id.Value);
            }
            else if (!string.IsNullOrWhiteSpace(arete))
            {
                Animal = await query.FirstOrDefaultAsync(a => a.Identificacion.ToLower() == arete.Trim().ToLower());
            }
            else
            {
                return NotFound();
            }

            if (Animal == null)
            {
                return NotFound();
            }

            Finca = Animal.Finca;
            Propietario = Finca?.UsuarioApp;

            bool autenticado = User.Identity?.IsAuthenticated == true;
            PropietarioMostrado = EnmascararNombre(Propietario?.Nombre, autenticado);
            TelefonoContactoMostrado = EnmascararTelefono(Propietario?.Telefono, autenticado);

            if (Animal.MadreId.HasValue)
            {
                MadreArete = await _context.Animales
                    .IgnoreQueryFilters()
                    .Where(a => a.Id == Animal.MadreId.Value)
                    .Select(a => a.Identificacion)
                    .FirstOrDefaultAsync();
            }
            if (Animal.PadreId.HasValue)
            {
                PadreArete = await _context.Animales
                    .IgnoreQueryFilters()
                    .Where(a => a.Id == Animal.PadreId.Value)
                    .Select(a => a.Identificacion)
                    .FirstOrDefaultAsync();
            }

            // Foto de raza 3D unificada (mismo mapeo en Padrón, Catálogos y Pasaporte)
            RazaFotoUrl = WEB.Helpers.WebUiHelpers.GetBreedImage(Animal.Raza?.Nombre);

            // Sello único de verificación + QR SVG local sin dependencias externas
            SelloCertificacionCodigo = $"AGRO-{Animal.Identificacion.ToUpper()}-{Animal.Id.ToString().Substring(0, 8).ToUpper()}";
            string verificationUrl = $"{Request.Scheme}://{Request.Host}/Traceability/Details?id={Animal.Id}";
            using (var qrGenerator = new QRCoder.QRCodeGenerator())
            using (var qrCodeData = qrGenerator.CreateQrCode(verificationUrl, QRCoder.QRCodeGenerator.ECCLevel.M))
            {
                var svgQr = new QRCoder.SvgQRCode(qrCodeData);
                QrSvgMarkup = svgQr.GetGraphic(4);
            }

            // Obtener tratamientos
            var registrosSalud = await _context.RegistrosSalud
                .Include(r => r.Enfermedad)
                .Include(r => r.Tratamientos)
                    .ThenInclude(t => t.Medicamento)
                .Where(r => r.AnimalId == Animal.Id && !r.IsDeleted)
                .OrderByDescending(r => r.FechaDeteccion)
                .AsNoTracking()
                .ToListAsync();

            var ahoraLocal = ZootecniaHelper.AhoraNicaragua();
            var hoyLocal = ahoraLocal.Date;
            FechaEmisionCertificado = ahoraLocal;

            foreach (var r in registrosSalud)
            {
                r.Animal ??= Animal;
                foreach (var t in r.Tratamientos)
                {
                    t.RegistroSalud ??= r;
                    int diasRetiro = t.Medicamento?.DiasRetiroLeche ?? 0;
                    var fechaFinRetiro = r.FechaDeteccion.Date.AddDays(diasRetiro);
                    bool vencido = diasRetiro <= 0 || hoyLocal > fechaFinRetiro;

                    HistorialTratamientos.Add(new TratamientoItemDto
                    {
                        Fecha = r.FechaDeteccion,
                        Enfermedad = r.Enfermedad?.Nombre ?? "Patología General",
                        Medicamento = t.Medicamento?.NombreComercial ?? "Fármaco",
                        Dosis = t.DosisAplicada,
                        Via = t.Medicamento?.ViaAdministracion ?? "Intramuscular",
                        DiasRetiro = diasRetiro,
                        RetiroVencido = vencido
                    });
                }
            }

            var retirosActivos = ZootecniaHelper.EvaluarRetirosActivos(
                registrosSalud.SelectMany(r => r.Tratamientos),
                hoyLocal);

            if (retirosActivos.TryGetValue(Animal.Id, out var retiroActivo))
            {
                InocuidadConforme = false;
                DiasRetiroRestantes = retiroActivo.DiasRestantes;
            }

            // Pesajes
            var pesajes = await _context.Pesajes
                .Where(p => p.AnimalId == Animal.Id && !p.IsDeleted)
                .OrderByDescending(p => p.FechaPesaje)
                .AsNoTracking()
                .ToListAsync();

            foreach (var p in pesajes)
            {
                HistorialPesajes.Add(new PesajeItemDto
                {
                    Fecha = p.FechaPesaje,
                    PesoKg = p.PesoKg,
                    Metodo = p.MetodoPesaje
                });
            }

            UltimoPesoKg = pesajes.FirstOrDefault()?.PesoKg;
            UGMCalculada = ZootecniaHelper.CalcularUgm(Animal, ahoraLocal, UltimoPesoKg);

            return Page();
        }

        private static string EnmascararNombre(string? nombre, bool autenticado)
        {
            if (string.IsNullOrWhiteSpace(nombre))
                return "Productor Verificado";
            if (autenticado)
                return nombre.Trim();

            var partes = nombre.Trim().Split(' ', StringSplitOptions.RemoveEmptyEntries);
            return string.Join(" ", partes.Select(p => p.Length <= 1 ? p : $"{p[0]}***"));
        }

        private static string EnmascararTelefono(string? telefono, bool autenticado)
        {
            if (string.IsNullOrWhiteSpace(telefono))
                return "";
            var limpio = telefono.Trim();
            if (autenticado)
                return limpio;
            return limpio.Length > 4 ? $"****-{limpio[^4..]}" : "****";
        }
    }
}
