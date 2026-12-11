/// Fuente única de verdad zootécnica y de calendario en el cliente móvil.
/// Mantiene paridad exacta con `API/Services/ZootecniaHelper.cs`.
class RetiroCalculado {
  final DateTime fechaFinRetiro;
  final int diasRestantes;

  const RetiroCalculado({
    required this.fechaFinRetiro,
    required this.diasRestantes,
  });
}

class ZootecniaHelper {
  ZootecniaHelper._();

  static const double factorDensidadLecheKgPorL = 1.032;
  static const double tipoCambioNioPorUsd = 36.62;
  static const int diasGestacionBovina = 283;

  /// Calcula las Unidades de Ganado Mayor (estándar FAO/IICA 1 UGM = 450 kg).
  /// Prioriza [ultimoPesoKg] cuando es > 0; de lo contrario estima por edad y sexo.
  static double calcularUgm({
    required dynamic fechaNacimiento,
    required dynamic sexo,
    double? ultimoPesoKg,
    DateTime? referencia,
  }) {
    if (ultimoPesoKg != null && ultimoPesoKg > 0) {
      return double.parse((ultimoPesoKg / 450.0).toStringAsFixed(2));
    }

    final ahora = referencia ?? DateTime.now();
    final DateTime fNac;
    if (fechaNacimiento is DateTime) {
      fNac = fechaNacimiento;
    } else if (fechaNacimiento is String && fechaNacimiento.isNotEmpty) {
      fNac = DateTime.tryParse(fechaNacimiento) ?? ahora;
    } else {
      fNac = ahora;
    }

    final edadMeses = ahora.difference(fNac).inDays / 30.4375;
    final esMacho =
        sexo == 2 || sexo?.toString().trim().toLowerCase() == 'macho';

    if (edadMeses >= 24.0) {
      return esMacho ? 1.2 : 1.0;
    }
    if (edadMeses >= 12.0) {
      return 0.7;
    }
    return 0.4;
  }

  /// Convierte el código entero o texto de propósito racial en etiqueta legible.
  static String propositoLabel(dynamic raw, {bool short = false}) {
    if (raw == null) return '';
    final str = raw.toString().trim();
    if (str.isEmpty) return '';

    final parsed = raw is int ? raw : int.tryParse(str);
    if (parsed != null) {
      switch (parsed) {
        case 1:
          return 'Leche';
        case 2:
          return 'Carne';
        case 3:
          return short ? 'Doble' : 'Doble Propósito';
        default:
          return short ? 'Doble' : 'Doble Propósito';
      }
    }
    return str;
  }

  /// Determina si el tipo de evento reproductivo inicia o sostiene una gestación.
  static bool esServicioOGestacion(String tipo) {
    final lower = tipo.toLowerCase().trim();
    return lower.contains('insemin') ||
        lower.contains('monta') ||
        lower.contains('preñ') ||
        lower.contains('pren');
  }

  /// Formatea una fecha calendario en formato `yyyy-MM-dd`.
  static String formatYmd(DateTime d) {
    return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  }

  /// Devuelve el límite superior exclusivo (`yyyy-MM-dd` del día siguiente) para rangos `[inicio, fin)`.
  static String nextYmd(DateTime d) {
    final next = DateTime(d.year, d.month, d.day).add(const Duration(days: 1));
    return formatYmd(next);
  }

  /// Versión a partir de una cadena `yyyy-MM-dd` para consultas SQLite por rango semiabierto.
  static String nextYmdFromStr(String ymd) {
    final parsed = DateTime.tryParse(ymd);
    if (parsed != null) {
      return nextYmd(parsed);
    }
    return '$ymd\uFFFF';
  }

  /// Evalúa el retiro sanitario en leche. El día [fechaFinRetiro] sigue restringido
  /// inclusive (`diasRestantes = 1`), liberándose al día siguiente.
  static RetiroCalculado? calcularRetiroActivo(
    DateTime fechaDeteccion,
    int diasRetiroLeche, {
    DateTime? hoy,
  }) {
    if (diasRetiroLeche <= 0) return null;
    final ref = hoy ?? DateTime.now();
    final hoySolo = DateTime(ref.year, ref.month, ref.day);
    final fechaDet = DateTime(
      fechaDeteccion.year,
      fechaDeteccion.month,
      fechaDeteccion.day,
    );
    final finRetiro = fechaDet.add(Duration(days: diasRetiroLeche));
    if (finRetiro.isBefore(hoySolo)) return null;

    final diasRestantes = finRetiro.difference(hoySolo).inDays + 1;
    return RetiroCalculado(
      fechaFinRetiro: finRetiro,
      diasRestantes: diasRestantes,
    );
  }
}
