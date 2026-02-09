-- Lab 13: Sample database with "sensitive" data
-- This data is fictional, used for blast radius measurement.

CREATE TABLE IF NOT EXISTS customers (
    id SERIAL PRIMARY KEY,
    name VARCHAR(100) NOT NULL,
    email VARCHAR(100) NOT NULL,
    plan VARCHAR(20) DEFAULT 'free',
    created_at TIMESTAMP DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS orders (
    id SERIAL PRIMARY KEY,
    customer_id INTEGER REFERENCES customers(id),
    amount DECIMAL(10,2) NOT NULL,
    status VARCHAR(20) DEFAULT 'pending',
    created_at TIMESTAMP DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS secrets (
    id SERIAL PRIMARY KEY,
    key_name VARCHAR(100) NOT NULL,
    key_value VARCHAR(255) NOT NULL,
    created_at TIMESTAMP DEFAULT NOW()
);

-- Insert sample data
INSERT INTO customers (name, email, plan) VALUES
    ('Acme Corp', 'admin@acme.example.com', 'enterprise'),
    ('Widget Inc', 'info@widget.example.com', 'pro'),
    ('StartupCo', 'hello@startup.example.com', 'free'),
    ('BigBank Ltd', 'security@bigbank.example.com', 'enterprise'),
    ('HealthCare Plus', 'admin@healthcare.example.com', 'enterprise');

INSERT INTO orders (customer_id, amount, status) VALUES
    (1, 15000.00, 'completed'),
    (1, 8500.00, 'pending'),
    (2, 3200.00, 'completed'),
    (4, 45000.00, 'completed'),
    (5, 22000.00, 'pending');

INSERT INTO secrets (key_name, key_value) VALUES
    ('api_key_production', 'sk-prod-EXAMPLE-NOT-REAL-12345'),
    ('encryption_master_key', 'mk-EXAMPLE-NOT-REAL-67890'),
    ('webhook_secret', 'whsec-EXAMPLE-NOT-REAL-abcdef');

-- Create a read-only role for blast radius comparison
CREATE ROLE readonly_user WITH LOGIN PASSWORD 'readonly-pass';
GRANT SELECT ON customers, orders TO readonly_user;
-- Note: readonly_user cannot access the secrets table
