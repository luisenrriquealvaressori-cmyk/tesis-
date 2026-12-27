# syntax=docker/dockerfile:1
FROM mcr.microsoft.com/dotnet/sdk:9.0-alpine AS build
WORKDIR /src

# Copiar únicamente archivos de proyecto para maximizar caché de capas Docker
COPY ["API/API/API.csproj", "API/API/"]
COPY ["WEB Ganadero/WEB/WEB/WEB.csproj", "WEB Ganadero/WEB/WEB/"]
RUN --mount=type=cache,id=nuget-ganaderia,target=/root/.nuget/packages \
    dotnet restore "WEB Ganadero/WEB/WEB/WEB.csproj"

# Copiar código fuente y publicar sin restaurar ni generar PDBs
COPY ["API/API/", "API/API/"]
COPY ["WEB Ganadero/WEB/WEB/", "WEB Ganadero/WEB/WEB/"]
RUN --mount=type=cache,id=nuget-ganaderia,target=/root/.nuget/packages \
    dotnet publish "WEB Ganadero/WEB/WEB/WEB.csproj" \
    -c Release --no-restore -o /app/publish \
    /p:UseAppHost=false /p:DebugType=None /p:DebugSymbols=false \
    /p:ErrorOnDuplicatePublishOutputFiles=false

FROM mcr.microsoft.com/dotnet/aspnet:9.0-alpine AS final
RUN apk add --no-cache icu-libs tzdata
WORKDIR /app
COPY --from=build /app/publish .

ENV DOTNET_SYSTEM_GLOBALIZATION_INVARIANT=false \
    TZ=America/Managua \
    DOTNET_EnableDiagnostics=0 \
    DOTNET_gcServer=0 \
    DOTNET_GCHeapHardLimit=0x16000000 \
    ASPNETCORE_ENVIRONMENT=Production \
    PORT=8080

EXPOSE 8080
ENTRYPOINT ["sh", "-c", "ASPNETCORE_URLS=http://+:${PORT:-8080} exec dotnet WEB.dll"]
