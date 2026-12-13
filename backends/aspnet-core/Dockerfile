FROM mcr.microsoft.com/dotnet/sdk:10.0.404-alpine3.24 AS build
WORKDIR /app
COPY global.json ./
COPY src/OidcDemo.csproj src/packages.lock.json src/
RUN --mount=type=cache,target=/root/.nuget/packages dotnet restore src --locked-mode
COPY src ./src
RUN --mount=type=cache,target=/root/.nuget/packages dotnet publish src --no-restore -c Release -o /out

FROM mcr.microsoft.com/dotnet/aspnet:10.0.15-alpine3.24
WORKDIR /app
COPY --from=build /out .
ENV ASPNETCORE_HTTP_PORTS=8080
USER $APP_UID
EXPOSE 8080
HEALTHCHECK --interval=10s --timeout=3s --start-period=10s CMD wget -q -O /dev/null http://127.0.0.1:8080/api/health || exit 1
ENTRYPOINT ["dotnet", "OidcDemo.dll"]
