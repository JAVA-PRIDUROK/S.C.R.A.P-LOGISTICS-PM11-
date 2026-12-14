-- Технические LOGIN-аккаунты PostgreSQL для Spring Boot.
-- Выполнять ОДИН РАЗ после install_with_demo.sql, подключившись к БД scrap
-- под администратором PostgreSQL (например, postgres).
-- Перед выполнением замените CHANGE_ME_* на собственные пароли.
-- Если аккаунты уже существуют, их пароли будут обновлены.

DO $$
BEGIN
    IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'scrap_backend_guest') THEN
        EXECUTE format('ALTER ROLE %I WITH LOGIN PASSWORD %L', 'scrap_backend_guest', 'CHANGE_ME_GUEST');
    ELSE
        EXECUTE format('CREATE ROLE %I LOGIN PASSWORD %L', 'scrap_backend_guest', 'CHANGE_ME_GUEST');
    END IF;

    IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'scrap_backend_auth') THEN
        EXECUTE format('ALTER ROLE %I WITH LOGIN PASSWORD %L', 'scrap_backend_auth', 'CHANGE_ME_AUTH');
    ELSE
        EXECUTE format('CREATE ROLE %I LOGIN PASSWORD %L', 'scrap_backend_auth', 'CHANGE_ME_AUTH');
    END IF;

    IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'scrap_backend_operator') THEN
        EXECUTE format('ALTER ROLE %I WITH LOGIN PASSWORD %L', 'scrap_backend_operator', 'CHANGE_ME_OPERATOR');
    ELSE
        EXECUTE format('CREATE ROLE %I LOGIN PASSWORD %L', 'scrap_backend_operator', 'CHANGE_ME_OPERATOR');
    END IF;

    IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'scrap_backend_admin') THEN
        EXECUTE format('ALTER ROLE %I WITH LOGIN PASSWORD %L', 'scrap_backend_admin', 'CHANGE_ME_ADMIN');
    ELSE
        EXECUTE format('CREATE ROLE %I LOGIN PASSWORD %L', 'scrap_backend_admin', 'CHANGE_ME_ADMIN');
    END IF;
END
$$;

GRANT scrap_guest TO scrap_backend_guest;
GRANT scrap_auth TO scrap_backend_auth;
GRANT scrap_operator TO scrap_backend_operator;
GRANT scrap_administrator TO scrap_backend_admin;
