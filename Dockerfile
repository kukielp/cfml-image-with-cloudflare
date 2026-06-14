FROM lucee/lucee:7.1.0.181-SNAPSHOT-nginx-tomcat11.0-jre25-temurin-noble

# Seed reproducible Lucee config. Lucee watches its deploy folder and imports
# any .CFConfig.json found there into the server context on startup, then
# removes it. This is Lucee's native config-import channel.
COPY config/.CFConfig.json /opt/lucee/server/lucee-server/deploy/.CFConfig.json
