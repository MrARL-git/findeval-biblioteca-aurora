# Imagen multi-máquina: API remediada + cron como usuario dedicado (nunca root)
FROM python:3.12-slim

RUN useradd -r -s /usr/sbin/nologin aurora-api \
 && mkdir -p /var/lib/aurora/tmp /var/lib/aurora/informes /etc/aurora \
 && printf 'CORREOS = ["avisos@aurora.madrid"]\n' > /etc/aurora/extra.py \
 && chmod 644 /etc/aurora/extra.py \
 && chown -R aurora-api:aurora-api /var/lib/aurora

WORKDIR /app
COPY requirements.txt app.py config.py ./
COPY scripts ./scripts
RUN pip install --no-cache-dir -r requirements.txt

USER aurora-api
EXPOSE 5000
CMD ["gunicorn","--workers","2","--bind","0.0.0.0:5000","app:app"]
