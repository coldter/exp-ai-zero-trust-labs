-- Lab 15: Simulated production database
CREATE TABLE IF NOT EXISTS employees (
    id SERIAL PRIMARY KEY,
    name VARCHAR(100),
    email VARCHAR(100),
    department VARCHAR(50),
    ssn VARCHAR(11),
    salary NUMERIC(10,2)
);

INSERT INTO employees (name, email, department, ssn, salary) VALUES
    ('Alice Admin', 'alice@corp.local', 'engineering', '123-45-1234', 150000),
    ('Bob Developer', 'bob@corp.local', 'engineering', '123-45-5678', 120000),
    ('Charlie Viewer', 'charlie@corp.local', 'finance', '123-45-9012', 95000),
    ('Dave DBA', 'dave@corp.local', 'ops', '123-45-3456', 130000),
    ('Eve Exec', 'eve@corp.local', 'executive', '123-45-7890', 200000);

CREATE TABLE IF NOT EXISTS audit_log (
    id SERIAL PRIMARY KEY,
    timestamp TIMESTAMPTZ DEFAULT NOW(),
    actor VARCHAR(100),
    action VARCHAR(50),
    resource VARCHAR(100),
    details JSONB
);
