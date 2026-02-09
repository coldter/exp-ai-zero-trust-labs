-- Database initialization for microsegmentation lab
-- Creates sample tables to demonstrate data access

CREATE TABLE IF NOT EXISTS users (
    id SERIAL PRIMARY KEY,
    name VARCHAR(100),
    email VARCHAR(100),
    role VARCHAR(50)
);

CREATE TABLE IF NOT EXISTS payments (
    id SERIAL PRIMARY KEY,
    user_id INTEGER REFERENCES users(id),
    amount DECIMAL(10,2),
    currency VARCHAR(3),
    card_last4 VARCHAR(4),
    status VARCHAR(20)
);

INSERT INTO users (name, email, role) VALUES
    ('Alice', 'alice@example.com', 'admin'),
    ('Bob', 'bob@example.com', 'developer'),
    ('Carol', 'carol@example.com', 'viewer');

INSERT INTO payments (user_id, amount, currency, card_last4, status) VALUES
    (1, 99.99, 'USD', '4242', 'completed'),
    (2, 249.00, 'USD', '1234', 'pending'),
    (3, 15.50, 'EUR', '5678', 'completed');
