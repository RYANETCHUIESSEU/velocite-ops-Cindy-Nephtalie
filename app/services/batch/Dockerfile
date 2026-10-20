# Image Python fixée par version et digest pour garantir la reproductibilité.
ARG PYTHON_IMAGE=mirror.gcr.io/library/python:3.13.16-slim-trixie@sha256:70729b46c69b4f1e97c4822c1af3df53a1476cf5ddc6c087c0c10bc3a5678c2f

#Construction des dépendances Python.
FROM ${PYTHON_IMAGE} AS construction

# Désactive les vérifications et le cache inutiles de pip.
ENV PIP_DISABLE_PIP_VERSION_CHECK=1 PIP_NO_CACHE_DIR=1

# Crée un environnement virtuel Python isolé.
RUN python -m venv /opt/venv

# Copie uniquement les dépendances avant le code pour profiter du cache Docker.
COPY requirements.txt /tmp/requirements.txt
# Installe les dépendances en vérifiant leurs hashes, puis retire pip.
RUN /opt/venv/bin/pip install --require-hashes --only-binary=:all: \
        -r /tmp/requirements.txt \
 && /opt/venv/bin/pip uninstall -y -q pip

 # Deuxième étape : image finale légère et sécurisée.
FROM ${PYTHON_IMAGE}

# Version de l'application et métadonnées.
ARG APP_VERSION=1.0.0
LABEL org.opencontainers.image.title="velocite-batch" \
      org.opencontainers.image.version="${APP_VERSION}"

# Configuration de l'environnement Python.
ENV PATH=/opt/venv/bin:$PATH \
    PYTHONUNBUFFERED=1 \
    PYTHONDONTWRITEBYTECODE=1 \
    APP_VERSION=${APP_VERSION}

# Supprime pip de l'image finale et crée un utilisateur non privilégié.
RUN python -m pip uninstall -y -q pip \
 && useradd --system --uid 10001 --no-create-home --shell /usr/sbin/nologin velocite

 # Récupère les dépendances installées lors de la première étape.
COPY --from=construction /opt/venv /opt/venv

# Définit le dossier de travail de l'application.
WORKDIR /app

# Copie les fichiers Python nécessaires au batch.
COPY *.py ./

# Exécute l'application avec un utilisateur non-root.
USER 10001:10001

# Lance le programme batch.
ENTRYPOINT ["python", "/app/batch.py"]