# ReliefLink database image: MySQL 8.4 with the ReliefLink schema and seed data.
# On first start with an empty volume, MySQL runs these scripts in order.
FROM mysql:8.4

LABEL org.opencontainers.image.title="ReliefLink database" \
      org.opencontainers.image.description="MySQL 8.4 with ReliefLink schema and seed data"

COPY --chmod=0644 schema.sql /docker-entrypoint-initdb.d/01-schema.sql
COPY --chmod=0644 seed.sql   /docker-entrypoint-initdb.d/02-seed.sql

EXPOSE 3306
