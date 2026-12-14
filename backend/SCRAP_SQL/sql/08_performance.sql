-- Опциональный предварительный замер на учебном PostgreSQL. После демо-данных.
-- Не является полным нагрузочным тестом API/интерфейса и всех логистических отчётов.
BEGIN;
SET LOCAL search_path=scrap,public;
INSERT INTO orders(order_number,client_id,price_rub,pickup_from,delivery_due)
SELECT 'PERF-'||g,(SELECT min(id) FROM clients),10000+g,now(),now()+interval '3 days'
FROM generate_series(1,10000) AS g;
INSERT INTO cargo(order_id,category_id,name,mass_kg,volume_m3)
SELECT id,(SELECT min(id) FROM cargo_categories),'Тестовый груз',1000,3
FROM orders WHERE order_number LIKE 'PERF-%';
INSERT INTO payments(order_id,amount_rub,method)
SELECT id,5000,'bank_transfer' FROM orders WHERE order_number LIKE 'PERF-%';
ANALYZE orders; ANALYZE cargo; ANALYZE payments;
EXPLAIN (ANALYZE,BUFFERS) SELECT * FROM orders WHERE order_number='PERF-5000';
EXPLAIN (ANALYZE,BUFFERS) SELECT * FROM v_orders WHERE client_id=(SELECT min(id) FROM clients) ORDER BY id DESC LIMIT 100;
EXPLAIN (ANALYZE,BUFFERS) SELECT * FROM v_order_finance ORDER BY order_id;
EXPLAIN (ANALYZE,BUFFERS) SELECT * FROM v_daily_finance;
ROLLBACK;
