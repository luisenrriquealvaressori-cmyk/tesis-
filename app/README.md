# Ganadería NIC — Aplicación Móvil Offline-First (Flutter)

Aplicación móvil de campo para el registro y trazabilidad del hato bovino de doble propósito en el departamento de Chinandega, Nicaragua.

## Identidad del Paquete
- **Nombre de la App**: `Ganadería NIC`
- **Android Application ID / Namespace**: `ni.ganaderianic.app`
- **Firma Release**: Certificado PKCS12 RSA-2048 exclusivo (`ganaderianic-release.jks`), configurado vía `android/key.properties` (excluido de Git).
- **Íconos**: Ícono adaptativo Android (`mipmap-anydpi-v26`) + densidades `mdpi` a `xxxhdpi` + assets `assets/images/logo.png` y `assets/images/logo_app_icon.png`.

## Funcionalidades Clave
- Operación **100% Offline-First** sobre SQLite local con sincronización bidireccional idempotente contra la API REST (.NET 9 + Neon PostgreSQL).
- Captura de coordenadas GPS por finca y auditoría de sincronización.
- Gestión de fincas, inventario bovino con trazabilidad **QR** (`mobile_scanner` + `qr_flutter`), ordeño AM/PM, sanidad con alertas automáticas de **retiro sanitario**, control reproductivo y pesajes.
- Respaldo y restauración local/remota desde el perfil del ganadero.

## Compilación y Verificación
```powershell
flutter pub get
flutter analyze
flutter build apk --release
```

El APK firmado se genera en `build/app/outputs/flutter-apk/app-release.apk`. Si otro desarrollador clona el repositorio sin `android/key.properties`, Gradle recurre de forma segura a la firma de depuración hasta colocar el keystore oficial.
