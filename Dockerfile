# Official rocker/shiny image for BoxPlotR v2.2
FROM rocker/shiny:latest

RUN R -e "install.packages(c('beeswarm', 'vioplot', 'beanplot', 'RColorBrewer', 'readxl', 'sm', 'testthat', 'ggplot2', 'jsonlite'), repos='https://cloud.r-project.org/')"

# Remove default Shiny apps
RUN rm -rf /srv/shiny-server/*

# Copy the application files to the container (.dockerignore excludes private/dev files)
COPY . /srv/shiny-server/

# Ensure proper ownership
RUN chown -R shiny:shiny /srv/shiny-server/

# Expose the Shiny server port
EXPOSE 3838

# Container healthcheck for Docker / UGREEN NAS monitoring (uses Shiny Server's bundled Node; avoids burning R worker slots)
HEALTHCHECK --interval=15s --timeout=5s --start-period=15s --retries=4 \
    CMD /opt/shiny-server/ext/node/bin/node -e "fetch('http://127.0.0.1:3838/robots.txt').then(r=>process.exit(r.ok?0:1)).catch(()=>process.exit(1))"

# Run the Shiny server
CMD ["/usr/bin/shiny-server"]
