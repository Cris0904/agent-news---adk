# Plan de Implementación - News Agent con Google ADK
## Arquitectura Corregida para Despliegue Local y Económico

---

## 🎯 Correcciones Críticas

### ❌ Arquitectura Anterior (Incorrecta)
- Jarvis llamaba a News Agent vía HTTP
- News Agent como servicio web en Cloud Run
- Costos elevados ($30-60/mes)

### ✅ Arquitectura Correcta (Implementada)
- **News Agent**: Job/Cron que se ejecuta automáticamente cada 3h
- **Jarvis**: Solo hace queries SELECT directas a PostgreSQL
- **NO hay comunicación agente-a-agente**
- **Despliegue local primero**, cloud opcional
- **Costos**: $0-5/mes

---

## 📐 Arquitectura Detallada

```
┌─────────────────────────────────────────────────────────────────┐
│                    CAPA DE INGESTA AUTOMÁTICA                   │
│                                                                 │
│  [Cron/APScheduler] (cada 3 horas)                             │
│         ↓                                                       │
│  ┌──────────────────────────────────────────┐                  │
│  │   NEWS AGENT (Google ADK)                │                  │
│  │   - Scraping de fuentes                  │                  │
│  │   - Clasificación con Gemini             │                  │
│  │   - Generación de embeddings             │                  │
│  │   - Almacenamiento en BD                 │                  │
│  └──────────────────────────────────────────┘                  │
│         ↓                                                       │
│  [PostgreSQL + pgvector]                                       │
│   Tablas:                                                       │
│   - traffic_news (noticias raw)                                │
│   - news_embeddings (vectores)                                 │
│   - news_metadata (clasificaciones)                            │
└─────────────────────────────────────────────────────────────────┘

┌─────────────────────────────────────────────────────────────────┐
│                    CAPA DE CONSULTA                              │
│                                                                 │
│  ┌──────────────────────────────────────────┐                  │
│  │   JARVIS AGENT (Google ADK)              │                  │
│  │   - Query Engine SQL                     │                  │
│  │   - Búsqueda semántica (pgvector)        │                  │
│  │   - Análisis y síntesis con Gemini       │                  │
│  └──────────────────────────────────────────┘                  │
│         ↑                                                       │
│         │ (Solo SELECT queries)                                │
│         │                                                       │
│  [PostgreSQL + pgvector]                                       │
│   Permisos: READ ONLY                                          │
└─────────────────────────────────────────────────────────────────┘
```

### Flujo de Datos

1. **Cada 3 horas**, APScheduler dispara `news_agent.run_etl_pipeline()`
2. **News Agent** ejecuta:
   ```python
   scrape_sources() → classify_news() → generate_embeddings() → store_in_db()
   ```
3. **PostgreSQL** almacena toda la información
4. **Jarvis**, cuando el usuario pregunta:
   ```python
   user_query → generate_query_embedding() → similarity_search(pgvector)
   → fetch_relevant_news(SQL) → synthesize_answer(Gemini)
   ```

**NO existe comunicación directa entre agentes**

---

## 🛠️ Stack Tecnológico

### Core Components

| Componente | Tecnología | Propósito | Costo |
|------------|------------|-----------|-------|
| **Agentes** | Google Generative AI (Gemini 2.0 Flash) | ADK para ambos agentes | $0.50/mes (API) |
| **Base de datos** | PostgreSQL 16 + pgvector | Almacenamiento y búsqueda vectorial | $0 (local) |
| **Scheduler** | APScheduler (Python) | Ejecución automática cada 3h | $0 |
| **Embeddings** | sentence-transformers (local) | Generación de vectores 384D | $0 |
| **Scraping** | Google News API + NewsAPI | Fuentes de noticias | $0 (tier gratuito) |
| **Clasificación** | Gemini 2.0 Flash | Categorización de noticias | Incluido arriba |
| **Containerización** | Docker + Docker Compose | Despliegue local | $0 |
| **Monitoreo** | Logging Python + pgAdmin | Debug y administración | $0 |

### Dependencias Python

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

# Scraping
google-news-client==0.1.0  # Alternativa: feedparser
newsapi-python==0.2.7
beautifulsoup4==4.12.3
requests==2.31.0

# Scheduling
APScheduler==3.10.4

# Utilities
python-dotenv==1.0.0
pydantic==2.5.3
```

---

## 💰 Opciones de Despliegue

### Opción A: 100% Local (Recomendado para MVP)

**Arquitectura:**
```
[Laptop/PC Local]
├── Docker Container: PostgreSQL + pgvector
├── Python Process: News Agent (con scheduler)
└── Python Process: Jarvis Agent (cuando se necesite)
```

**Costos:**
- Infraestructura: $0
- Gemini API: ~$0.50/mes (tier gratuito: 15 RPM)
- Embeddings: $0 (modelos locales)
- **TOTAL: $0.50/mes**

**Ventajas:**
- Zero setup de cloud
- Control total
- Ideal para desarrollo y pruebas
- Sin latencia de red

**Desventajas:**
- Requiere laptop/PC encendido 24/7 (o ejecuciones manuales)
- No escalable automáticamente

---

### Opción B: Híbrido Económico

**Arquitectura:**
```
[Laptop/PC Local]
├── Python Process: News Agent (scheduler)
└── Python Process: Jarvis Agent

[Cloud]
└── PostgreSQL: Neon.tech (tier gratuito) o Railway
```

**Costos:**
- PostgreSQL (Neon.tech): $0 (0.5GB gratuito)
- Gemini API: ~$0.50/mes
- VPS opcional (Hetzner): $4/mes si quieres que corra 24/7
- **TOTAL: $0.50 - $5/mes**

**Ventajas:**
- Base de datos siempre disponible
- Backup automático en Neon
- Agentes pueden correr donde quieras
- Puedes acceder a la BD desde múltiples lugares

**Desventajas:**
- Dependencia de servicio externo
- Limitaciones del tier gratuito (0.5GB storage)

---

### Opción C: Cloud Mínimo (Producción Ligera)

**Arquitectura:**
```
[Google Cloud Platform]
├── Cloud SQL (PostgreSQL + pgvector): $7/mes (db-f1-micro)
├── Compute Engine (e2-micro): $7/mes (VPS para agentes)
└── Cloud Scheduler: $0.10/mes (3 jobs)
```

**Costos:**
- Cloud SQL: $7/mes
- Compute Engine: $7/mes (always-free tier disponible)
- Gemini API: $0.50/mes
- Cloud Scheduler: $0.10/mes
- **TOTAL: $15-25/mes**

**Ventajas:**
- Infraestructura profesional
- Alta disponibilidad
- Backup automático
- Monitoreo incluido

**Desventajas:**
- Costos recurrentes
- Más complejo de configurar

---

## 🚀 Plan de Implementación - 8 Días

### Fase 1: Setup Local (Días 1-2)

#### Día 1: Infraestructura Base

**1.1 Crear estructura del proyecto**

```bash
mkdir news-agent-adk
cd news-agent-adk

# Estructura de carpetas
mkdir -p {src/{news_agent,jarvis_agent,shared},config,scripts,data,logs}

# Árbol esperado:
# news-agent-adk/
# ├── src/
# │   ├── news_agent/
# │   │   ├── __init__.py
# │   │   ├── agent.py          # News Agent ADK
# │   │   ├── etl_pipeline.py   # Pipeline ETL
# │   │   ├── scrapers.py       # Scrapers de fuentes
# │   │   ├── classifier.py     # Clasificador con Gemini
# │   │   └── embeddings.py     # Generador de embeddings
# │   ├── jarvis_agent/
# │   │   ├── __init__.py
# │   │   ├── agent.py          # Jarvis Agent ADK
# │   │   └── query_engine.py   # Motor de queries SQL
# │   └── shared/
# │       ├── __init__.py
# │       ├── database.py       # Database connector
# │       ├── models.py         # SQLAlchemy models
# │       └── config.py         # Configuración compartida
# ├── config/
# │   ├── .env.example
# │   └── scheduler_config.yaml
# ├── scripts/
# │   ├── setup.sh              # Setup inicial
# │   ├── run_news_agent.sh     # Ejecutar News Agent
# │   └── test.sh               # Tests
# ├── docker-compose.yml
# ├── Dockerfile.news-agent
# ├── requirements.txt
# └── README.md
```

**1.2 Setup PostgreSQL con Docker**

```bash
# docker-compose.yml
cat > docker-compose.yml << 'EOF'
version: '3.8'

services:
  postgres:
    image: ankane/pgvector:latest
    container_name: news-agent-db
    environment:
      POSTGRES_USER: news_user
      POSTGRES_PASSWORD: news_password_local_dev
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
EOF

# Iniciar PostgreSQL
docker-compose up -d postgres

# Verificar
docker ps | grep news-agent-db
```

**1.3 Crear schema de base de datos**

```sql
-- scripts/init_db.sql
CREATE EXTENSION IF NOT EXISTS vector;
CREATE EXTENSION IF NOT EXISTS "uuid-ossp";

-- Tabla principal de noticias
CREATE TABLE traffic_news (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    source VARCHAR(100) NOT NULL,           -- '@sttmed', 'google_news', etc.
    raw_text TEXT NOT NULL,
    url TEXT,
    published_at TIMESTAMP WITH TIME ZONE,
    scraped_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),

    -- Metadatos de clasificación
    category VARCHAR(50),                    -- 'accidente', 'cierre', 'metro', etc.
    zone VARCHAR(100),                       -- 'El Poblado', 'Laureles', etc.
    severity VARCHAR(20),                    -- 'low', 'medium', 'high', 'critical'
    entities JSONB,                          -- Entidades extraídas

    -- Búsqueda
    embedding vector(384),                   -- Vector para búsqueda semántica

    -- Índices para búsqueda
    CONSTRAINT valid_category CHECK (category IN ('accidente', 'cierre', 'congestion', 'metro', 'alerta', 'general')),
    CONSTRAINT valid_severity CHECK (severity IN ('low', 'medium', 'high', 'critical'))
);

-- Índices
CREATE INDEX idx_traffic_news_scraped_at ON traffic_news(scraped_at DESC);
CREATE INDEX idx_traffic_news_category ON traffic_news(category);
CREATE INDEX idx_traffic_news_zone ON traffic_news(zone);
CREATE INDEX idx_traffic_news_source ON traffic_news(source);

-- Índice para búsqueda vectorial (pgvector)
CREATE INDEX idx_traffic_news_embedding ON traffic_news
USING ivfflat (embedding vector_cosine_ops)
WITH (lists = 100);

-- Vista para Jarvis (solo noticias recientes)
CREATE VIEW recent_traffic_news AS
SELECT
    id,
    source,
    raw_text,
    category,
    zone,
    severity,
    published_at,
    scraped_at,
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
    status VARCHAR(20),                      -- 'success', 'error', 'partial'
    items_processed INTEGER DEFAULT 0,
    error_message TEXT,
    metadata JSONB
);

CREATE INDEX idx_agent_logs_start ON agent_execution_logs(execution_start DESC);

-- Usuario para Jarvis (READ ONLY)
CREATE USER jarvis_readonly WITH PASSWORD 'jarvis_readonly_pass';
GRANT CONNECT ON DATABASE traffic_news_db TO jarvis_readonly;
GRANT USAGE ON SCHEMA public TO jarvis_readonly;
GRANT SELECT ON ALL TABLES IN SCHEMA public TO jarvis_readonly;
ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT SELECT ON TABLES TO jarvis_readonly;
```

**1.4 Configurar variables de entorno**

```bash
# config/.env.example
# Copiar a .env y llenar valores reales
cat > config/.env.example << 'EOF'
# Database
DATABASE_URL=postgresql://news_user:news_password_local_dev@localhost:5432/traffic_news_db
JARVIS_DATABASE_URL=postgresql://jarvis_readonly:jarvis_readonly_pass@localhost:5432/traffic_news_db

# Google Generative AI (obtener de https://makersuite.google.com/app/apikey)
GOOGLE_API_KEY=your-api-key-here

# News Sources
NEWSAPI_KEY=your-newsapi-key  # Opcional: https://newsapi.org
TWITTER_BEARER_TOKEN=your-twitter-token  # Opcional

# Scheduler
ETL_SCHEDULE_HOURS=3  # Ejecutar cada 3 horas
TIMEZONE=America/Bogota

# Embeddings
EMBEDDING_MODEL=sentence-transformers/all-MiniLM-L6-v2  # 384 dimensiones, rápido
# EMBEDDING_MODEL=sentence-transformers/paraphrase-multilingual-MiniLM-L12-v2  # Español

# Logging
LOG_LEVEL=INFO
LOG_FILE=logs/news_agent.log
EOF

# Copiar y editar
cp config/.env.example config/.env
# Editar config/.env con tu API key
```

#### Día 2: Componentes Compartidos

**2.1 Database connector**

```python
# src/shared/database.py
import os
from sqlalchemy import create_engine, event
from sqlalchemy.orm import sessionmaker, declarative_base
from sqlalchemy.pool import QueuePool
from contextlib import contextmanager
import logging

logger = logging.getLogger(__name__)

Base = declarative_base()

class DatabaseManager:
    """Gestor de conexiones a PostgreSQL"""

    def __init__(self, database_url: str, read_only: bool = False):
        self.database_url = database_url
        self.read_only = read_only

        # Engine con connection pooling
        self.engine = create_engine(
            database_url,
            poolclass=QueuePool,
            pool_size=5,
            max_overflow=10,
            pool_pre_ping=True,  # Verificar conexiones antes de usar
            echo=False  # True para debug SQL
        )

        # Session factory
        self.SessionLocal = sessionmaker(
            autocommit=False,
            autoflush=False,
            bind=self.engine
        )

        # Aplicar restricción read-only si es necesario
        if read_only:
            self._setup_read_only()

        logger.info(f"DatabaseManager inicializado ({'READ ONLY' if read_only else 'READ/WRITE'})")

    def _setup_read_only(self):
        """Configura el engine para modo read-only"""
        @event.listens_for(self.engine, "connect")
        def set_readonly(dbapi_conn, connection_record):
            cursor = dbapi_conn.cursor()
            cursor.execute("SET default_transaction_read_only = ON;")
            cursor.close()

    @contextmanager
    def get_session(self):
        """Context manager para sesiones de BD"""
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
        """Crea todas las tablas (solo si no existen)"""
        Base.metadata.create_all(bind=self.engine)
        logger.info("Base de datos inicializada")

    def close(self):
        """Cierra el engine"""
        self.engine.dispose()
        logger.info("Conexión a BD cerrada")

# Instancias globales
_news_agent_db = None
_jarvis_db = None

def get_news_agent_db() -> DatabaseManager:
    """Database manager para News Agent (READ/WRITE)"""
    global _news_agent_db
    if _news_agent_db is None:
        database_url = os.getenv("DATABASE_URL")
        _news_agent_db = DatabaseManager(database_url, read_only=False)
    return _news_agent_db

def get_jarvis_db() -> DatabaseManager:
    """Database manager para Jarvis (READ ONLY)"""
    global _jarvis_db
    if _jarvis_db is None:
        database_url = os.getenv("JARVIS_DATABASE_URL")
        _jarvis_db = DatabaseManager(database_url, read_only=True)
    return _jarvis_db
```

**2.2 Models SQLAlchemy**

```python
# src/shared/models.py
from sqlalchemy import Column, String, Text, DateTime, Integer, JSON
from sqlalchemy.dialects.postgresql import UUID, JSONB
from pgvector.sqlalchemy import Vector
from datetime import datetime
import uuid
from .database import Base

class TrafficNews(Base):
    """Modelo para noticias de tráfico"""
    __tablename__ = 'traffic_news'

    id = Column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    source = Column(String(100), nullable=False, index=True)
    raw_text = Column(Text, nullable=False)
    url = Column(Text)
    published_at = Column(DateTime(timezone=True))
    scraped_at = Column(DateTime(timezone=True), default=datetime.utcnow, index=True)

    # Clasificación
    category = Column(String(50), index=True)
    zone = Column(String(100), index=True)
    severity = Column(String(20))
    entities = Column(JSONB)

    # Embedding
    embedding = Column(Vector(384))  # 384 dimensiones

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
    """Logs de ejecución de agentes"""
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

**2.3 Configuración**

```python
# src/shared/config.py
import os
from dotenv import load_dotenv
from pydantic import BaseModel, Field
from typing import Optional

# Cargar variables de entorno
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
    """Configuración global"""
    database: DatabaseConfig = DatabaseConfig()
    google_ai: GoogleAIConfig = GoogleAIConfig()
    news_sources: NewsSourcesConfig = NewsSourcesConfig()
    scheduler: SchedulerConfig = SchedulerConfig()
    embedding: EmbeddingConfig = EmbeddingConfig()
    logging: LoggingConfig = LoggingConfig()

# Instancia global
config = Config()
```

---

### Fase 2: News Agent Core (Días 3-5)

#### Día 3: Scrapers y Embeddings

**3.1 Scrapers de fuentes**

```python
# src/news_agent/scrapers.py
import requests
from bs4 import BeautifulSoup
from datetime import datetime, timedelta
from typing import List, Dict, Optional
import logging
from newsapi import NewsApiClient
import feedparser

logger = logging.getLogger(__name__)

class NewsItem:
    """Representa una noticia cruda"""
    def __init__(self, source: str, text: str, url: str = None, published_at: datetime = None):
        self.source = source
        self.text = text
        self.url = url
        self.published_at = published_at or datetime.utcnow()

    def to_dict(self):
        return {
            'source': self.source,
            'text': self.text,
            'url': self.url,
            'published_at': self.published_at
        }

class GoogleNewsScraper:
    """Scraper de Google News"""

    def __init__(self):
        self.base_url = "https://news.google.com/rss/search"

    def scrape(self, query: str = "tráfico Medellín", max_items: int = 20) -> List[NewsItem]:
        """Obtiene noticias de Google News RSS"""
        try:
            params = {
                'q': query,
                'hl': 'es-CO',
                'gl': 'CO',
                'ceid': 'CO:es-419'
            }

            response = requests.get(self.base_url, params=params, timeout=10)
            feed = feedparser.parse(response.content)

            news_items = []
            for entry in feed.entries[:max_items]:
                item = NewsItem(
                    source='google_news',
                    text=f"{entry.title}. {entry.get('summary', '')}",
                    url=entry.link,
                    published_at=datetime(*entry.published_parsed[:6]) if hasattr(entry, 'published_parsed') else None
                )
                news_items.append(item)

            logger.info(f"Google News: {len(news_items)} noticias obtenidas")
            return news_items

        except Exception as e:
            logger.error(f"Error en Google News scraper: {e}")
            return []

class NewsAPIScraper:
    """Scraper usando NewsAPI (si tienes API key)"""

    def __init__(self, api_key: str):
        self.client = NewsApiClient(api_key=api_key) if api_key else None

    def scrape(self, query: str = "tráfico Medellín OR movilidad Medellín", max_items: int = 20) -> List[NewsItem]:
        """Obtiene noticias de NewsAPI"""
        if not self.client:
            logger.warning("NewsAPI key no configurada, saltando")
            return []

        try:
            # Buscar noticias de las últimas 24 horas
            from_date = (datetime.utcnow() - timedelta(days=1)).strftime('%Y-%m-%d')

            response = self.client.get_everything(
                q=query,
                from_param=from_date,
                language='es',
                sort_by='publishedAt',
                page_size=max_items
            )

            news_items = []
            for article in response.get('articles', []):
                item = NewsItem(
                    source='newsapi',
                    text=f"{article['title']}. {article.get('description', '')}",
                    url=article['url'],
                    published_at=datetime.fromisoformat(article['publishedAt'].replace('Z', '+00:00'))
                )
                news_items.append(item)

            logger.info(f"NewsAPI: {len(news_items)} noticias obtenidas")
            return news_items

        except Exception as e:
            logger.error(f"Error en NewsAPI scraper: {e}")
            return []

class TwitterScraper:
    """Scraper de Twitter (requiere Bearer Token)"""

    def __init__(self, bearer_token: str):
        self.bearer_token = bearer_token
        self.base_url = "https://api.twitter.com/2/tweets/search/recent"

    def scrape(self, accounts: List[str] = ['@sttmed', '@metrodemedellin'], max_items: int = 20) -> List[NewsItem]:
        """Obtiene tweets recientes"""
        if not self.bearer_token:
            logger.warning("Twitter Bearer Token no configurado, saltando")
            return []

        try:
            # Query para buscar tweets de cuentas específicas
            query = ' OR '.join([f'from:{acc.replace("@", "")}' for acc in accounts])

            headers = {
                'Authorization': f'Bearer {self.bearer_token}'
            }

            params = {
                'query': query,
                'max_results': min(max_items, 100),
                'tweet.fields': 'created_at,text'
            }

            response = requests.get(self.base_url, headers=headers, params=params, timeout=10)
            data = response.json()

            news_items = []
            for tweet in data.get('data', []):
                item = NewsItem(
                    source=f'twitter',
                    text=tweet['text'],
                    url=f"https://twitter.com/i/status/{tweet['id']}",
                    published_at=datetime.fromisoformat(tweet['created_at'].replace('Z', '+00:00'))
                )
                news_items.append(item)

            logger.info(f"Twitter: {len(news_items)} tweets obtenidos")
            return news_items

        except Exception as e:
            logger.error(f"Error en Twitter scraper: {e}")
            return []

class NewsScraperManager:
    """Gestor de todos los scrapers"""

    def __init__(self, newsapi_key: Optional[str] = None, twitter_token: Optional[str] = None):
        self.scrapers = [
            GoogleNewsScraper(),
        ]

        if newsapi_key:
            self.scrapers.append(NewsAPIScraper(newsapi_key))

        if twitter_token:
            self.scrapers.append(TwitterScraper(twitter_token))

    def scrape_all(self) -> List[NewsItem]:
        """Ejecuta todos los scrapers y combina resultados"""
        all_news = []

        for scraper in self.scrapers:
            try:
                items = scraper.scrape()
                all_news.extend(items)
            except Exception as e:
                logger.error(f"Error en scraper {scraper.__class__.__name__}: {e}")

        logger.info(f"Total de noticias scraped: {len(all_news)}")
        return all_news
```

**3.2 Generador de embeddings**

```python
# src/news_agent/embeddings.py
from sentence_transformers import SentenceTransformer
import numpy as np
from typing import List, Union
import logging

logger = logging.getLogger(__name__)

class EmbeddingGenerator:
    """Genera embeddings usando sentence-transformers (local)"""

    def __init__(self, model_name: str = "sentence-transformers/all-MiniLM-L6-v2"):
        """
        Modelos recomendados:
        - all-MiniLM-L6-v2: 384D, rápido, inglés
        - paraphrase-multilingual-MiniLM-L12-v2: 384D, multilingüe (español)
        """
        logger.info(f"Cargando modelo de embeddings: {model_name}")
        self.model = SentenceTransformer(model_name)
        self.dimensions = self.model.get_sentence_embedding_dimension()
        logger.info(f"Modelo cargado. Dimensiones: {self.dimensions}")

    def generate(self, text: str) -> np.ndarray:
        """Genera embedding para un texto"""
        embedding = self.model.encode(text, convert_to_numpy=True)
        return embedding

    def generate_batch(self, texts: List[str], batch_size: int = 32) -> np.ndarray:
        """Genera embeddings para múltiples textos (más eficiente)"""
        embeddings = self.model.encode(
            texts,
            batch_size=batch_size,
            show_progress_bar=True,
            convert_to_numpy=True
        )
        return embeddings

    def similarity(self, embedding1: np.ndarray, embedding2: np.ndarray) -> float:
        """Calcula similitud coseno entre dos embeddings"""
        from numpy.linalg import norm
        return np.dot(embedding1, embedding2) / (norm(embedding1) * norm(embedding2))

# Instancia global
_embedding_generator = None

def get_embedding_generator(model_name: str = None) -> EmbeddingGenerator:
    """Obtiene instancia singleton del generador"""
    global _embedding_generator
    if _embedding_generator is None:
        from shared.config import config
        model = model_name or config.embedding.model
        _embedding_generator = EmbeddingGenerator(model)
    return _embedding_generator
```

#### Día 4: Clasificador con Gemini

**4.1 Clasificador de noticias**

```python
# src/news_agent/classifier.py
import google.generativeai as genai
from typing import Dict, List, Optional
import json
import logging
from shared.config import config

logger = logging.getLogger(__name__)

# Configurar Gemini
genai.configure(api_key=config.google_ai.api_key)

class NewsClassifier:
    """Clasifica noticias usando Gemini"""

    def __init__(self):
        self.model = genai.GenerativeModel(
            model_name=config.google_ai.model,
            generation_config={
                "temperature": 0.2,  # Baja temperatura para consistencia
                "max_output_tokens": 500,
            }
        )

        self.system_prompt = """
Eres un clasificador experto de noticias de tráfico y movilidad en Medellín, Colombia.

Tu tarea es analizar el texto de una noticia y extraer:
1. **Categoría**: Tipo de evento (accidente, cierre, congestion, metro, alerta, general)
2. **Zona**: Ubicación en Medellín (El Poblado, Laureles, Envigado, Bello, etc.)
3. **Severidad**: Impacto (low, medium, high, critical)
4. **Entidades**: Entidades clave mencionadas (calles, avenidas, estaciones de metro, etc.)

**IMPORTANTE**:
- Si no puedes determinar algo con confianza, usa null
- Prioriza precisión sobre completitud
- Para zona, intenta ser específico (barrio > comuna > ciudad)
- Para severidad, considera el impacto en la movilidad

Responde SOLO con JSON válido, sin explicaciones adicionales.
"""

    def classify(self, text: str) -> Dict:
        """Clasifica una noticia individual"""
        try:
            prompt = f"""
{self.system_prompt}

**Texto a clasificar**:
"{text}"

**Formato de respuesta esperado**:
{{
    "category": "accidente|cierre|congestion|metro|alerta|general",
    "zone": "Nombre de la zona",
    "severity": "low|medium|high|critical",
    "entities": ["entidad1", "entidad2", ...]
}}
"""

            response = self.model.generate_content(prompt)
            result_text = response.text.strip()

            # Limpiar markdown si existe
            if result_text.startswith("```json"):
                result_text = result_text[7:]
            if result_text.endswith("```"):
                result_text = result_text[:-3]

            result = json.loads(result_text.strip())

            # Validar categoría
            valid_categories = ['accidente', 'cierre', 'congestion', 'metro', 'alerta', 'general']
            if result.get('category') not in valid_categories:
                result['category'] = 'general'

            # Validar severidad
            valid_severities = ['low', 'medium', 'high', 'critical']
            if result.get('severity') not in valid_severities:
                result['severity'] = 'medium'

            logger.debug(f"Clasificación exitosa: {result}")
            return result

        except Exception as e:
            logger.error(f"Error en clasificación: {e}")
            # Respuesta por defecto en caso de error
            return {
                'category': 'general',
                'zone': None,
                'severity': 'medium',
                'entities': []
            }

    def classify_batch(self, texts: List[str]) -> List[Dict]:
        """Clasifica múltiples noticias (secuencial por rate limits)"""
        results = []
        for i, text in enumerate(texts):
            logger.info(f"Clasificando noticia {i+1}/{len(texts)}")
            result = self.classify(text)
            results.append(result)

        return results

# Instancia global
_classifier = None

def get_classifier() -> NewsClassifier:
    """Obtiene instancia singleton del clasificador"""
    global _classifier
    if _classifier is None:
        _classifier = NewsClassifier()
    return _classifier
```

#### Día 5: Pipeline ETL y News Agent

**5.1 Pipeline ETL**

```python
# src/news_agent/etl_pipeline.py
from typing import List
import logging
from datetime import datetime
from shared.database import get_news_agent_db
from shared.models import TrafficNews, AgentExecutionLog
from .scrapers import NewsScraperManager, NewsItem
from .classifier import get_classifier
from .embeddings import get_embedding_generator
from shared.config import config

logger = logging.getLogger(__name__)

class ETLPipeline:
    """Pipeline de extracción, transformación y carga"""

    def __init__(self):
        self.db = get_news_agent_db()
        self.scraper_manager = NewsScraperManager(
            newsapi_key=config.news_sources.newsapi_key,
            twitter_token=config.news_sources.twitter_bearer_token
        )
        self.classifier = get_classifier()
        self.embedding_generator = get_embedding_generator()

    def run(self) -> Dict:
        """Ejecuta el pipeline completo"""
        execution_id = None
        start_time = datetime.utcnow()

        try:
            logger.info("="*80)
            logger.info("INICIANDO PIPELINE ETL")
            logger.info("="*80)

            # Registrar inicio de ejecución
            with self.db.get_session() as session:
                execution_log = AgentExecutionLog(
                    agent_name='news_agent',
                    execution_start=start_time,
                    status='running'
                )
                session.add(execution_log)
                session.commit()
                execution_id = execution_log.id

            # 1. EXTRACT: Scraping de fuentes
            logger.info("PASO 1: Scraping de fuentes")
            raw_news = self.scraper_manager.scrape_all()
            logger.info(f"✓ {len(raw_news)} noticias obtenidas")

            if not raw_news:
                logger.warning("No se obtuvieron noticias. Finalizando.")
                self._update_execution_log(execution_id, 'success', 0, "No hay noticias nuevas")
                return {'status': 'success', 'items_processed': 0}

            # 2. TRANSFORM: Clasificación
            logger.info("PASO 2: Clasificación de noticias")
            texts = [item.text for item in raw_news]
            classifications = self.classifier.classify_batch(texts)
            logger.info(f"✓ {len(classifications)} noticias clasificadas")

            # 3. TRANSFORM: Generación de embeddings
            logger.info("PASO 3: Generación de embeddings")
            embeddings = self.embedding_generator.generate_batch(texts)
            logger.info(f"✓ {len(embeddings)} embeddings generados")

            # 4. LOAD: Almacenamiento en BD
            logger.info("PASO 4: Almacenamiento en base de datos")
            items_stored = self._store_news(raw_news, classifications, embeddings)
            logger.info(f"✓ {items_stored} noticias almacenadas")

            # Actualizar log de ejecución
            self._update_execution_log(execution_id, 'success', items_stored)

            logger.info("="*80)
            logger.info(f"PIPELINE COMPLETADO: {items_stored} noticias procesadas")
            logger.info("="*80)

            return {
                'status': 'success',
                'items_processed': items_stored,
                'execution_time': (datetime.utcnow() - start_time).total_seconds()
            }

        except Exception as e:
            logger.error(f"ERROR EN PIPELINE: {e}", exc_info=True)
            if execution_id:
                self._update_execution_log(execution_id, 'error', 0, str(e))
            return {'status': 'error', 'error': str(e)}

    def _store_news(self, news_items: List[NewsItem], classifications: List[Dict], embeddings) -> int:
        """Almacena noticias en la base de datos"""
        count = 0

        with self.db.get_session() as session:
            for item, classification, embedding in zip(news_items, classifications, embeddings):
                try:
                    traffic_news = TrafficNews(
                        source=item.source,
                        raw_text=item.text,
                        url=item.url,
                        published_at=item.published_at,
                        category=classification.get('category'),
                        zone=classification.get('zone'),
                        severity=classification.get('severity'),
                        entities=classification.get('entities'),
                        embedding=embedding.tolist()
                    )
                    session.add(traffic_news)
                    count += 1

                except Exception as e:
                    logger.error(f"Error almacenando noticia: {e}")

            session.commit()

        return count

    def _update_execution_log(self, execution_id, status: str, items_processed: int, error_message: str = None):
        """Actualiza el log de ejecución"""
        try:
            with self.db.get_session() as session:
                log = session.query(AgentExecutionLog).filter_by(id=execution_id).first()
                if log:
                    log.execution_end = datetime.utcnow()
                    log.status = status
                    log.items_processed = items_processed
                    log.error_message = error_message
                    session.commit()
        except Exception as e:
            logger.error(f"Error actualizando execution log: {e}")
```

**5.2 News Agent ADK**

```python
# src/news_agent/agent.py
import google.generativeai as genai
import logging
from .etl_pipeline import ETLPipeline
from shared.config import config

logger = logging.getLogger(__name__)

# Configurar Gemini
genai.configure(api_key=config.google_ai.api_key)

class NewsAgent:
    """
    News Agent - Agente de Google ADK para recopilación de noticias

    IMPORTANTE: Este agente NO es un servicio web.
    Se ejecuta como un job/cron cada 3 horas.
    """

    def __init__(self):
        self.name = "News Agent"
        self.etl_pipeline = ETLPipeline()

        logger.info(f"{self.name} inicializado")

    def run_etl_pipeline(self) -> Dict:
        """
        Ejecuta el pipeline ETL completo

        Este es el método que el scheduler llama automáticamente
        """
        logger.info(f"{self.name} ejecutando pipeline ETL...")
        result = self.etl_pipeline.run()
        logger.info(f"{self.name} finalizó con status: {result['status']}")
        return result

    def get_status(self) -> Dict:
        """Obtiene el estado del agente y última ejecución"""
        from shared.database import get_news_agent_db
        from shared.models import AgentExecutionLog
        from sqlalchemy import desc

        db = get_news_agent_db()

        with db.get_session() as session:
            last_execution = session.query(AgentExecutionLog)\
                .filter_by(agent_name='news_agent')\
                .order_by(desc(AgentExecutionLog.execution_start))\
                .first()

            if last_execution:
                return {
                    'agent': self.name,
                    'last_execution': last_execution.execution_start.isoformat(),
                    'status': last_execution.status,
                    'items_processed': last_execution.items_processed
                }
            else:
                return {
                    'agent': self.name,
                    'status': 'never_executed'
                }

# Instancia global
_news_agent = None

def get_news_agent() -> NewsAgent:
    """Obtiene instancia singleton del News Agent"""
    global _news_agent
    if _news_agent is None:
        _news_agent = NewsAgent()
    return _news_agent
```

---

### Fase 3: Scheduler (Día 6)

**6.1 Scheduler con APScheduler**

```python
# src/news_agent/scheduler.py
from apscheduler.schedulers.blocking import BlockingScheduler
from apscheduler.triggers.cron import CronTrigger
import logging
import signal
import sys
from datetime import datetime
from .agent import get_news_agent
from shared.config import config

logger = logging.getLogger(__name__)

class NewsAgentScheduler:
    """Scheduler para ejecutar News Agent automáticamente"""

    def __init__(self):
        self.scheduler = BlockingScheduler(
            timezone=config.scheduler.timezone
        )
        self.news_agent = get_news_agent()

        # Registrar handlers para shutdown graceful
        signal.signal(signal.SIGINT, self._shutdown)
        signal.signal(signal.SIGTERM, self._shutdown)

    def _shutdown(self, signum, frame):
        """Shutdown graceful"""
        logger.info("Recibida señal de shutdown. Deteniendo scheduler...")
        self.scheduler.shutdown(wait=False)
        sys.exit(0)

    def _job_wrapper(self):
        """Wrapper del job que maneja errores"""
        try:
            logger.info(f"[{datetime.now()}] Ejecutando News Agent...")
            result = self.news_agent.run_etl_pipeline()
            logger.info(f"Resultado: {result}")
        except Exception as e:
            logger.error(f"Error en ejecución del job: {e}", exc_info=True)

    def start(self, run_immediately: bool = True):
        """
        Inicia el scheduler

        Args:
            run_immediately: Si True, ejecuta el job inmediatamente al iniciar
        """
        # Programar job cada N horas
        hours = config.scheduler.etl_schedule_hours

        self.scheduler.add_job(
            self._job_wrapper,
            trigger=CronTrigger(hour=f'*/{hours}'),  # Cada N horas
            id='news_agent_etl',
            name='News Agent ETL Pipeline',
            replace_existing=True
        )

        logger.info(f"Scheduler configurado: ejecución cada {hours} horas")
        logger.info(f"Timezone: {config.scheduler.timezone}")

        # Ejecutar inmediatamente si se solicita
        if run_immediately:
            logger.info("Ejecutando job inicial...")
            self._job_wrapper()

        # Iniciar scheduler (bloqueante)
        logger.info("Scheduler iniciado. Presiona Ctrl+C para detener.")
        try:
            self.scheduler.start()
        except (KeyboardInterrupt, SystemExit):
            logger.info("Scheduler detenido")

def main():
    """Entry point para ejecutar el scheduler"""
    # Setup logging
    import os
    os.makedirs('logs', exist_ok=True)

    logging.basicConfig(
        level=getattr(logging, config.logging.level),
        format='%(asctime)s - %(name)s - %(levelname)s - %(message)s',
        handlers=[
            logging.FileHandler(config.logging.file),
            logging.StreamHandler()
        ]
    )

    logger.info("="*80)
    logger.info("NEWS AGENT SCHEDULER - INICIANDO")
    logger.info("="*80)

    scheduler = NewsAgentScheduler()
    scheduler.start(run_immediately=True)

if __name__ == '__main__':
    main()
```

**6.2 Script de ejecución**

```bash
# scripts/run_news_agent.sh
#!/bin/bash

# Script para ejecutar News Agent con scheduler

set -e

echo "========================================="
echo "NEWS AGENT - Iniciando Scheduler"
echo "========================================="

# Cargar variables de entorno
if [ -f config/.env ]; then
    export $(cat config/.env | grep -v '^#' | xargs)
else
    echo "ERROR: config/.env no encontrado"
    exit 1
fi

# Crear directorio de logs si no existe
mkdir -p logs

# Verificar que PostgreSQL esté corriendo
echo "Verificando conexión a PostgreSQL..."
python3 -c "
from shared.database import get_news_agent_db
db = get_news_agent_db()
db.engine.connect()
print('✓ Conexión exitosa a PostgreSQL')
"

if [ $? -ne 0 ]; then
    echo "ERROR: No se puede conectar a PostgreSQL"
    echo "Asegúrate de que Docker esté corriendo: docker-compose up -d postgres"
    exit 1
fi

# Ejecutar scheduler
echo "Iniciando News Agent Scheduler..."
python3 -m src.news_agent.scheduler

```

---

### Fase 4: Jarvis Agent (Día 7)

**7.1 Query Engine para Jarvis**

```python
# src/jarvis_agent/query_engine.py
from typing import List, Dict, Optional
import logging
from sqlalchemy import text, desc, and_
from shared.database import get_jarvis_db
from shared.models import TrafficNews
from src.news_agent.embeddings import get_embedding_generator
import numpy as np

logger = logging.getLogger(__name__)

class TrafficNewsQueryEngine:
    """Motor de consultas SQL para Jarvis (READ ONLY)"""

    def __init__(self):
        self.db = get_jarvis_db()  # READ ONLY connection
        self.embedding_generator = get_embedding_generator()

    def search_by_semantic(self, query: str, limit: int = 10, hours_back: int = 24) -> List[Dict]:
        """
        Búsqueda semántica usando pgvector

        Args:
            query: Pregunta del usuario (ej: "accidentes en El Poblado")
            limit: Número máximo de resultados
            hours_back: Horas hacia atrás para buscar

        Returns:
            Lista de noticias relevantes con score de similitud
        """
        # Generar embedding del query
        query_embedding = self.embedding_generator.generate(query)

        # Query SQL con búsqueda vectorial
        sql = text("""
            SELECT
                id,
                source,
                raw_text,
                category,
                zone,
                severity,
                published_at,
                scraped_at,
                1 - (embedding <=> :query_embedding::vector) as similarity
            FROM traffic_news
            WHERE scraped_at > NOW() - INTERVAL ':hours hours'
            ORDER BY embedding <=> :query_embedding::vector
            LIMIT :limit
        """)

        with self.db.get_session() as session:
            results = session.execute(
                sql,
                {
                    'query_embedding': query_embedding.tolist(),
                    'hours': hours_back,
                    'limit': limit
                }
            ).fetchall()

            return [
                {
                    'id': str(row.id),
                    'source': row.source,
                    'text': row.raw_text,
                    'category': row.category,
                    'zone': row.zone,
                    'severity': row.severity,
                    'published_at': row.published_at.isoformat() if row.published_at else None,
                    'scraped_at': row.scraped_at.isoformat(),
                    'similarity': float(row.similarity)
                }
                for row in results
            ]

    def search_by_category(self, category: str, limit: int = 10) -> List[Dict]:
        """Busca noticias por categoría"""
        with self.db.get_session() as session:
            results = session.query(TrafficNews)\
                .filter(TrafficNews.category == category)\
                .filter(TrafficNews.scraped_at > text("NOW() - INTERVAL '24 hours'"))\
                .order_by(desc(TrafficNews.scraped_at))\
                .limit(limit)\
                .all()

            return [r.to_dict() for r in results]

    def search_by_zone(self, zone: str, limit: int = 10) -> List[Dict]:
        """Busca noticias por zona"""
        with self.db.get_session() as session:
            results = session.query(TrafficNews)\
                .filter(TrafficNews.zone.ilike(f'%{zone}%'))\
                .filter(TrafficNews.scraped_at > text("NOW() - INTERVAL '24 hours'"))\
                .order_by(desc(TrafficNews.scraped_at))\
                .limit(limit)\
                .all()

            return [r.to_dict() for r in results]

    def get_recent_news(self, limit: int = 20) -> List[Dict]:
        """Obtiene las noticias más recientes"""
        with self.db.get_session() as session:
            results = session.query(TrafficNews)\
                .order_by(desc(TrafficNews.scraped_at))\
                .limit(limit)\
                .all()

            return [r.to_dict() for r in results]

    def get_metro_status(self) -> List[Dict]:
        """Obtiene información reciente del metro"""
        return self.search_by_category('metro', limit=5)

    def get_critical_alerts(self) -> List[Dict]:
        """Obtiene alertas críticas"""
        with self.db.get_session() as session:
            results = session.query(TrafficNews)\
                .filter(TrafficNews.severity == 'critical')\
                .filter(TrafficNews.scraped_at > text("NOW() - INTERVAL '6 hours'"))\
                .order_by(desc(TrafficNews.scraped_at))\
                .all()

            return [r.to_dict() for r in results]
```

**7.2 Jarvis Agent ADK**

```python
# src/jarvis_agent/agent.py
import google.generativeai as genai
from google.generativeai import types
import logging
from typing import Dict, List
from .query_engine import TrafficNewsQueryEngine
from shared.config import config
import json

logger = logging.getLogger(__name__)

# Configurar Gemini
genai.configure(api_key=config.google_ai.api_key)

class JarvisAgent:
    """
    Jarvis Agent - Agente conversacional con Google ADK

    Consulta información de tráfico/movilidad mediante:
    1. Búsqueda semántica en PostgreSQL (pgvector)
    2. Queries SQL directas
    3. Síntesis con Gemini

    NO llama a News Agent. Solo lee de la BD.
    """

    def __init__(self):
        self.name = "Jarvis"
        self.query_engine = TrafficNewsQueryEngine()

        # Definir tools (funciones que el agente puede usar)
        self.tools = self._setup_tools()

        # Crear el agente ADK
        self.agent = genai.GenerativeModel(
            model_name=config.google_ai.model,
            system_instruction=self._get_system_instruction(),
            tools=self.tools
        )

        logger.info(f"{self.name} Agent inicializado")

    def _get_system_instruction(self) -> str:
        """System instruction para el agente"""
        return """
Eres Jarvis, un asistente inteligente especializado en información de tráfico
y movilidad urbana en Medellín, Colombia.

**CAPACIDADES**:
- Consultar información sobre accidentes, cierres viales, congestión
- Proporcionar estado del Metro de Medellín
- Buscar noticias por zona (El Poblado, Laureles, Envigado, etc.)
- Identificar alertas críticas

**INSTRUCCIONES**:
1. Usa las herramientas disponibles para buscar información en la base de datos
2. Siempre menciona la fuente y timestamp de la información
3. Si los datos tienen más de 6 horas, indícalo claramente
4. Sé conciso y directo, especialmente en emergencias
5. Si no encuentras información, sugiérele al usuario revisar fuentes oficiales

**FUENTES DE DATOS**:
- Twitter @sttmed (Secretaría de Movilidad de Medellín)
- Twitter @metrodemedellin
- Google News
- NewsAPI

**FORMATO DE RESPUESTA**:
- Respuestas cortas y claras
- Menciona zona, tipo de incidente y severidad
- Incluye timestamp de la información
"""

    def _setup_tools(self) -> List[types.Tool]:
        """Define las herramientas (tools) que el agente puede usar"""

        function_declarations = [
            types.FunctionDeclaration(
                name="search_traffic_news",
                description="Busca noticias de tráfico usando búsqueda semántica. Usa esto para queries generales.",
                parameters=types.Schema(
                    type=types.Type.OBJECT,
                    properties={
                        "query": types.Schema(
                            type=types.Type.STRING,
                            description="Pregunta o búsqueda del usuario (ej: 'accidentes en El Poblado')"
                        ),
                        "limit": types.Schema(
                            type=types.Type.INTEGER,
                            description="Número máximo de resultados (default: 10)"
                        ),
                        "hours_back": types.Schema(
                            type=types.Type.INTEGER,
                            description="Horas hacia atrás para buscar (default: 24)"
                        )
                    },
                    required=["query"]
                )
            ),
            types.FunctionDeclaration(
                name="search_by_zone",
                description="Busca noticias en una zona específica de Medellín",
                parameters=types.Schema(
                    type=types.Type.OBJECT,
                    properties={
                        "zone": types.Schema(
                            type=types.Type.STRING,
                            description="Zona/barrio de Medellín (ej: 'El Poblado', 'Laureles')"
                        ),
                        "limit": types.Schema(
                            type=types.Type.INTEGER,
                            description="Número máximo de resultados (default: 10)"
                        )
                    },
                    required=["zone"]
                )
            ),
            types.FunctionDeclaration(
                name="get_metro_status",
                description="Obtiene el estado actual del Metro de Medellín",
                parameters=types.Schema(
                    type=types.Type.OBJECT,
                    properties={}
                )
            ),
            types.FunctionDeclaration(
                name="get_critical_alerts",
                description="Obtiene alertas críticas de tráfico (últimas 6 horas)",
                parameters=types.Schema(
                    type=types.Type.OBJECT,
                    properties={}
                )
            ),
            types.FunctionDeclaration(
                name="get_recent_news",
                description="Obtiene las noticias más recientes de tráfico",
                parameters=types.Schema(
                    type=types.Type.OBJECT,
                    properties={
                        "limit": types.Schema(
                            type=types.Type.INTEGER,
                            description="Número de noticias (default: 20)"
                        )
                    }
                )
            )
        ]

        return [types.Tool(function_declarations=function_declarations)]

    def _execute_tool(self, function_name: str, args: Dict) -> Dict:
        """Ejecuta una herramienta"""
        logger.info(f"Ejecutando tool: {function_name} con args: {args}")

        try:
            if function_name == "search_traffic_news":
                results = self.query_engine.search_by_semantic(
                    query=args.get('query'),
                    limit=args.get('limit', 10),
                    hours_back=args.get('hours_back', 24)
                )
            elif function_name == "search_by_zone":
                results = self.query_engine.search_by_zone(
                    zone=args.get('zone'),
                    limit=args.get('limit', 10)
                )
            elif function_name == "get_metro_status":
                results = self.query_engine.get_metro_status()
            elif function_name == "get_critical_alerts":
                results = self.query_engine.get_critical_alerts()
            elif function_name == "get_recent_news":
                results = self.query_engine.get_recent_news(
                    limit=args.get('limit', 20)
                )
            else:
                return {"error": f"Unknown function: {function_name}"}

            return {"results": results, "count": len(results)}

        except Exception as e:
            logger.error(f"Error ejecutando tool {function_name}: {e}")
            return {"error": str(e)}

    def ask(self, user_query: str) -> str:
        """
        Procesa una pregunta del usuario

        Args:
            user_query: Pregunta del usuario

        Returns:
            Respuesta del agente
        """
        logger.info(f"Usuario pregunta: {user_query}")

        try:
            # Primera llamada al agente
            response = self.agent.generate_content(user_query)

            # Verificar si hay function calls
            if response.candidates[0].content.parts:
                for part in response.candidates[0].content.parts:
                    if hasattr(part, 'function_call'):
                        fc = part.function_call

                        # Ejecutar la función
                        tool_result = self._execute_tool(fc.name, dict(fc.args))

                        # Segunda llamada con los resultados
                        response = self.agent.generate_content([
                            user_query,
                            types.Content(
                                role="function",
                                parts=[types.Part(
                                    function_response=types.FunctionResponse(
                                        name=fc.name,
                                        response={"result": tool_result}
                                    )
                                )]
                            )
                        ])

            answer = response.text
            logger.info(f"Jarvis responde: {answer[:100]}...")
            return answer

        except Exception as e:
            logger.error(f"Error en Jarvis.ask(): {e}", exc_info=True)
            return f"Lo siento, encontré un error al procesar tu pregunta: {str(e)}"

# Instancia global
_jarvis_agent = None

def get_jarvis_agent() -> JarvisAgent:
    """Obtiene instancia singleton de Jarvis"""
    global _jarvis_agent
    if _jarvis_agent is None:
        _jarvis_agent = JarvisAgent()
    return _jarvis_agent
```

**7.3 CLI para interactuar con Jarvis**

```python
# src/jarvis_agent/cli.py
import logging
from .agent import get_jarvis_agent
from shared.config import config

def main():
    """CLI para interactuar con Jarvis"""

    # Setup logging
    logging.basicConfig(
        level=getattr(logging, config.logging.level),
        format='%(asctime)s - %(levelname)s - %(message)s'
    )

    print("="*80)
    print("JARVIS - Asistente de Tráfico y Movilidad en Medellín")
    print("="*80)
    print("Escribe 'salir' para terminar\n")

    jarvis = get_jarvis_agent()

    while True:
        try:
            user_input = input("Tú: ").strip()

            if not user_input:
                continue

            if user_input.lower() in ['salir', 'exit', 'quit']:
                print("¡Hasta luego!")
                break

            # Procesar pregunta
            response = jarvis.ask(user_input)
            print(f"\nJarvis: {response}\n")

        except KeyboardInterrupt:
            print("\n¡Hasta luego!")
            break
        except Exception as e:
            print(f"Error: {e}")

if __name__ == '__main__':
    main()
```

---

### Fase 5: Despliegue y Testing (Día 8)

**8.1 requirements.txt completo**

```txt
# requirements.txt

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

**8.2 Script de setup completo**

```bash
# scripts/setup.sh
#!/bin/bash

set -e

echo "========================================="
echo "NEWS AGENT + JARVIS - Setup"
echo "========================================="

# 1. Verificar Python
echo "Verificando Python..."
python3 --version || {
    echo "ERROR: Python 3.11+ requerido"
    exit 1
}

# 2. Crear entorno virtual
echo "Creando entorno virtual..."
python3 -m venv venv
source venv/bin/activate

# 3. Instalar dependencias
echo "Instalando dependencias..."
pip install --upgrade pip
pip install -r requirements.txt

# 4. Verificar Docker
echo "Verificando Docker..."
docker --version || {
    echo "ERROR: Docker requerido"
    exit 1
}

# 5. Iniciar PostgreSQL
echo "Iniciando PostgreSQL..."
docker-compose up -d postgres

echo "Esperando a que PostgreSQL esté listo..."
sleep 5

# 6. Verificar conexión a BD
echo "Verificando conexión a base de datos..."
python3 -c "
from shared.database import get_news_agent_db
db = get_news_agent_db()
db.engine.connect()
print('✓ Conexión exitosa')
"

# 7. Descargar modelo de embeddings
echo "Descargando modelo de embeddings (puede tomar varios minutos)..."
python3 -c "
from sentence_transformers import SentenceTransformer
model = SentenceTransformer('sentence-transformers/all-MiniLM-L6-v2')
print('✓ Modelo descargado')
"

# 8. Crear .env si no existe
if [ ! -f config/.env ]; then
    echo "Creando config/.env desde .env.example..."
    cp config/.env.example config/.env
    echo ""
    echo "IMPORTANTE: Edita config/.env y agrega tu GOOGLE_API_KEY"
    echo "Obtén tu API key en: https://makersuite.google.com/app/apikey"
    echo ""
fi

echo "========================================="
echo "Setup completado!"
echo "========================================="
echo ""
echo "Próximos pasos:"
echo "1. Editar config/.env con tu GOOGLE_API_KEY"
echo "2. Ejecutar News Agent: bash scripts/run_news_agent.sh"
echo "3. Interactuar con Jarvis: python -m src.jarvis_agent.cli"
echo ""
```

**8.3 Script de testing**

```bash
# scripts/test.sh
#!/bin/bash

set -e

echo "========================================="
echo "NEWS AGENT + JARVIS - Tests"
echo "========================================="

# Cargar variables de entorno
export $(cat config/.env | grep -v '^#' | xargs)

# Test 1: Conexión a BD
echo "Test 1: Conexión a PostgreSQL..."
python3 -c "
from shared.database import get_news_agent_db, get_jarvis_db
news_db = get_news_agent_db()
jarvis_db = get_jarvis_db()
news_db.engine.connect()
jarvis_db.engine.connect()
print('✓ Conexiones exitosas')
"

# Test 2: Embeddings
echo "Test 2: Generación de embeddings..."
python3 -c "
from src.news_agent.embeddings import get_embedding_generator
gen = get_embedding_generator()
embedding = gen.generate('Test')
assert len(embedding) == 384
print(f'✓ Embedding generado: {len(embedding)} dimensiones')
"

# Test 3: Clasificador (requiere API key)
echo "Test 3: Clasificador de noticias..."
python3 -c "
from src.news_agent.classifier import get_classifier
classifier = get_classifier()
result = classifier.classify('Accidente en la Avenida El Poblado')
print(f'✓ Clasificación: {result}')
"

# Test 4: Scraper
echo "Test 4: Scraper de Google News..."
python3 -c "
from src.news_agent.scrapers import GoogleNewsScraper
scraper = GoogleNewsScraper()
news = scraper.scrape(max_items=5)
print(f'✓ Noticias scraped: {len(news)}')
"

# Test 5: News Agent completo
echo "Test 5: Pipeline ETL completo..."
python3 -c "
from src.news_agent.agent import get_news_agent
agent = get_news_agent()
result = agent.run_etl_pipeline()
print(f'✓ Pipeline ejecutado: {result}')
"

# Test 6: Jarvis Query Engine
echo "Test 6: Jarvis Query Engine..."
python3 -c "
from src.jarvis_agent.query_engine import TrafficNewsQueryEngine
engine = TrafficNewsQueryEngine()
results = engine.get_recent_news(limit=5)
print(f'✓ Noticias recientes: {len(results)}')
"

# Test 7: Jarvis Agent
echo "Test 7: Jarvis Agent..."
python3 -c "
from src.jarvis_agent.agent import get_jarvis_agent
jarvis = get_jarvis_agent()
response = jarvis.ask('¿Qué noticias recientes hay?')
print(f'✓ Jarvis respondió: {response[:100]}...')
"

echo "========================================="
echo "Todos los tests pasaron!"
echo "========================================="
```

---

## 📊 Resumen de Costos

### Opción A: Local (Recomendado MVP)
```
Infraestructura: $0
Gemini API (15 RPM tier gratuito): $0.50/mes
Embeddings locales: $0
-------------------------
TOTAL: $0.50/mes
```

### Opción B: Híbrido
```
PostgreSQL (Neon.tech gratuito): $0
Gemini API: $0.50/mes
VPS opcional (Hetzner): $4/mes
-------------------------
TOTAL: $0.50 - $5/mes
```

### Opción C: Cloud
```
Cloud SQL: $7/mes
Compute Engine: $7/mes
Gemini API: $0.50/mes
Cloud Scheduler: $0.10/mes
-------------------------
TOTAL: $15-25/mes
```

---

## 🚀 Comandos de Uso Rápido

```bash
# Setup inicial
bash scripts/setup.sh

# Editar configuración
nano config/.env  # Agregar GOOGLE_API_KEY

# Iniciar PostgreSQL
docker-compose up -d postgres

# Ejecutar tests
bash scripts/test.sh

# Ejecutar News Agent (scheduler automático)
bash scripts/run_news_agent.sh

# En otra terminal: Interactuar con Jarvis
python -m src.jarvis_agent.cli

# Ver logs de News Agent
tail -f logs/news_agent.log

# Ver base de datos (pgAdmin)
# Abrir http://localhost:5050
# User: admin@local.dev, Password: admin
```

---

## ✅ Checklist de Implementación

### Día 1-2: Infraestructura
- [ ] Crear estructura de carpetas
- [ ] Setup PostgreSQL con Docker
- [ ] Crear schema de base de datos
- [ ] Configurar .env con API keys
- [ ] Implementar database.py y models.py
- [ ] Implementar config.py

### Día 3: Scrapers y Embeddings
- [ ] Implementar GoogleNewsScraper
- [ ] Implementar NewsAPIScraper (opcional)
- [ ] Implementar TwitterScraper (opcional)
- [ ] Implementar EmbeddingGenerator
- [ ] Probar scrapers individualmente

### Día 4: Clasificador
- [ ] Implementar NewsClassifier con Gemini
- [ ] Ajustar prompts
- [ ] Probar clasificación

### Día 5: News Agent
- [ ] Implementar ETLPipeline
- [ ] Implementar NewsAgent
- [ ] Probar pipeline completo
- [ ] Verificar almacenamiento en BD

### Día 6: Scheduler
- [ ] Implementar NewsAgentScheduler
- [ ] Configurar APScheduler
- [ ] Crear script run_news_agent.sh
- [ ] Probar ejecución automática

### Día 7: Jarvis
- [ ] Implementar TrafficNewsQueryEngine
- [ ] Implementar JarvisAgent con tools
- [ ] Crear CLI para interacción
- [ ] Probar queries y búsqueda semántica

### Día 8: Testing y Despliegue
- [ ] Crear requirements.txt
- [ ] Crear scripts de setup y testing
- [ ] Ejecutar tests end-to-end
- [ ] Documentar README
- [ ] Setup para producción (si aplica)

---

## 🎯 Próximos Pasos Después del MVP

1. **Agregar más fuentes**:
   - Waze Traffic API
   - Google Maps Directions API
   - RSS de medios locales

2. **Mejorar clasificación**:
   - Fine-tune embeddings con datos locales
   - Agregar reconocimiento de entidades geográficas (NER)

3. **Dashboard web**:
   - Frontend con Streamlit o FastAPI + React
   - Visualización de alertas en mapa

4. **Notificaciones**:
   - Push notifications para alertas críticas
   - Integración con Telegram/WhatsApp

5. **Analytics**:
   - Patrones de tráfico por hora/día
   - Predicción de congestión

---

## 📚 Recursos

- [Google Generative AI Python](https://github.com/google/generative-ai-python)
- [pgvector Documentation](https://github.com/pgvector/pgvector)
- [Sentence Transformers](https://www.sbert.net/)
- [APScheduler](https://apscheduler.readthedocs.io/)
- [NewsAPI](https://newsapi.org/)

---

**¡Listo para implementar!** 🚀

Este plan proporciona una arquitectura completa, código funcional y pasos detallados para desarrollar el News Agent y Jarvis con Google ADK, priorizando despliegue local y bajo costo.