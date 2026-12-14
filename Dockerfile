FROM php:8.2-apache

# Install TLS CA bundle (for TiDB Cloud / managed MySQL) and PHP extensions
RUN apt-get update \
    && apt-get install -y --no-install-recommends ca-certificates libonig-dev \
    && docker-php-ext-install pdo_mysql mbstring \
    && a2enmod rewrite headers \
    && rm -rf /var/lib/apt/lists/*

# Enable .htaccess routing and disable directory listings
RUN printf '<Directory /var/www/html>\n\
    Options -Indexes +FollowSymLinks\n\
    AllowOverride All\n\
    Require all granted\n\
</Directory>\n' > /etc/apache2/conf-available/hisuesl.conf \
    && a2enconf hisuesl

# Production PHP tuning: real-time SSE streaming for Hisubot, Vietnam timezone, hardened errors
RUN printf 'output_buffering = Off\n\
zlib.output_compression = Off\n\
implicit_flush = On\n\
upload_max_filesize = 2M\n\
post_max_size = 4M\n\
expose_php = Off\n\
display_errors = Off\n\
log_errors = On\n\
date.timezone = Asia/Ho_Chi_Minh\n' > /usr/local/etc/php/conf.d/hisuesl.ini

WORKDIR /var/www/html
COPY backend/ /var/www/html/

# Remove dev/test artifacts and prepare writable uploads + cache directories
RUN rm -rf /var/www/html/.env /var/www/html/tests /var/www/html/dev_router.php /var/www/html/storage/tests \
    && mkdir -p /var/www/html/uploads/avatars /var/www/html/storage/cache \
    && chown -R www-data:www-data /var/www/html/uploads /var/www/html/storage

ENV PORT=10000
EXPOSE 10000

# Render injects $PORT at runtime; reconfigure Apache ports cleanly before starting
CMD ["sh", "-c", "sed -i \"s/^Listen .*/Listen ${PORT:-10000}/\" /etc/apache2/ports.conf && sed -i \"s/<VirtualHost \\*:[0-9]*>/<VirtualHost *:${PORT:-10000}>/\" /etc/apache2/sites-available/000-default.conf && exec apache2-foreground"]
