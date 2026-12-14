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


INSERT INTO roles(code,name) VALUES ('administrator','Администратор'),('operator','Оператор'),('guest','Гость');
INSERT INTO shipment_statuses(code,name) VALUES ('planned','Запланирована'),('ready','Готова к отправлению'),('in_transit','В пути'),('delivered','Доставлена'),('completed','Завершена'),('cancelled','Отменена');
INSERT INTO cargo_categories(name) VALUES ('Генеральный груз'),('Продукты питания'),('Оборудование'),('Строительные материалы');
INSERT INTO trailer_types(name) VALUES ('Тентованный'),('Рефрижератор'),('Изотермический'),('Контейнеровоз');
INSERT INTO expense_categories(name) VALUES ('Топливо'),('Платные дороги'),('Обслуживание'),('Прочее');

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


BEGIN;
SET LOCAL search_path = scrap, public;

CREATE FUNCTION lock_logistics() RETURNS trigger LANGUAGE plpgsql
SET search_path = pg_catalog, scrap, pg_temp AS $$
BEGIN

    IF current_setting('transaction_isolation') = 'repeatable read' THEN
        RAISE EXCEPTION 'Для логистических операций используйте READ COMMITTED или SERIALIZABLE';
    END IF;
    PERFORM pg_advisory_xact_lock(110026, 1);
    RETURN NULL;
END $$;
DO $$ DECLARE t text; BEGIN
    FOREACH t IN ARRAY ARRAY['orders','cargo','trucks','trailers','drivers','driver_licenses','routes','shipments'] LOOP
        EXECUTE format('CREATE TRIGGER a_lock_logistics BEFORE INSERT OR UPDATE OR DELETE ON %I FOR EACH STATEMENT EXECUTE FUNCTION lock_logistics()',t);
    END LOOP;
END $$;

CREATE FUNCTION validate_shipment() RETURNS trigger LANGUAGE plpgsql
SET search_path = pg_catalog, scrap, pg_temp AS $$
DECLARE
    o orders%ROWTYPE; tr trailers%ROWTYPE;
    total_mass numeric; total_volume numeric; cargo_count bigint;
    start_day date; end_day date;
BEGIN
    IF TG_OP = 'INSERT' THEN
        IF NEW.status_code <> 'planned' THEN RAISE EXCEPTION 'Новая перевозка должна быть запланирована'; END IF;
        NEW.actual_departure := NULL; NEW.actual_arrival := NULL;
    ELSE
        IF NEW.order_id IS DISTINCT FROM OLD.order_id THEN RAISE EXCEPTION 'Нельзя менять заказ перевозки'; END IF;
        IF OLD.status_code NOT IN ('planned','ready') AND
           ROW(NEW.route_id,NEW.driver_id,NEW.truck_id,NEW.trailer_id,NEW.planned_start,NEW.planned_end)
           IS DISTINCT FROM ROW(OLD.route_id,OLD.driver_id,OLD.truck_id,OLD.trailer_id,OLD.planned_start,OLD.planned_end) THEN
            RAISE EXCEPTION 'После отправления или отмены нельзя менять назначение';
        END IF;
        IF NEW.status_code IS DISTINCT FROM OLD.status_code AND NOT (
           (OLD.status_code='planned' AND NEW.status_code IN ('ready','cancelled')) OR
           (OLD.status_code='ready' AND NEW.status_code IN ('planned','in_transit','cancelled')) OR
           (OLD.status_code='in_transit' AND NEW.status_code='delivered') OR
           (OLD.status_code='delivered' AND NEW.status_code='completed')) THEN
            RAISE EXCEPTION 'Недопустимый переход статуса: % -> %',OLD.status_code,NEW.status_code;
        END IF;
        NEW.actual_departure := OLD.actual_departure;
        NEW.actual_arrival := OLD.actual_arrival;
        IF OLD.status_code <> NEW.status_code AND NEW.status_code='in_transit' THEN
            NEW.actual_departure := clock_timestamp();
        ELSIF OLD.status_code <> NEW.status_code AND NEW.status_code='delivered' THEN
            NEW.actual_arrival := clock_timestamp();
        END IF;
    END IF;
    IF NEW.status_code NOT IN ('planned','ready','in_transit') THEN RETURN NEW; END IF;
    SELECT * INTO STRICT o FROM orders WHERE id=NEW.order_id;
    SELECT * INTO STRICT tr FROM trailers WHERE id=NEW.trailer_id;
    IF NEW.planned_start < o.pickup_from OR NEW.planned_end > o.delivery_due THEN
        RAISE EXCEPTION 'Плановый интервал должен находиться в пределах сроков заказа';
    END IF;
    IF tr.condition <> 'operational' OR NOT EXISTS (SELECT 1 FROM trucks WHERE id=NEW.truck_id AND condition='operational') THEN
        RAISE EXCEPTION 'Транспорт неисправен или выведен из эксплуатации';
    END IF;
    IF NOT EXISTS (SELECT 1 FROM drivers WHERE id=NEW.driver_id AND is_active) THEN
        RAISE EXCEPTION 'Водитель неактивен';
    END IF;
    start_day := (NEW.planned_start AT TIME ZONE 'Europe/Moscow')::date;
    end_day := (NEW.planned_end AT TIME ZONE 'Europe/Moscow')::date;
    IF NEW.status_code='in_transit' THEN
        start_day := least(start_day,(NEW.actual_departure AT TIME ZONE 'Europe/Moscow')::date);
        end_day := greatest(end_day,(NEW.actual_departure AT TIME ZONE 'Europe/Moscow')::date);
    END IF;
    IF NOT EXISTS (SELECT 1 FROM driver_licenses WHERE driver_id=NEW.driver_id AND category='CE' AND issued_on<=start_day AND expires_on>=end_day) THEN
        RAISE EXCEPTION 'Нет действующего удостоверения категории CE на период перевозки';
    END IF;
    SELECT count(*),coalesce(sum(mass_kg),0),coalesce(sum(volume_m3),0)
      INTO cargo_count,total_mass,total_volume FROM cargo WHERE order_id=NEW.order_id;
    IF cargo_count=0 THEN RAISE EXCEPTION 'В заказе отсутствует груз'; END IF;
    IF total_mass>tr.capacity_kg OR total_volume>tr.capacity_m3 THEN
        RAISE EXCEPTION 'Превышена грузоподъёмность или полезный объём полуприцепа';
    END IF;
    IF EXISTS (SELECT 1 FROM cargo WHERE order_id=NEW.order_id AND
        (length_m>tr.inner_length_m OR width_m>tr.inner_width_m OR height_m>tr.inner_height_m)) THEN
        RAISE EXCEPTION 'Габариты грузовой позиции превышают габариты полуприцепа';
    END IF;
    RETURN NEW;
END $$;
CREATE TRIGGER b_validate_shipment BEFORE INSERT OR UPDATE ON shipments
FOR EACH ROW EXECUTE FUNCTION validate_shipment();

CREATE FUNCTION guard_cargo() RETURNS trigger LANGUAGE plpgsql
SET search_path=pg_catalog,scrap,pg_temp AS $$
BEGIN
    IF TG_OP <> 'INSERT' THEN
        IF EXISTS (SELECT 1 FROM shipments WHERE order_id=OLD.order_id AND status_code<>'cancelled') THEN
            RAISE EXCEPTION 'Нельзя менять груз после назначения перевозки'; END IF;
    END IF;
    IF TG_OP <> 'DELETE' THEN
        IF EXISTS (SELECT 1 FROM shipments WHERE order_id=NEW.order_id AND status_code<>'cancelled') THEN
            RAISE EXCEPTION 'Нельзя менять груз после назначения перевозки'; END IF;
        RETURN NEW;
    END IF;
    RETURN OLD;
END $$;
CREATE TRIGGER b_guard_cargo BEFORE INSERT OR UPDATE OR DELETE ON cargo FOR EACH ROW EXECUTE FUNCTION guard_cargo();

CREATE FUNCTION guard_resource() RETURNS trigger LANGUAGE plpgsql
SET search_path=pg_catalog,scrap,pg_temp AS $$
DECLARE blocked boolean := false;
BEGIN
    IF TG_TABLE_NAME='trucks' THEN
        IF NEW.condition IS DISTINCT FROM OLD.condition AND NEW.condition<>'operational' THEN
            SELECT EXISTS (SELECT 1 FROM shipments WHERE truck_id=OLD.id AND status_code IN ('planned','ready','in_transit')) INTO blocked;
        END IF;
    ELSIF TG_TABLE_NAME='trailers' THEN
        IF ROW(NEW.condition,NEW.capacity_kg,NEW.capacity_m3,NEW.inner_length_m,NEW.inner_width_m,NEW.inner_height_m)
           IS DISTINCT FROM ROW(OLD.condition,OLD.capacity_kg,OLD.capacity_m3,OLD.inner_length_m,OLD.inner_width_m,OLD.inner_height_m) THEN
            SELECT EXISTS (SELECT 1 FROM shipments WHERE trailer_id=OLD.id AND status_code IN ('planned','ready','in_transit')) INTO blocked;
        END IF;
    ELSIF TG_TABLE_NAME='drivers' THEN
        IF NOT NEW.is_active AND OLD.is_active THEN
            SELECT EXISTS (SELECT 1 FROM shipments WHERE driver_id=OLD.id AND status_code IN ('planned','ready','in_transit')) INTO blocked;
        END IF;
    ELSIF TG_TABLE_NAME='driver_licenses' THEN
        SELECT EXISTS (SELECT 1 FROM shipments WHERE driver_id=OLD.driver_id AND status_code IN ('planned','ready','in_transit')) INTO blocked;
        IF TG_OP='UPDATE' AND NOT blocked THEN
            SELECT EXISTS (SELECT 1 FROM shipments WHERE driver_id=NEW.driver_id AND status_code IN ('planned','ready','in_transit')) INTO blocked;
        END IF;
    ELSIF TG_TABLE_NAME='orders' THEN
        IF ROW(NEW.pickup_from,NEW.delivery_due) IS DISTINCT FROM ROW(OLD.pickup_from,OLD.delivery_due) THEN
            SELECT EXISTS (SELECT 1 FROM shipments WHERE order_id=OLD.id AND status_code<>'cancelled') INTO blocked;
        END IF;
    ELSIF TG_TABLE_NAME='routes' THEN
        IF ROW(NEW.origin_id,NEW.destination_id,NEW.distance_km) IS DISTINCT FROM ROW(OLD.origin_id,OLD.destination_id,OLD.distance_km) THEN
            SELECT EXISTS (SELECT 1 FROM shipments WHERE route_id=OLD.id AND status_code<>'cancelled') INTO blocked;
        END IF;
    END IF;
    IF blocked THEN RAISE EXCEPTION 'Изменение нарушает назначение или историю перевозки (%).',TG_TABLE_NAME; END IF;
    IF TG_OP='DELETE' THEN RETURN OLD; END IF;
    RETURN NEW;
END $$;
DO $$ DECLARE t text; BEGIN
    FOREACH t IN ARRAY ARRAY['trucks','trailers','drivers','orders','routes'] LOOP
        EXECUTE format('CREATE TRIGGER b_guard_resource BEFORE UPDATE ON %I FOR EACH ROW EXECUTE FUNCTION guard_resource()',t);
    END LOOP;
END $$;
CREATE TRIGGER b_guard_license BEFORE UPDATE OR DELETE ON driver_licenses FOR EACH ROW EXECUTE FUNCTION guard_resource();

CREATE FUNCTION record_status_history() RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER
SET search_path=pg_catalog,scrap,pg_temp AS $$
DECLARE actor bigint; previous_status text;
BEGIN
    actor := nullif(current_setting('scrap.app_user_id',true),'')::bigint;
    IF TG_OP='UPDATE' THEN
        IF NEW.status_code=OLD.status_code THEN RETURN NEW; END IF;
        previous_status := OLD.status_code;
    END IF;
    INSERT INTO shipment_status_history(shipment_id,old_status_code,new_status_code,db_login,db_role,app_user_id)
    VALUES (NEW.id,previous_status,NEW.status_code,session_user,
        coalesce(nullif(current_setting('role',true),'none'),session_user::text),actor);
    RETURN NEW;
END $$;
CREATE TRIGGER z_status_history AFTER INSERT OR UPDATE ON shipments FOR EACH ROW EXECUTE FUNCTION record_status_history();

CREATE FUNCTION record_audit() RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER
SET search_path=pg_catalog,scrap,pg_temp AS $$
DECLARE before_data jsonb; after_data jsonb; key_id bigint; actor bigint;
BEGIN
    actor := nullif(current_setting('scrap.app_user_id',true),'')::bigint;
    IF TG_OP <> 'INSERT' THEN before_data := to_jsonb(OLD)-'password_hash'; key_id := OLD.id; END IF;
    IF TG_OP <> 'DELETE' THEN after_data := to_jsonb(NEW)-'password_hash'; key_id := NEW.id; END IF;
    INSERT INTO audit_log(table_name,row_id,action,old_data,new_data,db_login,db_role,app_user_id)
    VALUES(TG_TABLE_NAME,key_id,TG_OP,before_data,after_data,session_user,
        coalesce(nullif(current_setting('role',true),'none'),session_user::text),actor);
    IF TG_OP='DELETE' THEN RETURN OLD; END IF;
    RETURN NEW;
END $$;
DO $$ DECLARE t text; BEGIN
    FOREACH t IN ARRAY ARRAY['users','clients','orders','cargo','trucks','trailers','drivers','driver_licenses','locations','routes','shipments','payments','expenses','cargo_categories','trailer_types','expense_categories'] LOOP
        EXECUTE format('CREATE TRIGGER z_audit AFTER INSERT OR UPDATE OR DELETE ON %I FOR EACH ROW EXECUTE FUNCTION record_audit()',t);
    END LOOP;
END $$;

CREATE PROCEDURE create_order(p_number text,p_client_id bigint,p_price numeric,p_pickup timestamptz,p_due timestamptz,p_notes text DEFAULT NULL)
LANGUAGE plpgsql SET search_path=pg_catalog,scrap,pg_temp AS $$
BEGIN
    INSERT INTO orders(order_number,client_id,price_rub,pickup_from,delivery_due,notes)
    VALUES(p_number,p_client_id,p_price,p_pickup,p_due,p_notes);
END $$;
CREATE PROCEDURE assign_shipment(p_order_id bigint,p_route_id bigint,p_driver_id bigint,p_truck_id bigint,p_trailer_id bigint,p_start timestamptz,p_end timestamptz)
LANGUAGE plpgsql SET search_path=pg_catalog,scrap,pg_temp AS $$
BEGIN
    INSERT INTO shipments(order_id,route_id,driver_id,truck_id,trailer_id,planned_start,planned_end)
    VALUES(p_order_id,p_route_id,p_driver_id,p_truck_id,p_trailer_id,p_start,p_end);
END $$;
CREATE PROCEDURE set_shipment_status(p_shipment_id bigint,p_status text)
LANGUAGE plpgsql SET search_path=pg_catalog,scrap,pg_temp AS $$
BEGIN
    UPDATE shipments SET status_code=p_status WHERE id=p_shipment_id;
    IF NOT FOUND THEN RAISE EXCEPTION 'Перевозка % не найдена',p_shipment_id; END IF;
END $$;
CREATE PROCEDURE complete_shipment(p_shipment_id bigint)
LANGUAGE plpgsql SET search_path=pg_catalog,scrap,pg_temp AS $$
BEGIN CALL set_shipment_status(p_shipment_id,'completed'); END $$;
CREATE PROCEDURE cancel_shipment(p_shipment_id bigint)
LANGUAGE plpgsql SET search_path=pg_catalog,scrap,pg_temp AS $$
BEGIN CALL set_shipment_status(p_shipment_id,'cancelled'); END $$;

REVOKE EXECUTE ON ALL ROUTINES IN SCHEMA scrap FROM PUBLIC;
COMMIT;


BEGIN;
SET LOCAL search_path=scrap,public;
CREATE VIEW v_orders AS
SELECT o.*,c.name AS client_name,coalesce(s.status_code,'new') AS status_code,
       s.id AS shipment_id,coalesce(p.paid_rub,0) AS paid_rub,
       o.price_rub-coalesce(p.paid_rub,0) AS balance_due_rub
FROM orders o JOIN clients c ON c.id=o.client_id
LEFT JOIN shipments s ON s.order_id=o.id
LEFT JOIN (SELECT order_id,sum(amount_rub) AS paid_rub FROM payments GROUP BY order_id) p ON p.order_id=o.id;

CREATE VIEW v_shipments AS
SELECT s.*,o.order_number,c.name AS client_name,r.name AS route_name,
       orig.city AS origin_city,dest.city AS destination_city,r.distance_km,
       d.full_name AS driver_name,t.registration_number AS truck_number,
       tr.registration_number AS trailer_number,ss.name AS status_name,
       coalesce(cg.mass_kg,0) AS mass_kg,coalesce(cg.volume_m3,0) AS volume_m3,
       o.delivery_due
FROM shipments s JOIN orders o ON o.id=s.order_id JOIN clients c ON c.id=o.client_id
JOIN routes r ON r.id=s.route_id JOIN locations orig ON orig.id=r.origin_id
JOIN locations dest ON dest.id=r.destination_id JOIN drivers d ON d.id=s.driver_id
JOIN trucks t ON t.id=s.truck_id JOIN trailers tr ON tr.id=s.trailer_id
JOIN shipment_statuses ss ON ss.code=s.status_code
LEFT JOIN (SELECT order_id,sum(mass_kg) AS mass_kg,sum(volume_m3) AS volume_m3 FROM cargo GROUP BY order_id) cg ON cg.order_id=o.id;

CREATE VIEW v_active_shipments AS SELECT * FROM v_shipments WHERE status_code IN ('planned','ready','in_transit','delivered');

CREATE VIEW v_guest_shipments AS
SELECT s.id,o.order_number,orig.city AS origin_city,dest.city AS destination_city,
       ss.name AS status_name,s.status_code,s.planned_start,s.planned_end,s.actual_arrival
FROM shipments s JOIN orders o ON o.id=s.order_id JOIN routes r ON r.id=s.route_id
JOIN locations orig ON orig.id=r.origin_id JOIN locations dest ON dest.id=r.destination_id
JOIN shipment_statuses ss ON ss.code=s.status_code;

CREATE VIEW v_fleet_load AS
SELECT 'truck'::text AS resource_type,t.id,t.registration_number,t.condition,
       count(s.id) FILTER (WHERE s.status_code IN ('planned','ready','in_transit')) AS active_bookings,
       count(s.id) FILTER (WHERE s.status_code='in_transit') AS in_transit
FROM trucks t LEFT JOIN shipments s ON s.truck_id=t.id GROUP BY t.id,t.registration_number,t.condition
UNION ALL
SELECT 'trailer',t.id,t.registration_number,t.condition,
       count(s.id) FILTER (WHERE s.status_code IN ('planned','ready','in_transit')),
       count(s.id) FILTER (WHERE s.status_code='in_transit')
FROM trailers t LEFT JOIN shipments s ON s.trailer_id=t.id GROUP BY t.id,t.registration_number,t.condition;

CREATE VIEW v_driver_report AS
SELECT d.id,d.full_name,count(s.id) FILTER(WHERE s.status_code IN ('delivered','completed')) AS completed_shipments,
       coalesce(sum(r.distance_km) FILTER(WHERE s.status_code IN ('delivered','completed')),0) AS total_km
FROM drivers d LEFT JOIN shipments s ON s.driver_id=d.id LEFT JOIN routes r ON r.id=s.route_id
GROUP BY d.id,d.full_name;

CREATE VIEW v_order_finance AS
SELECT o.id AS order_id,o.order_number,o.price_rub AS contract_rub,
       coalesce(p.paid_rub,0) AS paid_rub,coalesce(e.expense_rub,0) AS expense_rub,
       coalesce(p.paid_rub,0)-coalesce(e.expense_rub,0) AS cash_result_rub,
       o.price_rub-coalesce(p.paid_rub,0) AS balance_due_rub
FROM orders o LEFT JOIN (SELECT order_id,sum(amount_rub) AS paid_rub FROM payments GROUP BY order_id) p ON p.order_id=o.id
LEFT JOIN (SELECT s.order_id,sum(e.amount_rub) AS expense_rub FROM expenses e JOIN shipments s ON s.id=e.shipment_id GROUP BY s.order_id) e ON e.order_id=o.id;

CREATE VIEW v_daily_finance AS
WITH p AS (SELECT (paid_at AT TIME ZONE 'Europe/Moscow')::date AS report_date,sum(amount_rub) AS received FROM payments GROUP BY 1),
     e AS (SELECT (incurred_at AT TIME ZONE 'Europe/Moscow')::date AS report_date,sum(amount_rub) AS spent FROM expenses GROUP BY 1)
SELECT coalesce(p.report_date,e.report_date) AS report_date,coalesce(p.received,0) AS received_rub,
       coalesce(e.spent,0) AS spent_rub,coalesce(p.received,0)-coalesce(e.spent,0) AS cash_result_rub
FROM p FULL JOIN e ON p.report_date=e.report_date;

CREATE VIEW v_client_report AS
SELECT c.id,c.name,count(o.id) AS order_count,coalesce(sum(o.price_rub),0) AS total_contract_rub
FROM clients c LEFT JOIN orders o ON o.client_id=c.id GROUP BY c.id,c.name;

CREATE VIEW v_delivery_report AS
SELECT id,order_number,status_code,delivery_due,actual_arrival,
       CASE WHEN status_code='cancelled' THEN 'cancelled'
            WHEN actual_arrival IS NOT NULL AND actual_arrival<=delivery_due THEN 'on_time'
            WHEN actual_arrival IS NOT NULL THEN 'late'
            WHEN now()>delivery_due THEN 'overdue' ELSE 'pending' END AS delivery_result
FROM v_shipments;
COMMIT;


-- Выполнять владельцем БД с CREATEROLE (например, postgres).
BEGIN;
DO $$ DECLARE r text; BEGIN
    FOREACH r IN ARRAY ARRAY['scrap_administrator','scrap_operator','scrap_guest','scrap_auth'] LOOP
        IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname=r) THEN
            EXECUTE format('CREATE ROLE %I NOLOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS',r);
        ELSIF EXISTS (SELECT 1 FROM pg_roles WHERE rolname=r AND (rolcanlogin OR rolsuper OR rolcreatedb OR rolcreaterole OR rolreplication OR rolbypassrls)) THEN
            RAISE EXCEPTION 'Роль % уже существует с неожиданными привилегиями',r;
        END IF;
    END LOOP;
END $$;
REVOKE ALL ON DATABASE scrap FROM PUBLIC;
REVOKE CREATE ON SCHEMA public FROM PUBLIC;
REVOKE ALL ON SCHEMA scrap FROM PUBLIC;
REVOKE ALL ON ALL TABLES IN SCHEMA scrap FROM PUBLIC;
REVOKE ALL ON ALL SEQUENCES IN SCHEMA scrap FROM PUBLIC;
REVOKE EXECUTE ON ALL ROUTINES IN SCHEMA scrap FROM PUBLIC;
ALTER DEFAULT PRIVILEGES IN SCHEMA scrap REVOKE EXECUTE ON FUNCTIONS FROM PUBLIC;
GRANT CONNECT ON DATABASE scrap TO scrap_administrator,scrap_operator,scrap_guest,scrap_auth;
GRANT USAGE ON SCHEMA scrap TO scrap_administrator,scrap_operator,scrap_guest,scrap_auth;

GRANT SELECT,INSERT,UPDATE,DELETE ON ALL TABLES IN SCHEMA scrap TO scrap_administrator;
REVOKE INSERT,UPDATE,DELETE ON scrap.roles,scrap.shipment_statuses,scrap.audit_log,scrap.shipment_status_history FROM scrap_administrator;
REVOKE DELETE ON scrap.shipments FROM scrap_administrator; 
REVOKE SELECT ON scrap.users FROM scrap_administrator;
GRANT SELECT(id,role_id,username,full_name,is_active,created_at) ON scrap.users TO scrap_administrator;
GRANT USAGE,SELECT ON ALL SEQUENCES IN SCHEMA scrap TO scrap_administrator;

GRANT SELECT,INSERT,UPDATE ON scrap.clients,scrap.orders,scrap.cargo,scrap.trucks,scrap.trailers,scrap.drivers,
  scrap.driver_licenses,scrap.locations,scrap.routes,scrap.shipments,scrap.payments,scrap.expenses TO scrap_operator;
GRANT SELECT ON scrap.roles,scrap.cargo_categories,scrap.trailer_types,scrap.expense_categories,scrap.shipment_statuses,
  scrap.shipment_status_history,scrap.v_orders,scrap.v_shipments,scrap.v_active_shipments,scrap.v_guest_shipments,
  scrap.v_fleet_load,scrap.v_driver_report,scrap.v_order_finance,scrap.v_daily_finance,scrap.v_client_report,scrap.v_delivery_report TO scrap_operator;
GRANT USAGE ON SEQUENCE scrap.clients_id_seq,scrap.orders_id_seq,scrap.cargo_id_seq,scrap.trucks_id_seq,
  scrap.trailers_id_seq,scrap.drivers_id_seq,scrap.driver_licenses_id_seq,scrap.locations_id_seq,scrap.routes_id_seq,
  scrap.shipments_id_seq,scrap.payments_id_seq,scrap.expenses_id_seq TO scrap_operator;
GRANT EXECUTE ON PROCEDURE scrap.create_order(text,bigint,numeric,timestamptz,timestamptz,text),
  scrap.assign_shipment(bigint,bigint,bigint,bigint,bigint,timestamptz,timestamptz),
  scrap.set_shipment_status(bigint,text),scrap.complete_shipment(bigint),scrap.cancel_shipment(bigint)
  TO scrap_administrator,scrap_operator;

GRANT SELECT ON scrap.v_guest_shipments,scrap.shipment_statuses TO scrap_guest;

GRANT SELECT(id,role_id,username,password_hash,is_active) ON scrap.users TO scrap_auth;
GRANT SELECT ON scrap.roles TO scrap_auth;
COMMIT;

BEGIN;
SET LOCAL search_path=scrap,public;
CREATE EXTENSION IF NOT EXISTS pgcrypto WITH SCHEMA public;

INSERT INTO users(role_id,username,password_hash,full_name)
SELECT id, CASE code WHEN 'administrator' THEN 'admin' ELSE code END,
  public.crypt('ScrapDemo!2026',public.gen_salt('bf',10)),name FROM roles;
INSERT INTO clients(name,phone,email,address) VALUES
 ('ООО «Демо Север»','+7 000 000-00-01','north@example.test','Новосибирск, учебный адрес 1'),
 ('ООО «Демо Транс»','+7 000 000-00-02','trans@example.test','Омск, учебный адрес 2');
INSERT INTO locations(city,address) VALUES ('Новосибирск','Учебный склад А'),('Омск','Учебный склад Б'),('Томск','Учебный склад В');
INSERT INTO routes(name,origin_id,destination_id,distance_km)
SELECT 'Новосибирск — Омск',a.id,b.id,650 FROM locations a,locations b WHERE a.city='Новосибирск' AND b.city='Омск';
INSERT INTO routes(name,origin_id,destination_id,distance_km)
SELECT 'Новосибирск — Томск',a.id,b.id,270 FROM locations a,locations b WHERE a.city='Новосибирск' AND b.city='Томск';
INSERT INTO trucks(make,model,registration_number,vin,manufacture_year,mileage_km) VALUES
 ('КамАЗ','54901','ДЕМО-001','XTC00000000000001',2022,150000),
 ('Scania','R450','ДЕМО-002','YS200000000000002',2021,240000);
INSERT INTO trailers(type_id,make,model,registration_number,capacity_kg,capacity_m3,inner_length_m,inner_width_m,inner_height_m)
SELECT id,'Демо','Тент 92','ПП-ДЕМО-001',20000,92,13.6,2.45,2.75 FROM trailer_types WHERE name='Тентованный';
INSERT INTO trailers(type_id,make,model,registration_number,capacity_kg,capacity_m3,inner_length_m,inner_width_m,inner_height_m)
SELECT id,'Демо','Реф 82','ПП-ДЕМО-002',18000,82,13.3,2.45,2.6 FROM trailer_types WHERE name='Рефрижератор';
INSERT INTO drivers(full_name,phone,experience_since) VALUES ('Демо Водитель Один','+7 000 000-00-03',current_date-2000),('Демо Водитель Два','+7 000 000-00-04',current_date-1500);
INSERT INTO driver_licenses(driver_id,license_number,category,issued_on,expires_on)
SELECT id,'DEMO-'||id,'CE',current_date-365,current_date+3650 FROM drivers;
DO $$ DECLARE base_time timestamptz:=date_trunc('day',now()); cid bigint; oid bigint; cat bigint; BEGIN
 SELECT id INTO cid FROM clients WHERE name='ООО «Демо Север»';
 SELECT id INTO cat FROM cargo_categories WHERE name='Генеральный груз';
 CALL create_order('SCRAP-0001',cid,85000,base_time,base_time+interval '4 days','Учебный рейс');
 SELECT id INTO oid FROM orders WHERE order_number='SCRAP-0001';
 INSERT INTO cargo(order_id,category_id,name,mass_kg,volume_m3,length_m,width_m,height_m) VALUES(oid,cat,'Паллеты с грузом',8000,35,1.2,0.8,1.5);
 CALL assign_shipment(oid,(SELECT id FROM routes WHERE name='Новосибирск — Омск'),(SELECT min(id) FROM drivers),
 (SELECT id FROM trucks WHERE registration_number='ДЕМО-001'),(SELECT id FROM trailers WHERE registration_number='ПП-ДЕМО-001'),base_time,base_time+interval '1 day');
 INSERT INTO payments(order_id,amount_rub,method) VALUES(oid,35000,'bank_transfer');
 INSERT INTO expenses(shipment_id,category_id,amount_rub) SELECT s.id,c.id,12000 FROM shipments s,expense_categories c WHERE s.order_id=oid AND c.name='Топливо';
 CALL create_order('SCRAP-0002',cid,55000,base_time,base_time+interval '5 days','Ожидает назначения');
 SELECT id INTO oid FROM orders WHERE order_number='SCRAP-0002';
 INSERT INTO cargo(order_id,category_id,name,mass_kg,volume_m3) VALUES(oid,cat,'Упакованное оборудование',4000,15);
END $$;
COMMIT;
