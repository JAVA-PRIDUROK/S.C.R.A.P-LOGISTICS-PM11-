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

-- Администратор приложения, НЕ владелец базы и НЕ суперпользователь.
GRANT SELECT,INSERT,UPDATE,DELETE ON ALL TABLES IN SCHEMA scrap TO scrap_administrator;
REVOKE INSERT,UPDATE,DELETE ON scrap.roles,scrap.shipment_statuses,scrap.audit_log,scrap.shipment_status_history FROM scrap_administrator;
REVOKE DELETE ON scrap.shipments FROM scrap_administrator; -- вместо удаления используется отмена
REVOKE SELECT ON scrap.users FROM scrap_administrator;
GRANT SELECT(id,role_id,username,full_name,is_active,created_at) ON scrap.users TO scrap_administrator;
GRANT USAGE,SELECT ON ALL SEQUENCES IN SCHEMA scrap TO scrap_administrator;

-- Оператор не может удалять записи, читать пользователей, аудит и хеши.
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

-- Гость получает только представление без контактов, водителей, финансов.
GRANT SELECT ON scrap.v_guest_shipments,scrap.shipment_statuses TO scrap_guest;

-- Отдельная техническая роль Java только для проверки логина и хеша.
-- Она не является четвёртой пользовательской ролью приложения.
GRANT SELECT(id,role_id,username,password_hash,is_active) ON scrap.users TO scrap_auth;
GRANT SELECT ON scrap.roles TO scrap_auth;
COMMIT;
