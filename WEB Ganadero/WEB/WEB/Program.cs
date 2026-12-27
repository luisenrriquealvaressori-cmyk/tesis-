using API.Data;
using API.Models;
using API.Services;
using Microsoft.AspNetCore.Authentication.Cookies;
using Microsoft.AspNetCore.HttpOverrides;
using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Diagnostics;
using Microsoft.Extensions.Caching.Memory;

// Configurar Npgsql para compatibilidad con marcas temporales
AppContext.SetSwitch("Npgsql.EnableLegacyTimestampBehavior", true);

var builder = WebApplication.CreateBuilder(args);

var rawConn = builder.Configuration.GetConnectionString("DefaultConnection")
            ?? builder.Configuration["DATABASE_URL"];
if (string.IsNullOrWhiteSpace(rawConn))
    throw new InvalidOperationException("ConnectionStrings:DefaultConnection (o DATABASE_URL) no está configurada.");

static string NormalizePostgresConnectionString(string raw)
{
    var trimmed = raw.Trim();
    if (!trimmed.StartsWith("postgres://", StringComparison.OrdinalIgnoreCase) &&
        !trimmed.StartsWith("postgresql://", StringComparison.OrdinalIgnoreCase))
    {
        return trimmed;
    }

    var uri = new Uri(trimmed);
    var userInfo = uri.UserInfo.Split(':', 2);
    var sslMode = Npgsql.SslMode.Require;
    var query = uri.Query.TrimStart('?');
    foreach (var pair in query.Split('&', StringSplitOptions.RemoveEmptyEntries))
    {
        var kv = pair.Split('=', 2);
        if (kv.Length == 2 && kv[0].Equals("sslmode", StringComparison.OrdinalIgnoreCase))
        {
            if (Enum.TryParse<Npgsql.SslMode>(Uri.UnescapeDataString(kv[1]), true, out var parsedSsl))
                sslMode = parsedSsl;
        }
    }

    var npgsqlBuilder = new Npgsql.NpgsqlConnectionStringBuilder
    {
        Host = uri.Host,
        Port = uri.Port > 0 ? uri.Port : 5432,
        Database = uri.AbsolutePath.TrimStart('/'),
        Username = userInfo.Length > 0 ? Uri.UnescapeDataString(userInfo[0]) : string.Empty,
        Password = userInfo.Length > 1 ? Uri.UnescapeDataString(userInfo[1]) : string.Empty,
        SslMode = sslMode
    };
    return npgsqlBuilder.ConnectionString;
}

var defaultConn = NormalizePostgresConnectionString(rawConn);

// Configuración de Base de Datos PostgreSQL con Entity Framework Core (Pool optimizado para Neon)
builder.Services.AddDbContextPool<AgroDbContext>(options =>
    options.UseNpgsql(
               defaultConn,
               npgsql => npgsql.EnableRetryOnFailure(3, TimeSpan.FromSeconds(5), null)
                               .CommandTimeout(30))
           .UseSnakeCaseNamingConvention()
           .ConfigureWarnings(warnings => warnings.Ignore(RelationalEventId.PendingModelChangesWarning)),
    poolSize: 32);

builder.Services.AddMemoryCache();

builder.Services.AddResponseCompression(options =>
{
    options.EnableForHttps = true;
});

// Encabezados de proxy inverso (Render / Nginx / Cloudflare)
builder.Services.Configure<ForwardedHeadersOptions>(options =>
{
    options.ForwardedHeaders = ForwardedHeaders.XForwardedFor | ForwardedHeaders.XForwardedProto;
    options.KnownNetworks.Clear();
    options.KnownProxies.Clear();
});

// Configuración de Autenticación por Cookies seguras
builder.Services.AddAuthentication(CookieAuthenticationDefaults.AuthenticationScheme)
    .AddCookie(options =>
    {
        options.LoginPath = "/Account/Login";
        options.LogoutPath = "/Account/Logout";
        options.AccessDeniedPath = "/Account/AccessDenied";
        options.ExpireTimeSpan = TimeSpan.FromHours(8);
        options.SlidingExpiration = true;
        options.Cookie.Name = "GanaderiaNIC.Auth";
        options.Cookie.HttpOnly = true;
        options.Cookie.SameSite = SameSiteMode.Lax;
        options.Cookie.SecurePolicy = builder.Environment.IsDevelopment()
            ? CookieSecurePolicy.SameAsRequest
            : CookieSecurePolicy.Always;
        options.Cookie.IsEssential = true;
    });

builder.Services.AddRateLimiter(options =>
{
    options.RejectionStatusCode = StatusCodes.Status429TooManyRequests;
    options.OnRejected = async (context, cancellationToken) =>
    {
        context.HttpContext.Response.Headers.RetryAfter = "60";
        context.HttpContext.Response.ContentType = "text/html; charset=utf-8";
        await context.HttpContext.Response.WriteAsync(
            "<!DOCTYPE html><html lang='es'><head><meta charset='utf-8'><meta name='viewport' content='width=device-width,initial-scale=1'><title>Demasiados intentos - Ganadería NIC</title></head>" +
            "<body style='font-family:system-ui,-apple-system,sans-serif;background:#f5f7f9;color:#1e2d3b;display:flex;align-items:center;justify-content:center;min-height:100vh;padding:1.5rem;margin:0'>" +
            "<div style='max-width:440px;background:#ffffff;border:1px solid #dfe6ed;border-top:3px solid #294e70;border-radius:1rem;padding:2rem;text-align:center;box-shadow:0 8px 24px rgba(30,45,59,0.08)'>" +
            "<h1 style='margin:0 0 .5rem;font-size:1.25rem;color:#1b3249;font-weight:800'>Demasiados intentos de acceso</h1>" +
            "<p style='color:#516375;font-size:.9rem;line-height:1.5'>Por seguridad, espera 1 minuto antes de volver a intentar iniciar sesión.</p>" +
            "<a href='/Account/Login' style='display:inline-block;margin-top:1rem;padding:.65rem 1.25rem;background:#294e70;color:#fff;border-radius:.75rem;text-decoration:none;font-weight:700;font-size:.875rem'>Volver al inicio de sesión</a>" +
            "</div></body></html>",
            cancellationToken);
    };
    options.AddPolicy("login", httpContext =>
        System.Threading.RateLimiting.RateLimitPartition.GetFixedWindowLimiter(
            partitionKey: httpContext.Connection.RemoteIpAddress?.ToString() ?? "unknown",
            factory: _ => new System.Threading.RateLimiting.FixedWindowRateLimiterOptions
            {
                PermitLimit = 10,
                Window = TimeSpan.FromMinutes(1),
                QueueLimit = 0
            }));
});

// Configuración de Políticas de Autorización
builder.Services.AddAuthorization(options =>
{
    options.AddPolicy("AdminOnly", policy => policy.RequireRole("Administrador"));
    options.AddPolicy("SupervisorOrAdmin", policy => policy.RequireRole("Supervisor", "Administrador"));
});

// Configuración de Razor Pages con seguridad global
builder.Services.AddRazorPages(options =>
{
    options.Conventions.AuthorizeFolder("/", "SupervisorOrAdmin");
    options.Conventions.AllowAnonymousToFolder("/Account");
    options.Conventions.AuthorizeFolder("/Settings", "AdminOnly");
});

builder.Services.AddHttpContextAccessor();

var app = builder.Build();

// Configuración del pipeline HTTP
if (!app.Environment.IsDevelopment())
{
    app.UseExceptionHandler("/Error");
    app.UseHsts();
}

app.UseForwardedHeaders();
app.UseResponseCompression();
app.Use(async (context, next) =>
{
    context.Response.Headers["X-Content-Type-Options"] = "nosniff";
    context.Response.Headers["X-Frame-Options"] = "DENY";
    context.Response.Headers["Referrer-Policy"] = "strict-origin-when-cross-origin";
    context.Response.Headers["Permissions-Policy"] = "camera=(), microphone=(), geolocation=(self)";
    await next();
});
if (app.Environment.IsDevelopment())
{
    app.UseHttpsRedirection();
}
var staticContentTypes = new Microsoft.AspNetCore.StaticFiles.FileExtensionContentTypeProvider();
staticContentTypes.Mappings[".geojson"] = "application/geo+json";

app.UseStaticFiles(new StaticFileOptions
{
    ContentTypeProvider = staticContentTypes,
    OnPrepareResponse = ctx =>
    {
        ctx.Context.Response.Headers["Cache-Control"] = "public,max-age=604800";
    }
});

app.UseRouting();
app.UseRateLimiter();

app.UseAuthentication();
app.UseAuthorization();

app.MapGet("/api/global-search", async (AgroDbContext db, string? q) =>
{
    if (string.IsNullOrWhiteSpace(q))
        return Results.Ok(new { animals = Array.Empty<object>(), farms = Array.Empty<object>(), farmers = Array.Empty<object>() });

    var term = q.Trim().Replace("\\", "\\\\").Replace("%", "\\%").Replace("_", "\\_");
    var pattern = $"%{term}%";

    var animals = await db.Animales.AsNoTracking()
        .Include(a => a.Finca)
        .Include(a => a.Raza)
        .Where(a => !a.IsDeleted && EF.Functions.ILike(a.Identificacion, pattern))
        .OrderBy(a => a.Identificacion)
        .Take(5)
        .Select(a => new
        {
            label = a.Identificacion,
            sub = $"{(a.Finca != null ? a.Finca.Nombre : "Sin finca")} · {(a.Raza != null ? a.Raza.Nombre : a.Sexo.ToString())}",
            url = $"/Animals?Search={Uri.EscapeDataString(a.Identificacion)}"
        })
        .ToListAsync();

    var farms = await db.Fincas.AsNoTracking()
        .Include(f => f.Municipio)
        .Where(f => !f.IsDeleted && EF.Functions.ILike(f.Nombre, pattern))
        .OrderBy(f => f.Nombre)
        .Take(5)
        .Select(f => new
        {
            label = f.Nombre,
            sub = f.Municipio != null ? f.Municipio.Nombre : "Chinandega",
            url = $"/Farms/Details?id={f.Id}"
        })
        .ToListAsync();

    var farmers = await db.UsuariosApp.AsNoTracking()
        .Include(u => u.Municipio)
        .Where(u => !u.IsDeleted && (EF.Functions.ILike(u.Nombre, pattern) || EF.Functions.ILike(u.Telefono, pattern)))
        .OrderBy(u => u.Nombre)
        .Take(5)
        .Select(u => new
        {
            label = u.Nombre,
            sub = $"{(u.Municipio != null ? u.Municipio.Nombre : "Sin municipio")} · {u.Telefono}",
            url = $"/Farmers?Search={Uri.EscapeDataString(u.Nombre)}"
        })
        .ToListAsync();

    return Results.Ok(new { animals, farms, farmers });
}).RequireAuthorization("SupervisorOrAdmin");

app.MapGet("/api/nav-telemetry", async (AgroDbContext db, IMemoryCache cache) =>
{
    const string cacheKey = "gnic_nav_telemetry_v1";
    if (cache.TryGetValue(cacheKey, out object? cached) && cached != null)
        return Results.Ok(cached);

    var hoyLocal = ZootecniaHelper.HoyNicaragua();
    var maxDiasRetiro = Math.Max(120, await db.Medicamentos.AsNoTracking().Select(m => (int?)m.DiasRetiroLeche).MaxAsync() ?? 120);
    var inicioRetirosLocal = hoyLocal.AddDays(-maxDiasRetiro);
    var tratamientos = await db.Tratamientos.AsNoTracking()
        .Include(t => t.Medicamento)
        .Include(t => t.RegistroSalud)
            .ThenInclude(r => r!.Animal)
        .Where(t => t.Medicamento != null &&
                    t.Medicamento.DiasRetiroLeche > 0 &&
                    t.RegistroSalud != null &&
                    !t.RegistroSalud.IsDeleted &&
                    t.RegistroSalud.Animal != null &&
                    !t.RegistroSalud.Animal.IsDeleted &&
                    t.RegistroSalud.FechaDeteccion >= inicioRetirosLocal)
        .ToListAsync();
    int retirosActivos = ZootecniaHelper.EvaluarRetirosActivos(tratamientos, hoyLocal).Count;

    var inicioReproLocal = hoyLocal.AddDays(-420);
    var eventosRepro = await db.RegistrosReproductivos.AsNoTracking()
        .Where(r => !r.IsDeleted && r.Animal != null && !r.Animal.IsDeleted && r.FechaEvento >= inicioReproLocal)
        .ToListAsync();
    int proximosPartos30d = ZootecniaHelper.EvaluarReproduccion(eventosRepro, hoyLocal)
        .Count(e => e.DiasRestantesParto >= 0 && e.DiasRestantesParto <= 30);

    var inicioDiaUtc = hoyLocal.AddHours(6);
    int syncHoy = await db.AuditoriaLogs.AsNoTracking()
        .CountAsync(s => s.FechaSincronizacion >= inicioDiaUtc);

    var payload = new { retirosActivos, proximosPartos30d, syncHoy };
    cache.Set(cacheKey, payload, TimeSpan.FromSeconds(30));
    return Results.Ok(payload);
}).RequireAuthorization("SupervisorOrAdmin");

app.MapGet("/health", () => Results.Ok(new { status = "ok" })).AllowAnonymous();

app.MapRazorPages();

app.Run();
