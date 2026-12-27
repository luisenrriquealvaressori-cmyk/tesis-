FROM mcr.microsoft.com/dotnet/sdk:9.0 AS build
WORKDIR /src

COPY ["API/API/API.csproj", "API/API/"]
COPY ["WEB Ganadero/WEB/WEB/WEB.csproj", "WEB Ganadero/WEB/WEB/"]
RUN dotnet restore "WEB Ganadero/WEB/WEB/WEB.csproj"

COPY ["API/API/", "API/API/"]
COPY ["WEB Ganadero/WEB/WEB/", "WEB Ganadero/WEB/WEB/"]
RUN dotnet publish "WEB Ganadero/WEB/WEB/WEB.csproj" -c Release -o /app/publish /p:UseAppHost=false /p:ErrorOnDuplicatePublishOutputFiles=false

FROM mcr.microsoft.com/dotnet/aspnet:9.0 AS final
WORKDIR /app
COPY --from=build /app/publish .
ENV ASPNETCORE_ENVIRONMENT=Production
ENV PORT=8080
EXPOSE 8080
ENTRYPOINT ["sh", "-c", "ASPNETCORE_URLS=http://+:${PORT:-8080} exec dotnet WEB.dll"]
