package SCRAP.Backend.repository;

import SCRAP.Backend.config.RoleDatabase;
import SCRAP.Backend.dto.AssignShipmentRequest;
import SCRAP.Backend.dto.CreateOrderRequest;
import org.springframework.jdbc.core.ConnectionCallback;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.jdbc.datasource.DataSourceTransactionManager;
import org.springframework.stereotype.Repository;
import org.springframework.transaction.support.TransactionTemplate;
import org.springframework.security.core.Authentication;

import java.math.BigDecimal;
import java.sql.PreparedStatement;
import java.sql.Types;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

@Repository
public class LogisticsRepository {

    private final RoleDatabase database;

    private static final Map<String, String> REPORTS = Map.of(
            "fleet-load", "v_fleet_load",
            "drivers", "v_driver_report",
            "order-finance", "v_order_finance",
            "daily-finance", "v_daily_finance",
            "clients", "v_client_report",
            "deliveries", "v_delivery_report"
    );

    public LogisticsRepository(RoleDatabase database) {
        this.database = database;
    }

    private JdbcTemplate jdbc(Authentication auth) {
        return database.forUser(auth);
    }

    public List<Map<String, Object>> findShipments(Authentication auth) {
        return jdbc(auth).queryForList("""
                SELECT *
                FROM scrap.v_shipments
                ORDER BY id DESC
                LIMIT 200
                """);
    }

    public Map<String, Object> referenceData(Authentication auth) {
        JdbcTemplate jdbc = jdbc(auth);
        Map<String, Object> result = new LinkedHashMap<>();
        result.put("clients", jdbc.queryForList("SELECT id, name FROM scrap.clients ORDER BY name"));
        result.put("routes", jdbc.queryForList("""
                SELECT r.id, r.name,
                       orig.city || ' — ' || dest.city AS label
                FROM scrap.routes r
                JOIN scrap.locations orig ON orig.id = r.origin_id
                JOIN scrap.locations dest ON dest.id = r.destination_id
                ORDER BY r.id
                """));
        result.put("drivers", jdbc.queryForList("SELECT id, full_name AS name FROM scrap.drivers WHERE is_active ORDER BY full_name"));
        result.put("trucks", jdbc.queryForList("SELECT id, registration_number AS name FROM scrap.trucks WHERE condition = 'operational' ORDER BY registration_number"));
        result.put("trailers", jdbc.queryForList("SELECT id, registration_number AS name FROM scrap.trailers WHERE condition = 'operational' ORDER BY registration_number"));
        result.put("cargoCategories", jdbc.queryForList("SELECT id, name FROM scrap.cargo_categories ORDER BY name"));
        result.put("unassignedOrders", jdbc.queryForList("""
                SELECT id, order_number AS name
                FROM scrap.v_orders
                WHERE shipment_id IS NULL
                ORDER BY id DESC
                """));
        return result;
    }

    public List<Map<String, Object>> report(Authentication auth, String reportKey) {
        String view = REPORTS.get(reportKey);
        if (view == null) {
            throw new IllegalArgumentException("Неизвестный отчёт: " + reportKey);
        }
        return jdbc(auth).queryForList("SELECT * FROM scrap." + view + " LIMIT 500");
    }

    public long createOrder(Authentication auth, CreateOrderRequest request) {
        validateOrder(request);
        JdbcTemplate jdbc = jdbc(auth);
        TransactionTemplate tx = new TransactionTemplate(
                new DataSourceTransactionManager(jdbc.getDataSource()));

        Long id = tx.execute(status -> {
            jdbc.execute((ConnectionCallback<Void>) connection -> {
                try (PreparedStatement statement = connection.prepareStatement(
                        "CALL scrap.create_order(?, ?, ?, ?, ?, ?)")) {
                    statement.setString(1, request.orderNumber().trim());
                    statement.setLong(2, request.clientId());
                    statement.setBigDecimal(3, request.priceRub());
                    statement.setObject(4, request.pickupFrom());
                    statement.setObject(5, request.deliveryDue());
                    if (request.notes() == null || request.notes().isBlank()) {
                        statement.setNull(6, Types.VARCHAR);
                    } else {
                        statement.setString(6, request.notes());
                    }
                    statement.execute();
                }
                return null;
            });

            Long orderId = jdbc.queryForObject(
                    "SELECT id FROM scrap.orders WHERE order_number = ?",
                    Long.class,
                    request.orderNumber().trim());

            jdbc.update(connection -> {
                PreparedStatement statement = connection.prepareStatement("""
                        INSERT INTO scrap.cargo
                            (order_id, category_id, name, mass_kg, volume_m3,
                             length_m, width_m, height_m, special_conditions)
                        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
                        """);
                statement.setLong(1, orderId);
                statement.setLong(2, request.cargoCategoryId());
                statement.setString(3, request.cargoName().trim());
                statement.setBigDecimal(4, request.massKg());
                statement.setBigDecimal(5, request.volumeM3());
                setNullableDecimal(statement, 6, request.lengthM());
                setNullableDecimal(statement, 7, request.widthM());
                setNullableDecimal(statement, 8, request.heightM());
                if (request.specialConditions() == null || request.specialConditions().isBlank()) {
                    statement.setNull(9, Types.VARCHAR);
                } else {
                    statement.setString(9, request.specialConditions());
                }
                return statement;
            });
            return orderId;
        });
        return id;
    }

    public void assignShipment(Authentication auth, AssignShipmentRequest request) {
        if (request == null || request.orderId() == null || request.routeId() == null
                || request.driverId() == null || request.truckId() == null
                || request.trailerId() == null || request.plannedStart() == null
                || request.plannedEnd() == null) {
            throw new IllegalArgumentException("Заполните все поля назначения перевозки.");
        }
        if (!request.plannedEnd().isAfter(request.plannedStart())) {
            throw new IllegalArgumentException("Окончание перевозки должно быть позже начала.");
        }

        JdbcTemplate jdbc = jdbc(auth);
        jdbc.execute((ConnectionCallback<Void>) connection -> {
            try (PreparedStatement statement = connection.prepareStatement(
                    "CALL scrap.assign_shipment(?, ?, ?, ?, ?, ?, ?)")) {
                statement.setLong(1, request.orderId());
                statement.setLong(2, request.routeId());
                statement.setLong(3, request.driverId());
                statement.setLong(4, request.truckId());
                statement.setLong(5, request.trailerId());
                statement.setObject(6, request.plannedStart());
                statement.setObject(7, request.plannedEnd());
                statement.execute();
            }
            return null;
        });
    }

    public void updateShipmentStatus(Authentication auth, long shipmentId, String newStatus) {
        if (newStatus == null || !List.of("planned", "ready", "in_transit", "delivered", "completed", "cancelled").contains(newStatus)) {
            throw new IllegalArgumentException("Недопустимый статус перевозки.");
        }
        JdbcTemplate jdbc = jdbc(auth);
        jdbc.execute((ConnectionCallback<Void>) connection -> {
            try (PreparedStatement statement = connection.prepareStatement(
                    "CALL scrap.set_shipment_status(?, ?)")) {
                statement.setLong(1, shipmentId);
                statement.setString(2, newStatus);
                statement.execute();
            }
            return null;
        });
    }

    private void validateOrder(CreateOrderRequest r) {
        if (r == null || r.orderNumber() == null || r.orderNumber().isBlank()
                || r.clientId() == null || r.priceRub() == null
                || r.pickupFrom() == null || r.deliveryDue() == null
                || r.cargoCategoryId() == null || r.cargoName() == null || r.cargoName().isBlank()
                || r.massKg() == null || r.volumeM3() == null) {
            throw new IllegalArgumentException("Заполните обязательные поля заказа и груза.");
        }
        if (r.priceRub().compareTo(BigDecimal.ZERO) < 0
                || r.massKg().compareTo(BigDecimal.ZERO) <= 0
                || r.volumeM3().compareTo(BigDecimal.ZERO) <= 0) {
            throw new IllegalArgumentException("Цена не может быть отрицательной, масса и объём должны быть больше нуля.");
        }
        if (!r.deliveryDue().isAfter(r.pickupFrom())) {
            throw new IllegalArgumentException("Срок доставки должен быть позже даты забора.");
        }
    }

    private static void setNullableDecimal(PreparedStatement statement, int index, BigDecimal value)
            throws java.sql.SQLException {
        if (value == null) statement.setNull(index, Types.NUMERIC);
        else statement.setBigDecimal(index, value);
    }
}
