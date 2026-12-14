-- Проверки для учебной БД после 05_demo_data.sql. Запуск владельцем/суперпользователем.
-- Все изменения тестов откатываются. NOTICE = ожидаемый успех проверки.
BEGIN;
SET LOCAL search_path=scrap,public;
SET LOCAL ROLE scrap_operator;
DO $$
DECLARE s shipments%ROWTYPE; o2 bigint; d2 bigint; t2 bigint; tr2 bigint; c2 bigint;
BEGIN
 SELECT sh.* INTO STRICT s FROM shipments sh JOIN orders o ON o.id=sh.order_id WHERE o.order_number='SCRAP-0001';
 SELECT id INTO STRICT o2 FROM orders WHERE order_number='SCRAP-0002';
 SELECT max(id) INTO d2 FROM drivers; SELECT max(id) INTO t2 FROM trucks; SELECT max(id) INTO tr2 FROM trailers;
 -- Конфликт по каждому из трёх ресурсов отдельно.
 BEGIN
  CALL assign_shipment(o2,s.route_id,d2,s.truck_id,tr2,s.planned_start,s.planned_end);
  RAISE EXCEPTION 'FAIL: пересекающийся тягач принят';
 EXCEPTION WHEN exclusion_violation THEN RAISE NOTICE 'PASS: тягач уже забронирован'; END;
 BEGIN
  CALL assign_shipment(o2,s.route_id,d2,t2,s.trailer_id,s.planned_start,s.planned_end);
  RAISE EXCEPTION 'FAIL: пересекающийся полуприцеп принят';
 EXCEPTION WHEN exclusion_violation THEN RAISE NOTICE 'PASS: полуприцеп уже забронирован'; END;
 BEGIN
  CALL assign_shipment(o2,s.route_id,s.driver_id,t2,tr2,s.planned_start,s.planned_end);
  RAISE EXCEPTION 'FAIL: пересекающийся водитель принят';
 EXCEPTION WHEN exclusion_violation THEN RAISE NOTICE 'PASS: водитель уже забронирован'; END;
 BEGIN
  UPDATE cargo SET mass_kg=99999 WHERE order_id=o2;
  CALL assign_shipment(o2,s.route_id,d2,t2,tr2,s.planned_start,s.planned_end);
  RAISE EXCEPTION 'FAIL: перегруз принят';
 EXCEPTION WHEN raise_exception THEN
  IF SQLERRM NOT LIKE 'Превышена грузоподъёмность%' THEN RAISE; END IF;
  RAISE NOTICE 'PASS: перегруз отклонён'; END;
 BEGIN
  UPDATE driver_licenses SET expires_on=current_date-1 WHERE driver_id=d2;
  CALL assign_shipment(o2,s.route_id,d2,t2,tr2,s.planned_start,s.planned_end);
  RAISE EXCEPTION 'FAIL: просроченные права приняты';
 EXCEPTION WHEN raise_exception THEN
  IF SQLERRM NOT LIKE 'Нет действующего удостоверения%' THEN RAISE; END IF;
  RAISE NOTICE 'PASS: просроченные права отклонены'; END;
 BEGIN
  CALL set_shipment_status(s.id,'completed');
  RAISE EXCEPTION 'FAIL: неверный переход принят';
 EXCEPTION WHEN raise_exception THEN
  IF SQLERRM NOT LIKE 'Недопустимый переход%' THEN RAISE; END IF;
  RAISE NOTICE 'PASS: неверный переход отклонён'; END;
 CALL set_shipment_status(s.id,'ready');
 CALL set_shipment_status(s.id,'in_transit');
 CALL set_shipment_status(s.id,'delivered');
 CALL complete_shipment(s.id);
 IF (SELECT count(*) FROM shipment_status_history WHERE shipment_id=s.id)<>5 THEN RAISE EXCEPTION 'FAIL: история статусов'; END IF;
 RAISE NOTICE 'PASS: жизненный цикл и история статусов';
 IF NOT EXISTS (SELECT 1 FROM v_order_finance WHERE order_id=s.order_id AND paid_rub=35000 AND expense_rub=12000 AND cash_result_rub=23000 AND balance_due_rub=50000) THEN
  RAISE EXCEPTION 'FAIL: финансовый отчёт'; END IF;
 RAISE NOTICE 'PASS: финансовый отчёт';
 BEGIN
  DELETE FROM orders WHERE id=o2;
  RAISE EXCEPTION 'FAIL: оператор удалил заказ';
 EXCEPTION WHEN insufficient_privilege THEN RAISE NOTICE 'PASS: удаление оператором запрещено'; END;
END $$;
RESET ROLE;
SET LOCAL ROLE scrap_guest;
SELECT * FROM scrap.v_guest_shipments;
DO $$ BEGIN
 BEGIN
  PERFORM 1 FROM scrap.users;
  RAISE EXCEPTION 'FAIL: гость читает пользователей';
 EXCEPTION WHEN insufficient_privilege THEN RAISE NOTICE 'PASS: чтение пользователей запрещено'; END;
 BEGIN
  PERFORM 1 FROM scrap.payments;
  RAISE EXCEPTION 'FAIL: гость читает платежи';
 EXCEPTION WHEN insufficient_privilege THEN RAISE NOTICE 'PASS: чтение платежей запрещено'; END;
 BEGIN
  UPDATE scrap.shipments SET status_code='cancelled';
  RAISE EXCEPTION 'FAIL: гость изменил перевозку';
 EXCEPTION WHEN insufficient_privilege THEN RAISE NOTICE 'PASS: изменение гостем запрещено'; END;
END $$;
RESET ROLE;
SET LOCAL ROLE scrap_administrator;
DO $$ BEGIN
 IF EXISTS (SELECT 1 FROM scrap.audit_log WHERE old_data ? 'password_hash' OR new_data ? 'password_hash') THEN RAISE EXCEPTION 'FAIL: хеш в аудите'; END IF;
 IF NOT EXISTS (SELECT 1 FROM scrap.audit_log WHERE table_name='shipments' AND action='UPDATE' AND db_role='scrap_operator') THEN RAISE EXCEPTION 'FAIL: отсутствует аудит оператора'; END IF;
 RAISE NOTICE 'PASS: журнал действий без хешей';
 BEGIN
  DELETE FROM scrap.audit_log;
  RAISE EXCEPTION 'FAIL: журнал изменён администратором';
 EXCEPTION WHEN insufficient_privilege THEN RAISE NOTICE 'PASS: журнал защищён от удаления'; END;
END $$;
RESET ROLE;
ROLLBACK;
