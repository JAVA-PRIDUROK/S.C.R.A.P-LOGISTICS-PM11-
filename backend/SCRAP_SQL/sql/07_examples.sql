-- Примеры запросов (без изменения данных).
SELECT * FROM scrap.v_orders ORDER BY id;
SELECT * FROM scrap.v_active_shipments ORDER BY planned_start;
SELECT * FROM scrap.v_fleet_load ORDER BY resource_type, registration_number;
SELECT * FROM scrap.v_driver_report ORDER BY completed_shipments DESC;
SELECT * FROM scrap.v_order_finance ORDER BY order_id;
SELECT * FROM scrap.v_daily_finance ORDER BY report_date;
SELECT * FROM scrap.v_client_report ORDER BY total_contract_rub DESC;
SELECT * FROM scrap.v_delivery_report ORDER BY delivery_due;
SELECT * FROM scrap.shipment_status_history ORDER BY changed_at DESC;
SELECT * FROM scrap.audit_log ORDER BY happened_at DESC LIMIT 20;
EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM scrap.orders WHERE order_number='SCRAP-0001';
-- Проверка перечня таблиц (ожидается 20).
SELECT table_name FROM information_schema.tables WHERE table_schema='scrap' AND table_type='BASE TABLE' ORDER BY table_name;

-- Поиск клиента и заказа; выборки по статусу и периоду.
SELECT id,name FROM scrap.clients WHERE lower(name) LIKE lower('%демо%');
SELECT * FROM scrap.v_orders WHERE order_number='SCRAP-0001';
SELECT * FROM scrap.v_shipments WHERE status_code='planned' AND planned_start>=date_trunc('month',now());

-- Свободные ресурсы на заданный интервал (поменять даты в CTE).
WITH period AS (SELECT now()+interval '1 day' AS starts_at,now()+interval '2 days' AS ends_at)
SELECT t.id,t.registration_number FROM scrap.trucks t CROSS JOIN period p
WHERE t.condition='operational' AND NOT EXISTS (
 SELECT 1 FROM scrap.shipments s WHERE s.truck_id=t.id AND s.status_code IN ('planned','ready','in_transit')
 AND tstzrange(s.planned_start,s.planned_end,'[)') && tstzrange(p.starts_at,p.ends_at,'[)'));
WITH period AS (SELECT now()+interval '1 day' AS starts_at,now()+interval '2 days' AS ends_at)
SELECT t.id,t.registration_number,t.capacity_kg,t.capacity_m3 FROM scrap.trailers t CROSS JOIN period p
WHERE t.condition='operational' AND NOT EXISTS (
 SELECT 1 FROM scrap.shipments s WHERE s.trailer_id=t.id AND s.status_code IN ('planned','ready','in_transit')
 AND tstzrange(s.planned_start,s.planned_end,'[)') && tstzrange(p.starts_at,p.ends_at,'[)'));
WITH period AS (SELECT now()+interval '1 day' AS starts_at,now()+interval '2 days' AS ends_at)
SELECT d.id,d.full_name FROM scrap.drivers d CROSS JOIN period p
WHERE d.is_active AND EXISTS (SELECT 1 FROM scrap.driver_licenses l WHERE l.driver_id=d.id AND l.category='CE'
 AND l.issued_on<=(p.starts_at AT TIME ZONE 'Europe/Moscow')::date AND l.expires_on>=(p.ends_at AT TIME ZONE 'Europe/Moscow')::date)
AND NOT EXISTS (SELECT 1 FROM scrap.shipments s WHERE s.driver_id=d.id AND s.status_code IN ('planned','ready','in_transit')
 AND tstzrange(s.planned_start,s.planned_end,'[)') && tstzrange(p.starts_at,p.ends_at,'[)'));
