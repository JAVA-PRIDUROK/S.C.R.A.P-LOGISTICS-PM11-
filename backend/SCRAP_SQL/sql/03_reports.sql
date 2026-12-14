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

-- Гостю открываем только обезличенную логистическую информацию.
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

-- Платежи и расходы агрегируются отдельно, чтобы JOIN не перемножал суммы.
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
