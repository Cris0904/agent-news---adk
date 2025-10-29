# Guía de Implementación Local - News Agent + Jarvis

## Paso a Paso Completo para Implementación Local

---

## 📋 Requisitos Previos

Antes de comenzar, asegúrate de tener instalado:

- **Python 3.11+** ([Descargar](https://www.python.org/downloads/))
- **Docker Desktop** ([Descargar](https://www.docker.com/products/docker-desktop))
- **Git** (opcional, para control de versiones)
- **Editor de código** (VS Code recomendado)

---

## 🚀 PASO 1: Preparación del Entorno (15 minutos)

### 1.1 Crear el directorio del proyecto

```bash
# Windows (PowerShell o CMD)
mkdir news-agent-adk
cd news-agent-adk

# Crear estructura de carpetas
mkdir src\news_agent
mkdir src\jarvis_agent
mkdir src\shared
mkdir config
mkdir scripts
mkdir data
mkdir logs
```

### 1.2 Crear archivos vacíos iniciales

```bash
# Windows
type nul > src\news_agent\__init__.py
type nul > src\jarvis_agent\__init__.py
type nul > src\shared\__init__.py
type nul > requirements.txt
type nul > .gitignore
```

### 1.3 Configurar .gitignore

Crear archivo `.gitignore`:

```
# Python
__pycache__/
*.py[cod]
*$py.class
*.so
.Python
venv/
env/
.env

# Logs
logs/*.log

# Data
data/*
!data/.gitkeep

# IDE
.vscode/
.idea/

# OS
.DS_Store
Thumbs.db
```

---

## 🗄️ PASO 2: Configurar PostgreSQL (10 minutos)

### 2.1 Crear docker-compose.yml

En la raíz del proyecto, crear `docker-compose.yml`:

```yaml
version: '3.8'

services:
  postgres:
    image: ankane/pgvector:latest
    container_name: news-agent-db
    environment:
      POSTGRES_USER: news_user
      POSTGRES_PASSWORD: news_password_local
      POSTGRES_DB: traffic_news_db
    ports:
      - "5432:5432"
    volumes:
      - postgres_data:/var/lib/postgresql/data
      - ./scripts/init_db.sql:/docker-entrypoint-initdb.d/init_db.sql
    healthcheck:
      test: ["CMD-SHELL", "pg_isready -U news_user -d traffic_news_db"]
      interval: 10s
      timeout: 5s
      retries: 5

  pgadmin:
    image: dpage/pgadmin4:latest
    container_name: news-agent-pgadmin
    environment:
      PGADMIN_DEFAULT_EMAIL: admin@local.dev
      PGADMIN_DEFAULT_PASSWORD: admin
    ports:
      - "5050:80"
    depends_on:
      - postgres

volumes:
  postgres_data:
```

### 2.2 Crear script de inicialización de BD

Crear `scripts/init_db.sql`:

```sql
-- Extensiones necesarias
CREATE EXTENSION IF NOT EXISTS vector;
CREATE EXTENSION IF NOT EXISTS "uuid-ossp";

-- Tabla principal de noticias
CREATE TABLE traffic_news (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    source VARCHAR(100) NOT NULL,
    raw_text TEXT NOT NULL,
    url TEXT,
    published_at TIMESTAMP WITH TIME ZONE,
    scraped_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),

    -- Clasificación
    category VARCHAR(50),
    zone VARCHAR(100),
    severity VARCHAR(20),
    entities JSONB,

    -- Embedding para búsqueda semántica
    embedding vector(384),

    -- Constraints
    CONSTRAINT valid_category CHECK (category IN ('accidente', 'cierre', 'congestion', 'metro', 'alerta', 'general')),
    CONSTRAINT valid_severity CHECK (severity IN ('low', 'medium', 'high', 'critical'))
);

-- Índices para optimizar búsquedas
CREATE INDEX idx_traffic_news_scraped_at ON traffic_news(scraped_at DESC);
CREATE INDEX idx_traffic_news_category ON traffic_news(category);
CREATE INDEX idx_traffic_news_zone ON traffic_news(zone);
CREATE INDEX idx_traffic_news_source ON traffic_news(source);

-- Índice vectorial para búsqueda semántica
CREATE INDEX idx_traffic_news_embedding ON traffic_news
USING ivfflat (embedding vector_cosine_ops)
WITH (lists = 100);

-- Vista para noticias recientes
CREATE VIEW recent_traffic_news AS
SELECT
    id, source, raw_text, category, zone, severity,
    published_at, scraped_at,
    CASE
        WHEN scraped_at > NOW() - INTERVAL '1 hour' THEN 'muy_reciente'
        WHEN scraped_at > NOW() - INTERVAL '3 hours' THEN 'reciente'
        WHEN scraped_at > NOW() - INTERVAL '12 hours' THEN 'moderado'
        ELSE 'antiguo'
    END as freshness
FROM traffic_news
WHERE scraped_at > NOW() - INTERVAL '24 hours'
ORDER BY scraped_at DESC;

-- Tabla de logs de ejecución
CREATE TABLE agent_execution_logs (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    agent_name VARCHAR(50) NOT NULL,
    execution_start TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
    execution_end TIMESTAMP WITH TIME ZONE,
    status VARCHAR(20),
    items_processed INTEGER DEFAULT 0,
    error_message TEXT,
    metadata JSONB
);

CREATE INDEX idx_agent_logs_start ON agent_execution_logs(execution_start DESC);

-- Usuario READ-ONLY para Jarvis
CREATE USER jarvis_readonly WITH PASSWORD 'jarvis_readonly_pass';
GRANT CONNECT ON DATABASE traffic_news_db TO jarvis_readonly;
GRANT USAGE ON SCHEMA public TO jarvis_readonly;
GRANT SELECT ON ALL TABLES IN SCHEMA public TO jarvis_readonly;
GRANT SELECT ON ALL SEQUENCES IN SCHEMA public TO jarvis_readonly;
ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT SELECT ON TABLES TO jarvis_readonly;
```

### 2.3 Iniciar PostgreSQL

```bash
docker-compose up -d postgres

# Verificar que está corriendo
docker ps

# Ver logs
docker logs news-agent-db
```

---

## 🔧 PASO 3: Configurar Python y Dependencias (10 minutos)

### 3.1 Crear entorno virtual

```bash
# Windows
python -m venv venv

# Activar entorno virtual
# PowerShell:
venv\Scripts\Activate.ps1
# CMD:
venv\Scripts\activate.bat
```

### 3.2 Crear requirements.txt

```txt
# Core Google ADK
google-generativeai==0.8.3
google-ai-generativelanguage==0.6.10

# Database
psycopg2-binary==2.9.9
pgvector==0.2.5
sqlalchemy==2.0.25

# Embeddings (local)
sentence-transformers==2.3.1
torch==2.1.2
numpy==1.26.3

# Scraping
feedparser==6.0.10
newsapi-python==0.2.7
beautifulsoup4==4.12.3
requests==2.31.0

# Scheduling
APScheduler==3.10.4

# Utilities
python-dotenv==1.0.0
pydantic==2.5.3
pydantic-settings==2.1.0
```

### 3.3 Instalar dependencias

```bash
pip install --upgrade pip
pip install -r requirements.txt
```

> ⚠️ **Nota**: La instalación de `torch` y `sentence-transformers` puede tomar varios minutos.

---

## 🔑 PASO 4: Configurar Variables de Entorno (5 minutos)

### 4.1 Crear config/.env

Crear `config/.env`:

```bash
# Database
DATABASE_URL=postgresql://news_user:news_password_local@localhost:5432/traffic_news_db
JARVIS_DATABASE_URL=postgresql://jarvis_readonly:jarvis_readonly_pass@localhost:5432/traffic_news_db

# Google Generative AI
# Obtener API Key en: https://makersuite.google.com/app/apikey
GOOGLE_API_KEY=TU_API_KEY_AQUI

# News Sources (Opcional)
# NEWSAPI_KEY=tu-newsapi-key
# TWITTER_BEARER_TOKEN=tu-twitter-token

# Scheduler
ETL_SCHEDULE_HOURS=3
TIMEZONE=America/Bogota

# Embeddings
EMBEDDING_MODEL=sentence-transformers/all-MiniLM-L6-v2

# Logging
LOG_LEVEL=INFO
LOG_FILE=logs/news_agent.log
```

### 4.2 Obtener Google API Key

1. Ve a [Google AI Studio](https://makersuite.google.com/app/apikey)
2. Inicia sesión con tu cuenta de Google
3. Click en "Create API Key"
4. Copia la API key
5. Pégala en `config/.env` en la variable `GOOGLE_API_KEY`

---

## 💻 PASO 5: Implementar Código Base (60 minutos)

### 5.1 Componentes Compartidos

#### src/shared/config.py

```python
import os
from dotenv import load_dotenv
from pydantic import BaseModel, Field
from typing import Optional

# Cargar .env
load_dotenv('config/.env')

class DatabaseConfig(BaseModel):
    url: str = Field(default_factory=lambda: os.getenv("DATABASE_URL"))
    jarvis_url: str = Field(default_factory=lambda: os.getenv("JARVIS_DATABASE_URL"))

class GoogleAIConfig(BaseModel):
    api_key: str = Field(default_factory=lambda: os.getenv("GOOGLE_API_KEY"))
    model: str = "gemini-2.0-flash-exp"
    temperature: float = 0.3
    max_tokens: int = 2048

class NewsSourcesConfig(BaseModel):
    newsapi_key: Optional[str] = Field(default_factory=lambda: os.getenv("NEWSAPI_KEY"))
    twitter_bearer_token: Optional[str] = Field(default_factory=lambda: os.getenv("TWITTER_BEARER_TOKEN"))
    google_news_enabled: bool = True

class SchedulerConfig(BaseModel):
    etl_schedule_hours: int = Field(default_factory=lambda: int(os.getenv("ETL_SCHEDULE_HOURS", "3")))
    timezone: str = Field(default_factory=lambda: os.getenv("TIMEZONE", "America/Bogota"))

class EmbeddingConfig(BaseModel):
    model: str = Field(default_factory=lambda: os.getenv("EMBEDDING_MODEL", "sentence-transformers/all-MiniLM-L6-v2"))
    dimensions: int = 384

class LoggingConfig(BaseModel):
    level: str = Field(default_factory=lambda: os.getenv("LOG_LEVEL", "INFO"))
    file: str = Field(default_factory=lambda: os.getenv("LOG_FILE", "logs/news_agent.log"))

class Config(BaseModel):
    database: DatabaseConfig = DatabaseConfig()
    google_ai: GoogleAIConfig = GoogleAIConfig()
    news_sources: NewsSourcesConfig = NewsSourcesConfig()
    scheduler: SchedulerConfig = SchedulerConfig()
    embedding: EmbeddingConfig = EmbeddingConfig()
    logging: LoggingConfig = LoggingConfig()

config = Config()
```

#### src/shared/database.py

```python
import os
from sqlalchemy import create_engine, event
from sqlalchemy.orm import sessionmaker, declarative_base
from sqlalchemy.pool import QueuePool
from contextlib import contextmanager
import logging

logger = logging.getLogger(__name__)
Base = declarative_base()

class DatabaseManager:
    def __init__(self, database_url: str, read_only: bool = False):
        self.database_url = database_url
        self.read_only = read_only

        self.engine = create_engine(
            database_url,
            poolclass=QueuePool,
            pool_size=5,
            max_overflow=10,
            pool_pre_ping=True,
            echo=False
        )

        self.SessionLocal = sessionmaker(
            autocommit=False,
            autoflush=False,
            bind=self.engine
        )

        if read_only:
            self._setup_read_only()

        logger.info(f"DatabaseManager inicializado ({'READ ONLY' if read_only else 'READ/WRITE'})")

    def _setup_read_only(self):
        @event.listens_for(self.engine, "connect")
        def set_readonly(dbapi_conn, connection_record):
            cursor = dbapi_conn.cursor()
            cursor.execute("SET default_transaction_read_only = ON;")
            cursor.close()

    @contextmanager
    def get_session(self):
        session = self.SessionLocal()
        try:
            yield session
            session.commit()
        except Exception as e:
            session.rollback()
            logger.error(f"Error en sesión de BD: {e}")
            raise
        finally:
            session.close()

    def init_db(self):
        Base.metadata.create_all(bind=self.engine)
        logger.info("Base de datos inicializada")

    def close(self):
        self.engine.dispose()
        logger.info("Conexión a BD cerrada")

_news_agent_db = None
_jarvis_db = None

def get_news_agent_db() -> DatabaseManager:
    global _news_agent_db
    if _news_agent_db is None:
        from .config import config
        _news_agent_db = DatabaseManager(config.database.url, read_only=False)
    return _news_agent_db

def get_jarvis_db() -> DatabaseManager:
    global _jarvis_db
    if _jarvis_db is None:
        from .config import config
        _jarvis_db = DatabaseManager(config.database.jarvis_url, read_only=True)
    return _jarvis_db
```

#### src/shared/models.py

```python
from sqlalchemy import Column, String, Text, DateTime, Integer
from sqlalchemy.dialects.postgresql import UUID, JSONB
from pgvector.sqlalchemy import Vector
from datetime import datetime
import uuid
from .database import Base

class TrafficNews(Base):
    __tablename__ = 'traffic_news'

    id = Column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    source = Column(String(100), nullable=False, index=True)
    raw_text = Column(Text, nullable=False)
    url = Column(Text)
    published_at = Column(DateTime(timezone=True))
    scraped_at = Column(DateTime(timezone=True), default=datetime.utcnow, index=True)

    category = Column(String(50), index=True)
    zone = Column(String(100), index=True)
    severity = Column(String(20))
    entities = Column(JSONB)

    embedding = Column(Vector(384))

    def __repr__(self):
        return f"<TrafficNews(id={self.id}, category={self.category}, zone={self.zone})>"

    def to_dict(self):
        return {
            'id': str(self.id),
            'source': self.source,
            'raw_text': self.raw_text,
            'url': self.url,
            'published_at': self.published_at.isoformat() if self.published_at else None,
            'scraped_at': self.scraped_at.isoformat(),
            'category': self.category,
            'zone': self.zone,
            'severity': self.severity,
            'entities': self.entities
        }

class AgentExecutionLog(Base):
    __tablename__ = 'agent_execution_logs'

    id = Column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    agent_name = Column(String(50), nullable=False)
    execution_start = Column(DateTime(timezone=True), default=datetime.utcnow, index=True)
    execution_end = Column(DateTime(timezone=True))
    status = Column(String(20))
    items_processed = Column(Integer, default=0)
    error_message = Column(Text)
    metadata = Column(JSONB)

    def __repr__(self):
        return f"<AgentExecutionLog(agent={self.agent_name}, status={self.status})>"
```

### 5.2 News Agent - Scrapers

#### src/news_agent/scrapers.py

Ver código completo en `PLAN_IMPLEMENTACION_NEWS_AGENT.md` líneas 655-834

> 💡 **Tip**: Copia el código completo del scraper desde el plan de implementación

### 5.3 News Agent - Embeddings

#### src/news_agent/embeddings.py

Ver código completo en `PLAN_IMPLEMENTACION_NEWS_AGENT.md` líneas 837-892

### 5.4 News Agent - Clasificador

#### src/news_agent/classifier.py

Ver código completo en `PLAN_IMPLEMENTACION_NEWS_AGENT.md` líneas 895-1012

### 5.5 News Agent - Pipeline ETL

#### src/news_agent/etl_pipeline.py

Ver código completo en `PLAN_IMPLEMENTACION_NEWS_AGENT.md` líneas 1017-1151

### 5.6 News Agent Principal

#### src/news_agent/agent.py

Ver código completo en `PLAN_IMPLEMENTACION_NEWS_AGENT.md` líneas 1155-1228

### 5.7 Scheduler

#### src/news_agent/scheduler.py

Ver código completo en `PLAN_IMPLEMENTACION_NEWS_AGENT.md` líneas 1237-1334

---

## 🤖 PASO 6: Implementar Jarvis (30 minutos)

### 6.1 Query Engine

#### src/jarvis_agent/query_engine.py

Ver código completo en `PLAN_IMPLEMENTACION_NEWS_AGENT.md` líneas 1389-1513

### 6.2 Jarvis Agent

#### src/jarvis_agent/agent.py

Ver código completo en `PLAN_IMPLEMENTACION_NEWS_AGENT.md` líneas 1517-1757

### 6.3 CLI de Jarvis

#### src/jarvis_agent/cli.py

Ver código completo en `PLAN_IMPLEMENTACION_NEWS_AGENT.md` líneas 1762-1806

---

## ✅ PASO 7: Testing y Verificación (15 minutos)

### 7.1 Script de testing

Crear `scripts/test.ps1` (PowerShell):

```powershell
# Test de conexión a BD
Write-Host "Test 1: Conexión a PostgreSQL..." -ForegroundColor Cyan
python -c "from src.shared.database import get_news_agent_db; db = get_news_agent_db(); db.engine.connect(); print('✓ Conexión exitosa')"

# Test de embeddings
Write-Host "`nTest 2: Generación de embeddings..." -ForegroundColor Cyan
python -c "from src.news_agent.embeddings import get_embedding_generator; gen = get_embedding_generator(); emb = gen.generate('Test'); print(f'✓ Embedding: {len(emb)} dims')"

# Test de scraper
Write-Host "`nTest 3: Scraper Google News..." -ForegroundColor Cyan
python -c "from src.news_agent.scrapers import GoogleNewsScraper; scraper = GoogleNewsScraper(); news = scraper.scrape(max_items=3); print(f'✓ Scraped: {len(news)} noticias')"

# Test clasificador
Write-Host "`nTest 4: Clasificador..." -ForegroundColor Cyan
python -c "from src.news_agent.classifier import get_classifier; clf = get_classifier(); result = clf.classify('Accidente en El Poblado'); print(f'✓ Clasificación: {result}')"

Write-Host "`n✅ Tests completados!" -ForegroundColor Green
```

### 7.2 Ejecutar tests

```bash
# PowerShell
.\scripts\test.ps1

# O manualmente:
python -c "from src.shared.database import get_news_agent_db; db = get_news_agent_db(); print('✓ Conexión OK')"
```

---

## 🚀 PASO 8: Ejecutar la Solución (5 minutos)

### 8.1 Ejecutar News Agent (Terminal 1)

```bash
# Activar entorno virtual
venv\Scripts\activate

# Ejecutar scheduler
python -m src.news_agent.scheduler
```

Verás algo como:

```
================================================================================
NEWS AGENT SCHEDULER - INICIANDO
================================================================================
Scheduler configurado: ejecución cada 3 horas
Ejecutando job inicial...
PASO 1: Scraping de fuentes
✓ 15 noticias obtenidas
PASO 2: Clasificación de noticias
✓ 15 noticias clasificadas
PASO 3: Generación de embeddings
✓ 15 embeddings generados
PASO 4: Almacenamiento en base de datos
✓ 15 noticias almacenadas
================================================================================
PIPELINE COMPLETADO: 15 noticias procesadas
================================================================================
Scheduler iniciado. Presiona Ctrl+C para detener.
```

### 8.2 Ejecutar Jarvis (Terminal 2)

```bash
# Activar entorno virtual
venv\Scripts\activate

# Ejecutar CLI de Jarvis
python -m src.jarvis_agent.cli
```

Interactúa con Jarvis:

```
================================================================================
JARVIS - Asistente de Tráfico y Movilidad en Medellín
================================================================================
Escribe 'salir' para terminar

Tú: ¿Qué noticias recientes hay?

Jarvis: He encontrado las siguientes noticias recientes de tráfico en Medellín:

1. **Accidente en Autopista Sur** (hace 2 horas)
   - Zona: Envigado
   - Severidad: Alta
   - Fuente: @sttmed

2. **Cierre temporal en El Poblado** (hace 3 horas)
   - Zona: El Poblado
   - Severidad: Media
   - Fuente: Google News

...

Tú: ¿Hay accidentes en El Poblado?

Jarvis: Sí, encontré información sobre un cierre temporal en la Av. El Poblado...
```

---

## 🎯 PASO 9: Verificar que Todo Funciona

### Checklist Final

- [ ] PostgreSQL corriendo (`docker ps` muestra `news-agent-db`)
- [ ] pgAdmin accesible en http://localhost:5050
- [ ] News Agent ejecutándose y procesando noticias
- [ ] Logs en `logs/news_agent.log` sin errores graves
- [ ] Jarvis CLI responde a preguntas
- [ ] Base de datos contiene registros en `traffic_news`

### Verificar datos en PostgreSQL

```sql
-- Conectarse a pgAdmin (localhost:5050)
-- Server: localhost, User: news_user, Password: news_password_local

-- Ver noticias recientes
SELECT
    source, category, zone, severity,
    LEFT(raw_text, 100) as preview,
    scraped_at
FROM traffic_news
ORDER BY scraped_at DESC
LIMIT 10;

-- Contar por categoría
SELECT category, COUNT(*)
FROM traffic_news
GROUP BY category;

-- Ver logs de ejecución
SELECT * FROM agent_execution_logs
ORDER BY execution_start DESC
LIMIT 5;
```

---

## 📊 Monitoreo y Mantenimiento

### Ver logs en tiempo real

```bash
# Windows PowerShell
Get-Content -Path logs\news_agent.log -Wait
```

### Detener servicios

```bash
# Detener News Agent: Ctrl+C en la terminal
# Detener PostgreSQL:
docker-compose down

# Detener solo Postgres pero mantener datos:
docker-compose stop postgres
```

### Reiniciar todo

```bash
# Iniciar PostgreSQL
docker-compose up -d postgres

# Ejecutar News Agent
python -m src.news_agent.scheduler
```

---

## 🐛 Solución de Problemas Comunes

### Error: "No module named 'src'"

**Solución**: Agregar el directorio raíz al PYTHONPATH

```bash
# Windows PowerShell
$env:PYTHONPATH = (Get-Location).Path

# O ejecutar desde la raíz del proyecto
cd C:\ruta\a\news-agent-adk
```

### Error: "psycopg2.OperationalError: could not connect"

**Solución**: Verificar que PostgreSQL está corriendo

```bash
docker ps
# Si no está corriendo:
docker-compose up -d postgres
```

### Error: "google.api_core.exceptions.InvalidArgument: API key not valid"

**Solución**: Verificar que la API key es correcta

1. Revisar `config/.env`
2. Obtener nueva API key en https://makersuite.google.com/app/apikey
3. Reiniciar el agente

### Error: Embeddings muy lentos

**Solución**: Primera vez descarga el modelo (1-2 GB)

- Espera a que termine la descarga
- El modelo se cachea para ejecuciones futuras

### No se encuentran noticias

**Posibles causas**:

1. Google News no tiene noticias recientes sobre Medellín
2. Rate limit de Google News
3. Problema de conexión a internet

**Solución**: Esperar y reintentarlo, o configurar más fuentes en `.env`

---

## 💰 Costos Estimados (Local)

| Concepto | Costo |
|----------|-------|
| PostgreSQL (Docker local) | $0 |
| Embeddings (sentence-transformers) | $0 |
| Google Gemini API (tier gratuito: 15 RPM) | $0.50/mes |
| **TOTAL** | **$0.50/mes** |

---

## 📈 Próximos Pasos (Mejoras Opcionales)

### Corto Plazo

- [ ] Agregar más fuentes de noticias (NewsAPI, Twitter)
- [ ] Crear dashboard web con Streamlit
- [ ] Agregar notificaciones por email/Telegram

### Mediano Plazo

- [ ] Implementar cache de embeddings
- [ ] Fine-tuning del clasificador
- [ ] Analytics de patrones de tráfico

### Largo Plazo

- [ ] Migrar a cloud (Neon.tech + VPS)
- [ ] Agregar predicción de tráfico
- [ ] Integración con Waze/Google Maps

---

## 📚 Recursos Adicionales

- [Google Generative AI Docs](https://ai.google.dev/tutorials/python_quickstart)
- [pgvector GitHub](https://github.com/pgvector/pgvector)
- [Sentence Transformers](https://www.sbert.net/)
- [APScheduler Docs](https://apscheduler.readthedocs.io/)

---

## ✅ Resumen Ejecutivo

### Lo que hiciste

1. **Infraestructura**: PostgreSQL + pgvector en Docker
2. **News Agent**: Scraping automático cada 3 horas
3. **Clasificación**: Gemini 2.0 Flash categoriza noticias
4. **Embeddings**: Búsqueda semántica con sentence-transformers
5. **Jarvis**: Agente conversacional con Google ADK
6. **Costo**: $0.50/mes (solo API de Google)

### Cómo funciona

```
[Cada 3h] News Agent
    └─> Scrape fuentes (Google News, NewsAPI, Twitter)
    └─> Clasifica con Gemini (categoría, zona, severidad)
    └─> Genera embeddings (sentence-transformers)
    └─> Almacena en PostgreSQL

[On-demand] Jarvis
    └─> Usuario hace pregunta
    └─> Búsqueda semántica en PostgreSQL (pgvector)
    └─> Síntesis con Gemini
    └─> Responde al usuario
```

### Comandos clave

```bash
# Iniciar infraestructura
docker-compose up -d postgres

# Ejecutar News Agent
python -m src.news_agent.scheduler

# Usar Jarvis
python -m src.jarvis_agent.cli

# Ver logs
Get-Content logs\news_agent.log -Wait
```

---

**¡Felicidades! Tu solución local está funcionando.** 🎉

Si tienes problemas, revisa la sección de "Solución de Problemas" o consulta los logs en `logs/news_agent.log`.
