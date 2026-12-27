# ==============================================================================
# STAGE 1: Build Stage
# ==============================================================================
FROM mcr.microsoft.com/dotnet/sdk:8.0 AS build

WORKDIR /src

# Copy csproj and restore dependencies (cached layer)
COPY *.csproj ./
RUN dotnet restore

# Copy everything else and build
COPY . ./
RUN dotnet publish -c Release -o /app/publish \
    --no-restore \
    --self-contained false

# ==============================================================================
# STAGE 2: Runtime Stage
# ==============================================================================
FROM mcr.microsoft.com/dotnet/aspnet:8.0-alpine

# Add metadata
LABEL maintainer="Firas Mosbahi"
LABEL description="Optimized gRPC application"

# Create non-root user
RUN addgroup -S dotnet && adduser -S dotnet -G dotnet

WORKDIR /app

# Copy published app from build stage
COPY --from=build /app/publish .

# Change ownership to non-root user
RUN chown -R dotnet:dotnet /app

# Switch to non-root user
USER dotnet

# 8080: gRPC (HTTP/2), 8081: health (HTTP/1); see appsettings.json
EXPOSE 8080 8081

# Health check
HEALTHCHECK --interval=30s --timeout=3s --start-period=10s --retries=3 \
  CMD wget --no-verbose --tries=1 --spider http://127.0.0.1:8081/health || exit 1

# Set environment variables
ENV DOTNET_RUNNING_IN_CONTAINER=true \
    DOTNET_EnableDiagnostics=0

# Run the application
ENTRYPOINT ["dotnet", "GrpcDemo.dll"]
