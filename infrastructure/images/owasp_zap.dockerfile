FROM zaproxy/zap-stable:latest

# Expose ZAP daemon API port
EXPOSE 8090

# Health check against the ZAP REST API
HEALTHCHECK --interval=15s --timeout=10s --start-period=45s --retries=10 \
  CMD curl -sf "http://localhost:8090/JSON/core/view/version/?apikey=zaplocal" | grep -q 'version' || exit 1

# Start ZAP in daemon mode, listening on all interfaces.
# API key and address filters are set at runtime via docker-compose.
ENTRYPOINT ["zap.sh"]

CMD ["-daemon", "-host", "0.0.0.0", "-port", "8090", \
    "-config", "api.addrs.addr.name=.*", \
    "-config", "api.addrs.addr.regex=true", \
    "-config", "api.key=zaplocal", \
    "-config", "scanner.threadPerHost=2"]
