using API.Data;
using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Diagnostics;
using Microsoft.AspNetCore.Authentication.JwtBearer;
using Microsoft.IdentityModel.Tokens;
using System.Text;
using System.Threading.RateLimiting;
using Microsoft.AspNetCore.HttpOverrides;

// Configurar Npgsql para soportar fechas Unspecified/Local y evitar excepciones con PostgreSQL (timestamp with time zone)
AppContext.SetSwitch("Npgsql.EnableLegacyTimestampBehavior", true);

var builder = WebApplication.CreateBuilder(args);

// Add services to the container.
var rawConnection = builder.Configuration.GetConnectionString("DefaultConnection")
    ?? builder.Configuration["DATABASE_URL"];
if (string.IsNullOrWhiteSpace(rawConnection))
{
    throw new InvalidOperationException(
        "ConnectionStrings:DefaultConnection (o DATABASE_URL) no configurada. Use 'dotnet user-secrets' o la variable de entorno ConnectionStrings__DefaultConnection.");
}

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

var connectionString = NormalizePostgresConnectionString(rawConnection);

builder.Services.AddDbContextPool<AgroDbContext>(options =>
    options.UseNpgsql(connectionString, npgsql =>
               npgsql.EnableRetryOnFailure(3, TimeSpan.FromSeconds(5), null)
                     .CommandTimeout(30))
           .UseSnakeCaseNamingConvention()
           .ConfigureWarnings(warnings => warnings.Ignore(RelationalEventId.PendingModelChangesWarning)),
    poolSize: 16);

builder.Services.AddResponseCompression(options =>
{
    options.EnableForHttps = true;
});

// CORS: si se define Cors:AllowedOrigins (variable Cors__AllowedOrigins, separada por comas)
// solo esos orígenes pueden llamar a la API desde un navegador. Si no se define, se mantiene abierto.
var allowedOrigins = builder.Configuration["Cors:AllowedOrigins"]
    ?.Split(',', StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries);

builder.Services.AddCors(options =>
{
    options.AddPolicy("AllowAll", policy =>
    {
        if (allowedOrigins is { Length: > 0 })
            policy.WithOrigins(allowedOrigins).AllowAnyMethod().AllowAnyHeader();
        else
            policy.AllowAnyOrigin().AllowAnyMethod().AllowAnyHeader();
    });
});

// Detrás del proxy de Render la IP real llega en X-Forwarded-For.
builder.Services.Configure<ForwardedHeadersOptions>(options =>
{
    options.ForwardedHeaders = ForwardedHeaders.XForwardedFor | ForwardedHeaders.XForwardedProto;
    options.KnownNetworks.Clear();
    options.KnownProxies.Clear();
});

// Protección contra fuerza bruta en login/registro: 20 intentos por minuto por IP.
builder.Services.AddRateLimiter(options =>
{
    options.RejectionStatusCode = StatusCodes.Status429TooManyRequests;
    options.AddPolicy("auth", httpContext =>
        RateLimitPartition.GetFixedWindowLimiter(
            httpContext.Connection.RemoteIpAddress?.ToString() ?? "unknown",
            _ => new FixedWindowRateLimiterOptions
            {
                PermitLimit = 20,
                Window = TimeSpan.FromMinutes(1),
                QueueLimit = 0
            }));
});

var jwtKey = builder.Configuration["Jwt:Key"];
if (string.IsNullOrWhiteSpace(jwtKey) || jwtKey.Length < 32)
{
    throw new InvalidOperationException(
        "Jwt:Key no configurada o demasiado corta (mínimo 32 caracteres). " +
        "Defínala con 'dotnet user-secrets' o la variable de entorno Jwt__Key.");
}
var keyBytes = Encoding.UTF8.GetBytes(jwtKey);

builder.Services.AddAuthentication(JwtBearerDefaults.AuthenticationScheme)
    .AddJwtBearer(options =>
    {
        options.TokenValidationParameters = new TokenValidationParameters
        {
            ValidateIssuer = true,
            ValidateAudience = true,
            ValidateLifetime = true,
            ValidateIssuerSigningKey = true,
            ValidIssuer = builder.Configuration["Jwt:Issuer"],
            ValidAudience = builder.Configuration["Jwt:Audience"],
            IssuerSigningKey = new SymmetricSecurityKey(keyBytes)
        };
    });

builder.Services.AddAuthorization();
builder.Services.AddControllers();
// Learn more about configuring OpenAPI at https://aka.ms/aspnet/openapi
builder.Services.AddOpenApi();

var app = builder.Build();

// Aplicar migraciones pendientes: síncrono solo si Database:FailOnMigrationError=true;
// de lo contrario se ejecuta en segundo plano tras abrir el puerto HTTP para un arranque rápido en Render.
static async Task RunMigrationsAsync(IServiceProvider services, bool failFast)
{
    using var scope = services.CreateScope();
    try
    {
        var dbContext = scope.ServiceProvider.GetRequiredService<AgroDbContext>();
        var pending = await dbContext.Database.GetPendingMigrationsAsync();
        if (pending.Any())
        {
            await dbContext.Database.MigrateAsync();
        }
    }
    catch (Exception ex)
    {
        var logger = scope.ServiceProvider.GetRequiredService<ILogger<Program>>();
        logger.LogCritical(ex, "[DB MIGRATION] Falló la aplicación de migraciones. El esquema puede estar desactualizado.");
        if (failFast)
            throw;
    }
}

var failOnMigrationError = builder.Configuration.GetValue<bool>("Database:FailOnMigrationError");
if (failOnMigrationError)
{
    await RunMigrationsAsync(app.Services, failFast: true);
}
else
{
    app.Lifetime.ApplicationStarted.Register(() =>
    {
        _ = Task.Run(() => RunMigrationsAsync(app.Services, failFast: false));
    });
}

// Configure the HTTP request pipeline.
if (app.Environment.IsDevelopment())
{
    app.MapOpenApi();
}

app.UseForwardedHeaders();
if (app.Environment.IsDevelopment())
{
    app.UseHttpsRedirection();
}
app.UseStaticFiles(); // Habilita la carpeta wwwroot para servir imágenes

app.UseCors("AllowAll");
app.UseRateLimiter();

app.UseAuthentication();
app.UseAuthorization();

app.UseResponseCompression();
app.MapGet("/health", () => Results.Ok(new { status = "ok", utc = DateTime.UtcNow })).AllowAnonymous();
app.MapControllers();

app.Run();
