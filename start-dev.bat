@echo off
TITLE AgroStats (Ganadero Smart) - Entorno de Desarrollo Local
color 0A

echo ============================================================================
echo   AGROSTATS - PLATAFORMA DE GESTION GANADERA (PROYECTO DE TESIS)
echo   Iniciando Servicios de Desarrollo Local...
echo ============================================================================
echo.

echo [1/3] Verificando variables de entorno...
if not exist .env (
    echo [INFO] Creando .env a partir de .env.example...
    copy .env.example .env >nul
)

echo [2/3] Levantando Base de Datos PostgreSQL con Docker Compose...
docker-compose up -d postgres_db

echo [3/3] Listo para desarrollo!
echo.
echo Para ejecutar el Backend (.NET 9):
echo    cd API\API
echo    dotnet run
echo.
echo Para ejecutar la Web (ASP.NET Core C#):
echo    cd "WEB Ganadero\WEB\WEB"
echo    dotnet run
echo.
echo Para ejecutar la App Movil (Flutter):
echo    cd app
echo    flutter run
echo.
echo ============================================================================
pause
