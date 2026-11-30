# php-fpm-base

Agnostic, minimal PHP-FPM runtime base image with precompiled core and PECL extensions so downstream application builds pull ready-to-use extensions in seconds instead of compiling them on every deploy.

## What is included

Built on the official `php:8.4.28-fpm` image (multi-stage build — compilers and `-dev` headers stay out of the final image):

- **Core PHP extensions:** `pdo_mysql`, `mbstring`, `exif`, `pcntl`, `bcmath`, `gd` (with FreeType, JPEG, and WebP), `intl`, `zip`, `opcache`
- **PECL extensions:** `redis`, `opentelemetry`
- **Runtime packages:** `supervisor`, `default-mysql-client`, `curl`, `netcat-openbsd`, `whois`, plus only the shared libraries required by the compiled extensions
- **Directories:** `/var/www/.config/psysh`, `/var/log/supervisor`, and `/etc/supervisor/conf.d` owned by `www-data`

No application code, `php.ini` overrides, Supervisor configs, Composer, or Node.js are baked in — downstream images layer their own configuration on top.

## Usage

Pin a specific PHP version tag in your application's `Dockerfile`:

```dockerfile
FROM ghcr.io/<owner>/<repo>:8.4.28 AS base

COPY docker/php/opcache.ini /usr/local/etc/php/conf.d/opcache.ini
COPY docker/supervisor/supervisord.conf /etc/supervisor/supervisord.conf
```

Or pin an immutable commit tag (`:8.4.28-<short-sha>`) or digest for fully reproducible builds.

## Tags

Published automatically to GitHub Container Registry (`ghcr.io/<owner>/<repo>`):

| Tag | Meaning |
| --- | --- |
| `8.4.28` | Matches `ARG PHP_VERSION` in `Dockerfile` (recommended for downstream `FROM`) |
| `8.4` | Floating minor PHP release |
| `8.4.28-<sha>` | Immutable build pinned to a specific commit |
| `latest` | Latest build from `main` |

## Local build and verification

The `Dockerfile` validates at build time that every extension loads with zero startup warnings, GD has FreeType/JPEG/WebP support, and `php-fpm -t` passes:

```bash
docker build -t php-fpm-base .
docker run --rm php-fpm-base php -m
```

To test a different PHP patch version locally:

```bash
docker build --build-arg PHP_VERSION=8.4.28 -t php-fpm-base .
```

## Publishing

The GitHub Actions workflow (`.github/workflows/publish.yml`) runs on:

- Every push to `main` (builds and pushes to GHCR)
- Every pull request to `main` (builds and verifies without pushing)
- Weekly on Mondays at `04:00 UTC` (rebuilds without cache to pull upstream PHP and Debian security patches)
- Manual `workflow_dispatch`

After the first push to a public repository, set the GHCR package visibility to **Public** under GitHub **Packages → Package settings** so downstream hosts can pull it without registry credentials.
