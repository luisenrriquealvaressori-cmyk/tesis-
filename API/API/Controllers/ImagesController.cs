using System;
using System.IO;
using System.Security.Claims;
using System.Threading.Tasks;
using API.Data;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;

namespace API.Controllers
{
    [ApiController]
    [Route("api/[controller]")]
    [Authorize]
    public class ImagesController : ControllerBase
    {
        private readonly string _uploadPath;
        private readonly AgroDbContext _context;
        private const long MaxFileSize = 10 * 1024 * 1024; // Límite de seguridad: 10 MB

        public ImagesController(AgroDbContext context)
        {
            _context = context;
            _uploadPath = Path.Combine(Directory.GetCurrentDirectory(), "wwwroot", "uploads");
            if (!Directory.Exists(_uploadPath))
            {
                Directory.CreateDirectory(_uploadPath);
            }
        }

        /// <summary>
        /// Supervisores/Administradores pueden subir cualquier imagen; un ganadero solo
        /// para fincas o animales de su propiedad.
        /// </summary>
        private async Task<bool> PuedeSubirAsync(Guid entityId)
        {
            if (User.IsInRole("Administrador") || User.IsInRole("Admin") || User.IsInRole("Supervisor"))
                return true;

            var idStr = User.FindFirstValue(ClaimTypes.NameIdentifier) ?? User.FindFirstValue("sub");
            if (!Guid.TryParse(idStr, out var usuarioId))
                return false;

            if (await _context.Fincas.IgnoreQueryFilters()
                    .AnyAsync(f => f.Id == entityId && f.UsuarioAppId == usuarioId))
                return true;

            return await _context.Animales.IgnoreQueryFilters()
                .AnyAsync(a => a.Id == entityId && a.Finca!.UsuarioAppId == usuarioId);
        }

        [HttpPost("upload/{entityId:guid}")]
        public async Task<IActionResult> UploadImage(Guid entityId, IFormFile file)
        {
            if (!await PuedeSubirAsync(entityId))
                return Forbid();

            if (file == null || file.Length == 0)
                return BadRequest("No se proporcionó ningún archivo.");

            if (file.Length > MaxFileSize)
                return BadRequest("El archivo excede el tamaño máximo permitido de 10 MB.");

            // Validar extensión permitida
            var extension = Path.GetExtension(file.FileName).ToLowerInvariant();
            if (extension != ".jpg" && extension != ".jpeg" && extension != ".png")
                return BadRequest("Extensión no permitida. Solo se aceptan imágenes JPG y PNG.");

            // Validar cabeceras binarias (Magic Bytes) para evitar spoofing de tipo MIME
            bool isJpeg;
            bool isPng;
            using (var checkStream = file.OpenReadStream())
            {
                var header = new byte[8];
                var bytesRead = await checkStream.ReadAsync(header, 0, header.Length);
                if (bytesRead < 4)
                    return BadRequest("Archivo de imagen corrupto o incompleto.");

                isJpeg = header[0] == 0xFF && header[1] == 0xD8 && header[2] == 0xFF;
                isPng = header[0] == 0x89 && header[1] == 0x50 && header[2] == 0x4E && header[3] == 0x47;

                if (!isJpeg && !isPng)
                    return BadRequest("El contenido del archivo no corresponde a una imagen válida (JPEG/PNG).");
            }

            var safeExtension = isPng ? ".png" : ".jpg";
            var obsoleteExtension = isPng ? ".jpg" : ".png";
            var obsoletePath = Path.Combine(_uploadPath, $"{entityId}{obsoleteExtension}");
            if (System.IO.File.Exists(obsoletePath))
            {
                System.IO.File.Delete(obsoletePath);
            }

            var fileName = $"{entityId}{safeExtension}";
            var filePath = Path.Combine(_uploadPath, fileName);

            using (var stream = new FileStream(filePath, FileMode.Create))
            {
                await file.CopyToAsync(stream);
            }

            var fileUrl = $"/uploads/{fileName}";
            return Ok(new { message = "Imagen guardada correctamente", url = fileUrl });
        }
    }
}
