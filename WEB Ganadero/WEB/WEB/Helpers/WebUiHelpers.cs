namespace WEB.Helpers
{
    /// <summary>
    /// Utilidades compartidas de presentación y exportación para las Razor Pages del Portal Web.
    /// Evita duplicación de lógica de imágenes de razas y saneamiento CSV entre módulos.
    /// </summary>
    public static class WebUiHelpers
    {
        public static string GetBreedImage(string? breedName)
        {
            if (string.IsNullOrWhiteSpace(breedName))
                return "/images/breeds/brahman.jpg";

            string n = breedName.Trim().ToLowerInvariant();
            if (n.Contains("holstein")) return "/images/breeds/holstein.jpg";
            if (n.Contains("pardo") || n.Contains("suizo")) return "/images/breeds/pardo.jpg";
            if (n.Contains("jersey")) return "/images/breeds/jersey.jpg";
            if (n.Contains("girolando")) return "/images/breeds/girolando.jpg";
            if (n.Contains("gyr") || n.Contains("gir")) return "/images/breeds/gyr.jpg";
            if (n.Contains("simmental")) return "/images/breeds/simmental.jpg";
            if (n.Contains("senepol")) return "/images/breeds/senepol.jpg";
            if (n.Contains("nelore")) return "/images/breeds/nelore.jpg";
            if (n.Contains("reina") || n.Contains("criollo")) return "/images/breeds/reina.jpg";
            if (n.Contains("brahman")) return "/images/breeds/brahman.jpg";
            return "/images/breeds/brahman.jpg";
        }

        /// <summary>
        /// Escapa celdas CSV neutralizando inyección de fórmulas (DDE/Excel) y comillas.
        /// </summary>
        public static string EscapeCsv(string? value)
        {
            var s = (value ?? string.Empty).Replace("\r", " ").Replace("\n", " ");
            if (s.Length > 0 && (s[0] == '=' || s[0] == '+' || s[0] == '-' || s[0] == '@' || s[0] == '\t'))
            {
                s = "'" + s;
            }
            return $"\"{s.Replace("\"", "\"\"")}\"";
        }
    }
}
