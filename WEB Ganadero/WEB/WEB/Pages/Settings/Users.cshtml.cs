using System.ComponentModel.DataAnnotations;
using System.Security.Claims;
using API.Data;
using API.Models;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.RazorPages;
using Microsoft.EntityFrameworkCore;

namespace WEB.Pages.Settings
{
    [Authorize(Policy = "AdminOnly")]
    public class UsersModel : PageModel
    {
        private readonly AgroDbContext _context;

        public UsersModel(AgroDbContext context)
        {
            _context = context;
        }

        public List<UsuarioWeb> Usuarios { get; set; } = new();
        public List<UsuarioWeb> UsuariosInactivos { get; set; } = new();
        public string? ReopenModalId { get; set; }

        public NuevoUsuarioWebInput Input { get; set; } = new();
        public EditarUsuarioWebInput EditInput { get; set; } = new();
        public ResetUserPasswordInput ResetInput { get; set; } = new();

        public class NuevoUsuarioWebInput
        {
            [Required(ErrorMessage = "El correo es requerido")]
            [EmailAddress(ErrorMessage = "Correo inválido")]
            public string Email { get; set; } = "";

            [Required(ErrorMessage = "El nombre es requerido")]
            public string Nombre { get; set; } = "";

            [Required(ErrorMessage = "La contraseña es requerida")]
            [MinLength(6, ErrorMessage = "Mínimo 6 caracteres")]
            public string Clave { get; set; } = "";

            public RolUsuario Rol { get; set; } = RolUsuario.Supervisor;
            public string? Cargo { get; set; }
        }

        public class EditarUsuarioWebInput
        {
            [Required]
            public Guid UserId { get; set; }

            [Required(ErrorMessage = "El correo es requerido")]
            [EmailAddress(ErrorMessage = "Correo inválido")]
            public string Email { get; set; } = "";

            [Required(ErrorMessage = "El nombre es requerido")]
            public string Nombre { get; set; } = "";

            public RolUsuario Rol { get; set; } = RolUsuario.Supervisor;
            public string? Cargo { get; set; }
        }

        public class ResetUserPasswordInput
        {
            [Required]
            public Guid UserId { get; set; }

            [Required(ErrorMessage = "La nueva contraseña es requerida")]
            [MinLength(6, ErrorMessage = "Mínimo 6 caracteres")]
            public string NuevaClave { get; set; } = "";
        }

        public async Task OnGetAsync()
        {
            Usuarios = await _context.UsuariosWeb
                .Where(u => !u.IsDeleted)
                .OrderBy(u => u.Nombre)
                .AsNoTracking()
                .ToListAsync();

            UsuariosInactivos = await _context.UsuariosWeb
                .IgnoreQueryFilters()
                .Where(u => u.IsDeleted)
                .OrderBy(u => u.Nombre)
                .AsNoTracking()
                .ToListAsync();
        }

        public async Task<IActionResult> OnPostCreateUserAsync([Bind(Prefix = "Input")] NuevoUsuarioWebInput input)
        {
            Input = input;

            if (!ModelState.IsValid)
            {
                await OnGetAsync();
                Input.Clave = "";
                ReopenModalId = "modal-create-user";
                TempData["ErrorMessage"] = "Por favor complete todos los datos requeridos (contraseña mínima 6 caracteres y correo válido).";
                return Page();
            }

            if (input.Rol != RolUsuario.Supervisor && input.Rol != RolUsuario.Administrador)
            {
                await OnGetAsync();
                Input.Clave = "";
                ReopenModalId = "modal-create-user";
                TempData["ErrorMessage"] = "Rol inválido para cuenta web; seleccione Supervisor o Administrador.";
                return Page();
            }

            var emailNorm = input.Email.Trim().ToLower();
            var existe = await _context.UsuariosWeb
                .AnyAsync(u => !u.IsDeleted && u.Email.ToLower() == emailNorm);

            if (existe)
            {
                await OnGetAsync();
                Input.Clave = "";
                ReopenModalId = "modal-create-user";
                TempData["ErrorMessage"] = "Ya existe un usuario activo con este correo electrónico.";
                return Page();
            }

            var nuevo = new UsuarioWeb
            {
                Email = emailNorm,
                Nombre = input.Nombre.Trim(),
                ClaveHash = BCrypt.Net.BCrypt.HashPassword(input.Clave),
                Rol = input.Rol,
                Cargo = input.Cargo?.Trim(),
                CreatedAt = DateTime.UtcNow
            };

            _context.UsuariosWeb.Add(nuevo);
            await _context.SaveChangesAsync();

            TempData["SuccessMessage"] = $"Usuario '{nuevo.Nombre}' creado exitosamente.";
            return RedirectToPage("/Settings/Users");
        }

        public async Task<IActionResult> OnPostEditUserAsync([Bind(Prefix = "EditInput")] EditarUsuarioWebInput editInput)
        {
            EditInput = editInput;

            if (!ModelState.IsValid)
            {
                await OnGetAsync();
                ReopenModalId = "modal-edit-user";
                TempData["ErrorMessage"] = "Por favor revise los datos del usuario (nombre y correo válido requeridos).";
                return Page();
            }

            if (editInput.Rol != RolUsuario.Supervisor && editInput.Rol != RolUsuario.Administrador)
            {
                await OnGetAsync();
                ReopenModalId = "modal-edit-user";
                TempData["ErrorMessage"] = "Rol inválido para cuenta web; seleccione Supervisor o Administrador.";
                return Page();
            }

            var user = await _context.UsuariosWeb.FirstOrDefaultAsync(u => u.Id == editInput.UserId && !u.IsDeleted);
            if (user == null)
            {
                TempData["ErrorMessage"] = "Usuario web no encontrado.";
                return RedirectToPage("/Settings/Users");
            }

            var emailNorm = editInput.Email.Trim().ToLower();
            var emailDuplicado = await _context.UsuariosWeb
                .AnyAsync(u => !u.IsDeleted && u.Id != user.Id && u.Email.ToLower() == emailNorm);

            if (emailDuplicado)
            {
                await OnGetAsync();
                ReopenModalId = "modal-edit-user";
                TempData["ErrorMessage"] = "Otro usuario activo ya utiliza ese correo electrónico.";
                return Page();
            }

            var currentIdStr = User.FindFirstValue(ClaimTypes.NameIdentifier);
            var currentEmail = User.FindFirstValue(ClaimTypes.Email);
            bool esUsuarioActual = string.Equals(currentIdStr, user.Id.ToString(), StringComparison.OrdinalIgnoreCase) ||
                (!string.IsNullOrEmpty(currentEmail) && string.Equals(currentEmail, user.Email, StringComparison.OrdinalIgnoreCase));

            if (user.Rol == RolUsuario.Administrador && editInput.Rol != RolUsuario.Administrador)
            {
                if (esUsuarioActual)
                {
                    await OnGetAsync();
                    ReopenModalId = "modal-edit-user";
                    TempData["ErrorMessage"] = "No puedes degradar tu propio rol de administrador en sesión.";
                    return Page();
                }

                var otrosAdmins = await _context.UsuariosWeb.CountAsync(u => !u.IsDeleted && u.Rol == RolUsuario.Administrador && u.Id != user.Id);
                if (otrosAdmins == 0)
                {
                    await OnGetAsync();
                    ReopenModalId = "modal-edit-user";
                    TempData["ErrorMessage"] = "Debe permanecer al menos un administrador activo en el sistema.";
                    return Page();
                }
            }

            user.Nombre = editInput.Nombre.Trim();
            user.Email = emailNorm;
            user.Rol = editInput.Rol;
            user.Cargo = editInput.Cargo?.Trim();
            user.UpdatedAt = DateTime.UtcNow;

            await _context.SaveChangesAsync();

            TempData["SuccessMessage"] = $"Usuario '{user.Nombre}' actualizado correctamente.";
            return RedirectToPage("/Settings/Users");
        }

        public async Task<IActionResult> OnPostReactivateUserAsync(Guid userId)
        {
            var user = await _context.UsuariosWeb
                .IgnoreQueryFilters()
                .FirstOrDefaultAsync(u => u.Id == userId && u.IsDeleted);

            if (user == null)
            {
                TempData["ErrorMessage"] = "Usuario inactivo no encontrado.";
                return RedirectToPage("/Settings/Users");
            }

            var emailNorm = user.Email.Trim().ToLower();
            var conflicto = await _context.UsuariosWeb
                .AnyAsync(u => !u.IsDeleted && u.Id != user.Id && u.Email.ToLower() == emailNorm);

            if (conflicto)
            {
                TempData["ErrorMessage"] = $"No se puede reactivar '{user.Nombre}' porque el correo '{user.Email}' ya pertenece a una cuenta activa.";
                return RedirectToPage("/Settings/Users");
            }

            user.IsDeleted = false;
            user.UpdatedAt = DateTime.UtcNow;
            await _context.SaveChangesAsync();

            TempData["SuccessMessage"] = $"Cuenta de '{user.Nombre}' reactivada correctamente.";
            return RedirectToPage("/Settings/Users");
        }

        public async Task<IActionResult> OnPostResetPasswordAsync([Bind(Prefix = "ResetInput")] ResetUserPasswordInput resetInput)
        {
            if (!ModelState.IsValid)
            {
                TempData["ErrorMessage"] = "Datos inválidos para reseteo (mínimo 6 caracteres).";
                return RedirectToPage("/Settings/Users");
            }

            var user = await _context.UsuariosWeb.FirstOrDefaultAsync(u => u.Id == resetInput.UserId && !u.IsDeleted);
            if (user == null)
            {
                TempData["ErrorMessage"] = "Usuario web no encontrado.";
                return RedirectToPage("/Settings/Users");
            }

            user.ClaveHash = BCrypt.Net.BCrypt.HashPassword(resetInput.NuevaClave);
            user.UpdatedAt = DateTime.UtcNow;

            await _context.SaveChangesAsync();

            TempData["SuccessMessage"] = $"Contraseña de {user.Nombre} actualizada correctamente.";
            return RedirectToPage("/Settings/Users");
        }

        public async Task<IActionResult> OnPostDeleteUserAsync(Guid userId)
        {
            var currentIdStr = User.FindFirstValue(ClaimTypes.NameIdentifier);
            var currentEmail = User.FindFirstValue(ClaimTypes.Email);

            var user = await _context.UsuariosWeb.FirstOrDefaultAsync(u => u.Id == userId && !u.IsDeleted);
            if (user == null)
            {
                TempData["ErrorMessage"] = "Usuario web no encontrado.";
                return RedirectToPage("/Settings/Users");
            }

            if (string.Equals(currentIdStr, user.Id.ToString(), StringComparison.OrdinalIgnoreCase) ||
                (!string.IsNullOrEmpty(currentEmail) && string.Equals(currentEmail, user.Email, StringComparison.OrdinalIgnoreCase)))
            {
                TempData["ErrorMessage"] = "No puedes desactivar tu propio usuario administrador en sesión.";
                return RedirectToPage("/Settings/Users");
            }

            if (user.Rol == RolUsuario.Administrador)
            {
                var adminsActivos = await _context.UsuariosWeb.CountAsync(u => !u.IsDeleted && u.Rol == RolUsuario.Administrador && u.Id != user.Id);
                if (adminsActivos == 0)
                {
                    TempData["ErrorMessage"] = "Debe permanecer al menos un administrador activo en el sistema.";
                    return RedirectToPage("/Settings/Users");
                }
            }

            user.IsDeleted = true;
            user.UpdatedAt = DateTime.UtcNow;
            await _context.SaveChangesAsync();

            TempData["SuccessMessage"] = $"Usuario '{user.Nombre}' desactivado correctamente.";
            return RedirectToPage("/Settings/Users");
        }
    }
}
