FROM public.ecr.aws/docker/library/sonarqube:10-community

# Install additional plugins or dependencies if needed
# RUN apt-get update && apt-get install -y <package> && rm -rf /var/lib/apt/lists/*

# Expose SonarQube port
EXPOSE 9000

# Health check
HEALTHCHECK --interval=30s --timeout=10s --start-period=40s --retries=3 \
  CMD curl -f http://localhost:9000/api/system/status || exit 1

# SonarQube runs as the sonarscan user by default
# Entry point and cmd are defined in the base image
