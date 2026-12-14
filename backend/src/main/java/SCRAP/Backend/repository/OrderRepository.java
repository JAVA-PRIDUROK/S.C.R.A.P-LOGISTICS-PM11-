package SCRAP.Backend.repository;

import SCRAP.Backend.config.RoleDatabase;
import org.springframework.security.core.Authentication;
import org.springframework.stereotype.Repository;

import java.util.List;
import java.util.Map;

@Repository
public class OrderRepository {

    private final RoleDatabase database;

    public OrderRepository(RoleDatabase database) {
        this.database = database;
    }

    public List<Map<String, Object>> findAll(
            Authentication auth) {

        return database.forUser(auth).queryForList("""
                SELECT *
                FROM scrap.v_orders
                ORDER BY id DESC
                LIMIT 100
                """);
    }
}