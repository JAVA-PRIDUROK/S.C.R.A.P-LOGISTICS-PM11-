
package SCRAP.Backend.repository;

import SCRAP.Backend.config.RoleDatabase;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.security.core.Authentication;
import org.springframework.stereotype.Repository;

import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

@Repository
public class AdminRepository {

    private final RoleDatabase database;

    public AdminRepository(RoleDatabase database) {
        this.database = database;
    }

    public List<Map<String, Object>> findAll(
            Authentication auth) {

        JdbcTemplate jdbc = database.forUser(auth);

        String sql = """
            SELECT
                u.id,
                u.username,
                u.full_name,
                r.code AS role,
                u.is_active,
                u.created_at
            FROM scrap.users u
            JOIN scrap.roles r ON r.id = u.role_id
            ORDER BY u.id
            """;

        return jdbc.query(sql, (rs, rowNum) -> {

            Map<String, Object> user =
                    new LinkedHashMap<>();

            user.put("id", rs.getLong("id"));
            user.put("username", rs.getString("username"));
            user.put("full_name", rs.getString("full_name"));
            user.put("role", rs.getString("role"));
            user.put("is_active", rs.getBoolean("is_active"));

            var createdAt = rs.getTimestamp("created_at");

            user.put(
                "created_at",
                createdAt != null
                    ? createdAt.toInstant().toString()
                    : null
            );

            return user;
        });
    }
}
