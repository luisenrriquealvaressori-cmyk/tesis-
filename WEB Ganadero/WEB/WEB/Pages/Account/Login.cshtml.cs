using System.ComponentModel.DataAnnotations;
using System.Security.Claims;
using API.Data;
using API.Models;
using Microsoft.AspNetCore.Authentication;
using Microsoft.AspNetCore.Authentication.Cookies;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.RazorPages;
using Microsoft.AspNetCore.RateLimiting;
using Microsoft.EntityFrameworkCore;

namespace WEB.Pages.Account
{
    [AllowAnonymous]
    [EnableRateLimiting("login")]
    public class LoginModel : PageModel
    {
        private readonly AgroDbContext _context;

        public LoginModel(AgroDbContext context)
        {
            _context = context;
        }

        [BindProperty]
        public InputModel Input { get; set; } = new();

        public string? ReturnUrl { get; set; }

        public class InputModel
        {
            [Required(ErrorMessage = "El correo electrónico es requerido")]
            [EmailAddress(ErrorMessage = "Formato de correo inválido")]
            public string Email { get; set; } = string.Empty;

            [Required(ErrorMessage = "La contraseña es requerida")]
            [DataType(DataType.Password)]
            public string Clave { get; set; } = string.Empty;

            public bool RememberMe { get; set; } = true;
        }

        private static readonly string DummyBcryptHash = BCrypt.Net.BCrypt.HashPassword("GanaderiaNicDummy!2026");

        public IActionResult OnGet(string? returnUrl = null)
        {
            if (User.Identity != null && User.Identity.IsAuthenticated)
            {
                return LocalRedirect(!string.IsNullOrEmpty(returnUrl) && Url.IsLocalUrl(returnUrl) ? returnUrl : "/");
            }

            ReturnUrl = !string.IsNullOrEmpty(returnUrl) && Url.IsLocalUrl(returnUrl) ? returnUrl : "/";
            return Page();
        }

        public async Task<IActionResult> OnPostAsync(string? returnUrl = null)
        {
            ReturnUrl = !string.IsNullOrEmpty(returnUrl) && Url.IsLocalUrl(returnUrl) ? returnUrl : "/";

            if (!ModelState.IsValid)
            {
                return Page();
            }

            var emailNorm = Input.Email.Trim().ToLower();
            var user = await _context.UsuariosWeb
                .AsNoTracking()
                .FirstOrDefaultAsync(u => u.Email.ToLower() == emailNorm && !u.IsDeleted);

            bool claveValida = false;
            try
            {
                var hashToVerify = user != null ? user.ClaveHash : DummyBcryptHash;
                claveValida = BCrypt.Net.BCrypt.Verify(Input.Clave, hashToVerify) && user != null;
            }
            catch
            {
                claveValida = false;
            }

            if (user == null || !claveValida)
            {
                ModelState.AddModelError(string.Empty, "Credenciales incorrectas. Verifique su correo y contraseña.");
                return Page();
            }

            var claims = new List<Claim>
            {
                new Claim(ClaimTypes.NameIdentifier, user.Id.ToString()),
                new Claim(ClaimTypes.Name, user.Nombre),
                new Claim(ClaimTypes.Email, user.Email),
                new Claim(ClaimTypes.Role, user.Rol.ToString()),
                new Claim("Cargo", user.Cargo ?? user.Rol.ToString())
            };

            var claimsIdentity = new ClaimsIdentity(claims, CookieAuthenticationDefaults.AuthenticationScheme);
            var authProperties = new AuthenticationProperties
            {
                IsPersistent = Input.RememberMe,
                ExpiresUtc = DateTimeOffset.UtcNow.AddHours(8)
            };

            await HttpContext.SignInAsync(
                CookieAuthenticationDefaults.AuthenticationScheme,
                new ClaimsPrincipal(claimsIdentity),
                authProperties);

            var firstName = string.IsNullOrWhiteSpace(user.Nombre)
                ? "Usuario"
                : user.Nombre.Trim().Split(' ', StringSplitOptions.RemoveEmptyEntries)[0];
            TempData["SuccessMessage"] = $"¡Bienvenido de nuevo, {firstName}!";
            return LocalRedirect(ReturnUrl);
        }
    }
}
