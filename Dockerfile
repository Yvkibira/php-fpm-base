# syntax=docker/dockerfile:1.4
ARG PHP_VERSION=8.4.28

FROM php:${PHP_VERSION}-fpm AS ext-builder

ENV DEBIAN_FRONTEND=noninteractive

# Compile PHP core and PECL extensions in an isolated stage so gcc, make,
# autoconf, and -dev headers never land in the published runtime image.
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked \
    --mount=type=cache,target=/var/lib/apt/lists,sharing=locked \
    --mount=type=cache,target=/tmp/pear \
    apt-get update && apt-get install -y --no-install-recommends \
    libpng-dev libjpeg-dev libfreetype6-dev unzip \
    libonig-dev libxml2-dev libzip-dev libicu-dev libwebp-dev \
    gcc make autoconf \
 && docker-php-ext-configure gd --with-freetype --with-jpeg --with-webp \
 && docker-php-ext-install -j"$(nproc)" \
    pdo_mysql mbstring exif pcntl bcmath gd intl zip opcache \
 && pecl install redis opentelemetry \
 && docker-php-ext-enable redis opentelemetry

FROM php:${PHP_VERSION}-fpm AS runtime

ENV DEBIAN_FRONTEND=noninteractive

# Install only the runtime shared libraries required by the compiled extensions
# plus standard process and connectivity utilities.
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked \
    --mount=type=cache,target=/var/lib/apt/lists,sharing=locked \
    apt-get update && apt-get install -y --no-install-recommends \
    supervisor default-mysql-client curl netcat-openbsd whois \
    libfreetype6 libicu76 libjpeg62-turbo libonig5 libpng16-16t64 libwebp7 libzip5

COPY --from=ext-builder /usr/local/lib/php/extensions/ /usr/local/lib/php/extensions/
COPY --from=ext-builder /usr/local/etc/php/conf.d/ /usr/local/etc/php/conf.d/

# Fail the build immediately if any extension has a startup warning (e.g. a
# Debian shared-library soname bump), fails to load, or php-fpm config is invalid.
RUN set -eu; \
    startup_err="$(php -m 2>&1 >/dev/null)"; \
    if [ -n "$startup_err" ]; then echo "$startup_err" >&2; exit 1; fi; \
    php -r ' \
        $required = ["pdo_mysql", "mbstring", "exif", "pcntl", "bcmath", "gd", "intl", "zip", "Zend OPcache", "redis", "opentelemetry"]; \
        foreach ($required as $ext) { \
            if (! extension_loaded($ext)) { \
                fwrite(STDERR, "Missing PHP extension: {$ext}\n"); \
                exit(1); \
            } \
        } \
        foreach (["imagewebp", "imagecreatefromjpeg", "imageftbbox"] as $fn) { \
            if (! function_exists($fn)) { \
                fwrite(STDERR, "GD missing support: {$fn}\n"); \
                exit(1); \
            } \
        } \
    '; \
    php-fpm -t

# Prepare standard runtime directories for interactive shells (PsySH) and
# Supervisor without baking any application-specific configuration.
RUN mkdir -p /var/www/.config/psysh /var/log/supervisor /etc/supervisor/conf.d \
 && chown -R www-data:www-data /var/www /var/log/supervisor

WORKDIR /var/www/html

CMD ["php-fpm"]
