BEGIN;
SET LOCAL search_path = scrap, public;

-- Сериализуем изменения логистического ядра для проверок между таблицами.
-- Исключающие ограничения дополнительно защищают бронирования на уровне СУБД.
CREATE FUNCTION lock_logistics() RETURNS trigger LANGUAGE plpgsql
SET search_path = pg_catalog, scrap, pg_temp AS $$
BEGIN
    -- Межтабличные проверки рассчитаны на READ COMMITTED; при SERIALIZABLE
    -- транзакции также защищены SSI. REPEATABLE READ не поддерживаем здесь.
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

-- После назначения груз фиксируется. Отмена освобождает заказ для редактирования
-- данных, но повторный рейс для отменённого заказа в MVP не предусмотрен.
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

-- app_user_id устанавливается доверенным Java-бэкендом через SET LOCAL
-- / set_config('scrap.app_user_id', ..., true) в пределах транзакции.
-- session_user фиксирует реальный логин СУБД независимо от app_user_id.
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

-- Процедуры выполняются с полномочиями вызывающей роли (SECURITY INVOKER).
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
