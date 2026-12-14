-- S.C.R.A.P. 1.0 | PostgreSQL 15+ | новая БД scrap
BEGIN;
CREATE SCHEMA scrap;
CREATE EXTENSION IF NOT EXISTS btree_gist WITH SCHEMA public;
SET LOCAL search_path = scrap, public;

CREATE TABLE roles (
    id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    code text NOT NULL UNIQUE CHECK (code IN ('administrator','operator','guest')),
    name text NOT NULL
);
CREATE TABLE users (
    id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    role_id bigint NOT NULL REFERENCES roles(id),
    username text NOT NULL UNIQUE CHECK (username = lower(username) AND length(username) BETWEEN 3 AND 80),
    password_hash text NOT NULL CHECK (length(password_hash) >= 50),
    full_name text NOT NULL CHECK (btrim(full_name) <> ''),
    is_active boolean NOT NULL DEFAULT true,
    created_at timestamptz NOT NULL DEFAULT now()
);
CREATE TABLE clients (
    id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name text NOT NULL CHECK (btrim(name) <> ''),
    phone text,
    email text,
    address text,
    notes text,
    created_at timestamptz NOT NULL DEFAULT now()
);
CREATE TABLE cargo_categories (
    id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name text NOT NULL UNIQUE CHECK (btrim(name) <> '')
);
CREATE TABLE orders (
    id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    order_number text NOT NULL UNIQUE CHECK (btrim(order_number) <> ''),
    client_id bigint NOT NULL REFERENCES clients(id),
    price_rub numeric(14,2) NOT NULL CHECK (price_rub >= 0 AND price_rub <> 'NaN'::numeric),
    pickup_from timestamptz NOT NULL,
    delivery_due timestamptz NOT NULL,
    notes text,
    created_at timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT ck_order_dates CHECK (delivery_due > pickup_from)
);
CREATE TABLE cargo (
    id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    order_id bigint NOT NULL REFERENCES orders(id),
    category_id bigint NOT NULL REFERENCES cargo_categories(id),
    name text NOT NULL CHECK (btrim(name) <> ''),
    mass_kg numeric(12,2) NOT NULL CHECK (mass_kg > 0 AND mass_kg <> 'NaN'::numeric),
    volume_m3 numeric(12,3) NOT NULL CHECK (volume_m3 > 0 AND volume_m3 <> 'NaN'::numeric),
    length_m numeric(8,3) CHECK (length_m > 0 AND length_m <> 'NaN'::numeric),
    width_m numeric(8,3) CHECK (width_m > 0 AND width_m <> 'NaN'::numeric),
    height_m numeric(8,3) CHECK (height_m > 0 AND height_m <> 'NaN'::numeric),
    special_conditions text
);
CREATE TABLE trucks (
    id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    make text NOT NULL,
    model text NOT NULL,
    registration_number text NOT NULL UNIQUE,
    vin varchar(17) NOT NULL UNIQUE CHECK (vin ~ '^[A-HJ-NPR-Z0-9]{17}$'),
    manufacture_year smallint NOT NULL CHECK (manufacture_year BETWEEN 1950 AND 2100),
    mileage_km bigint NOT NULL DEFAULT 0 CHECK (mileage_km >= 0),
    condition text NOT NULL DEFAULT 'operational' CHECK (condition IN ('operational','maintenance','retired'))
);
CREATE TABLE trailer_types (
    id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name text NOT NULL UNIQUE
);
CREATE TABLE trailers (
    id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    type_id bigint NOT NULL REFERENCES trailer_types(id),
    make text NOT NULL,
    model text NOT NULL,
    registration_number text NOT NULL UNIQUE,
    capacity_kg numeric(12,2) NOT NULL CHECK (capacity_kg > 0 AND capacity_kg <> 'NaN'::numeric),
    capacity_m3 numeric(12,3) NOT NULL CHECK (capacity_m3 > 0 AND capacity_m3 <> 'NaN'::numeric),
    inner_length_m numeric(8,3) NOT NULL CHECK (inner_length_m > 0 AND inner_length_m <> 'NaN'::numeric),
    inner_width_m numeric(8,3) NOT NULL CHECK (inner_width_m > 0 AND inner_width_m <> 'NaN'::numeric),
    inner_height_m numeric(8,3) NOT NULL CHECK (inner_height_m > 0 AND inner_height_m <> 'NaN'::numeric),
    condition text NOT NULL DEFAULT 'operational' CHECK (condition IN ('operational','maintenance','retired'))
);
CREATE TABLE drivers (
    id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    full_name text NOT NULL,
    phone text,
    hired_on date NOT NULL DEFAULT current_date,
    experience_since date,
    is_active boolean NOT NULL DEFAULT true
);
CREATE TABLE driver_licenses (
    id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    driver_id bigint NOT NULL REFERENCES drivers(id),
    license_number text NOT NULL,
    category text NOT NULL CHECK (category IN ('B','C','C1','CE','C1E')),
    issued_on date NOT NULL,
    expires_on date NOT NULL,
    UNIQUE (license_number, category),
    CHECK (expires_on >= issued_on)
);
CREATE TABLE locations (
    id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    country text NOT NULL DEFAULT 'Россия',
    city text NOT NULL,
    address text NOT NULL,
    UNIQUE (country, city, address)
);
CREATE TABLE routes (
    id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name text NOT NULL,
    origin_id bigint NOT NULL REFERENCES locations(id),
    destination_id bigint NOT NULL REFERENCES locations(id),
    distance_km numeric(10,2) NOT NULL CHECK (distance_km > 0 AND distance_km <> 'NaN'::numeric),
    CHECK (origin_id <> destination_id)
);
CREATE TABLE shipment_statuses (
    code text PRIMARY KEY CHECK (code IN ('planned','ready','in_transit','delivered','completed','cancelled')),
    name text NOT NULL UNIQUE
);
CREATE TABLE shipments (
    id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    order_id bigint NOT NULL UNIQUE REFERENCES orders(id),
    route_id bigint NOT NULL REFERENCES routes(id),
    driver_id bigint NOT NULL REFERENCES drivers(id),
    truck_id bigint NOT NULL REFERENCES trucks(id),
    trailer_id bigint NOT NULL REFERENCES trailers(id),
    status_code text NOT NULL DEFAULT 'planned' REFERENCES shipment_statuses(code),
    planned_start timestamptz NOT NULL,
    planned_end timestamptz NOT NULL,
    actual_departure timestamptz,
    actual_arrival timestamptz,
    created_at timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT ck_shipment_dates CHECK (planned_end > planned_start),
    CONSTRAINT ck_actual_dates CHECK (actual_arrival IS NULL OR (actual_departure IS NOT NULL AND actual_arrival >= actual_departure)),
    CONSTRAINT ck_shipment_actual_status CHECK (
       (status_code IN ('planned','ready','cancelled') AND actual_departure IS NULL AND actual_arrival IS NULL)
       OR (status_code = 'in_transit' AND actual_departure IS NOT NULL AND actual_arrival IS NULL)
       OR (status_code IN ('delivered','completed') AND actual_departure IS NOT NULL AND actual_arrival IS NOT NULL)),
    CONSTRAINT ex_truck_booking EXCLUDE USING gist (truck_id WITH =, tstzrange(planned_start,planned_end,'[)') WITH &&)
        WHERE (status_code IN ('planned','ready','in_transit')),
    CONSTRAINT ex_trailer_booking EXCLUDE USING gist (trailer_id WITH =, tstzrange(planned_start,planned_end,'[)') WITH &&)
        WHERE (status_code IN ('planned','ready','in_transit')),
    CONSTRAINT ex_driver_booking EXCLUDE USING gist (driver_id WITH =, tstzrange(planned_start,planned_end,'[)') WITH &&)
        WHERE (status_code IN ('planned','ready','in_transit'))
);
CREATE TABLE shipment_status_history (
    id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    shipment_id bigint NOT NULL REFERENCES shipments(id),
    old_status_code text REFERENCES shipment_statuses(code),
    new_status_code text NOT NULL REFERENCES shipment_statuses(code),
    changed_at timestamptz NOT NULL DEFAULT clock_timestamp(),
    db_login text NOT NULL,
    db_role text NOT NULL,
    app_user_id bigint
);
CREATE TABLE payments (
    id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    order_id bigint NOT NULL REFERENCES orders(id),
    amount_rub numeric(14,2) NOT NULL CHECK (amount_rub > 0 AND amount_rub <> 'NaN'::numeric),
    paid_at timestamptz NOT NULL DEFAULT now(),
    method text NOT NULL CHECK (method IN ('cash','bank_transfer','other')),
    notes text
);
CREATE TABLE expense_categories (
    id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name text NOT NULL UNIQUE
);
CREATE TABLE expenses (
    id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    shipment_id bigint NOT NULL REFERENCES shipments(id),
    category_id bigint NOT NULL REFERENCES expense_categories(id),
    amount_rub numeric(14,2) NOT NULL CHECK (amount_rub > 0 AND amount_rub <> 'NaN'::numeric),
    incurred_at timestamptz NOT NULL DEFAULT now(),
    notes text
);
CREATE TABLE audit_log (
    id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    table_name text NOT NULL,
    row_id bigint NOT NULL,
    action text NOT NULL CHECK (action IN ('INSERT','UPDATE','DELETE')),
    old_data jsonb,
    new_data jsonb,
    db_login text NOT NULL,
    db_role text NOT NULL,
    app_user_id bigint,
    happened_at timestamptz NOT NULL DEFAULT clock_timestamp()
);

-- Справочники
INSERT INTO roles(code,name) VALUES ('administrator','Администратор'),('operator','Оператор'),('guest','Гость');
INSERT INTO shipment_statuses(code,name) VALUES ('planned','Запланирована'),('ready','Готова к отправлению'),('in_transit','В пути'),('delivered','Доставлена'),('completed','Завершена'),('cancelled','Отменена');
INSERT INTO cargo_categories(name) VALUES ('Генеральный груз'),('Продукты питания'),('Оборудование'),('Строительные материалы');
INSERT INTO trailer_types(name) VALUES ('Тентованный'),('Рефрижератор'),('Изотермический'),('Контейнеровоз');
INSERT INTO expense_categories(name) VALUES ('Топливо'),('Платные дороги'),('Обслуживание'),('Прочее');

-- UNIQUE и PRIMARY KEY уже создают индексы автоматически.
CREATE INDEX ix_users_role ON users(role_id);
CREATE INDEX ix_clients_name ON clients(lower(name));
CREATE INDEX ix_orders_client ON orders(client_id);
CREATE INDEX ix_orders_due ON orders(delivery_due);
CREATE INDEX ix_cargo_order ON cargo(order_id);
CREATE INDEX ix_cargo_category ON cargo(category_id);
CREATE INDEX ix_trailers_type ON trailers(type_id);
CREATE INDEX ix_licenses_driver ON driver_licenses(driver_id,category,expires_on);
CREATE INDEX ix_routes_origin ON routes(origin_id);
CREATE INDEX ix_routes_destination ON routes(destination_id);
CREATE INDEX ix_shipments_status_start ON shipments(status_code,planned_start);
CREATE INDEX ix_shipments_start ON shipments(planned_start);
CREATE INDEX ix_shipments_end ON shipments(planned_end);
CREATE INDEX ix_shipments_driver ON shipments(driver_id);
CREATE INDEX ix_shipments_truck ON shipments(truck_id);
CREATE INDEX ix_shipments_trailer ON shipments(trailer_id);
CREATE INDEX ix_shipments_route ON shipments(route_id);
-- Даже если рейс опаздывает и его плановый интервал закончился,
-- второй рейс нельзя перевести в «В пути» на том же ресурсе.
CREATE UNIQUE INDEX ux_truck_in_transit ON shipments(truck_id) WHERE status_code='in_transit';
CREATE UNIQUE INDEX ux_trailer_in_transit ON shipments(trailer_id) WHERE status_code='in_transit';
CREATE UNIQUE INDEX ux_driver_in_transit ON shipments(driver_id) WHERE status_code='in_transit';
CREATE INDEX ix_history_shipment_date ON shipment_status_history(shipment_id,changed_at);
CREATE INDEX ix_payments_order ON payments(order_id);
CREATE INDEX ix_payments_date ON payments(paid_at);
CREATE INDEX ix_expenses_shipment ON expenses(shipment_id);
CREATE INDEX ix_expenses_category ON expenses(category_id);
CREATE INDEX ix_expenses_date ON expenses(incurred_at);
CREATE INDEX ix_audit_date ON audit_log(happened_at);
CREATE INDEX ix_audit_entity ON audit_log(table_name,row_id);

COMMENT ON SCHEMA scrap IS 'S.C.R.A.P. — управление автомобильными грузоперевозками';
COMMENT ON TABLE shipments IS 'Одна перевозка на заказ; ресурсы бронируются на полуоткрытый интервал [начало, конец)';
COMMENT ON TABLE orders IS 'Заказы; статус вычисляется из перевозки в представлении v_orders';
COMMENT ON TABLE cargo IS 'Отдельные грузовые позиции заказа; масса и объём суммируются';
COMMENT ON TABLE audit_log IS 'Аудит изменений без хешей паролей';
COMMIT;
