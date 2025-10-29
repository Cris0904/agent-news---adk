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
