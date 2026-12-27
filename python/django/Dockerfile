# Dockerfile (optimized)
# ---- Build Stage ----
FROM python:3.14-slim AS builder

# Set workdir
WORKDIR /app

# Install Poetry and export plugin
RUN pip install --no-cache-dir poetry==2.5.3 poetry-plugin-export

# App dependencies go in their own venv; Poetry stays on the system Python
RUN python -m venv /opt/venv
ENV PATH=/opt/venv/bin:$PATH

# Copy only dependency files first (for caching)
COPY pyproject.toml poetry.lock* ./

# Export dependencies to requirements.txt and install
RUN poetry export -f requirements.txt --without-hashes --only main -o requirements.txt
RUN /opt/venv/bin/pip install --no-cache-dir -r requirements.txt

# Copy the source code
COPY src ./src

# Collect static files (Django requirement)
RUN cd src && python manage.py collectstatic --noinput

# ---- Runtime Stage ----
FROM python:3.14-slim

WORKDIR /app

# Copy the virtualenv from builder
COPY --from=builder /opt/venv /opt/venv
ENV PATH=/opt/venv/bin:$PATH

# Copy source code and static files
COPY --from=builder /app/src ./src

# Set environment variables
ENV PYTHONUNBUFFERED=1
ENV DJANGO_SETTINGS_MODULE=django_demo.settings
ENV PYTHONPATH=/app/src

# Expose port
EXPOSE 8000

# Health check
HEALTHCHECK --interval=30s --timeout=3s --start-period=10s --retries=3 \
    CMD python -c "import urllib.request; urllib.request.urlopen('http://127.0.0.1:8000/health/')" || exit 1

# Run migrations and start Gunicorn
CMD ["sh", "-c", "cd src && python manage.py migrate --noinput && exec gunicorn --bind 0.0.0.0:8000 --workers 4 --timeout 60 --chdir /app/src django_demo.wsgi:application"]
