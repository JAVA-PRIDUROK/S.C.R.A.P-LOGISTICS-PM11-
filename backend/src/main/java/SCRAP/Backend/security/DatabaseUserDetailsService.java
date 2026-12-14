package SCRAP.Backend.security;

import org.springframework.beans.factory.annotation.Value;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.jdbc.datasource.DriverManagerDataSource;
import org.springframework.security.core.userdetails.User;
import org.springframework.security.core.userdetails.UserDetails;
import org.springframework.security.core.userdetails.UserDetailsService;
import org.springframework.security.core.userdetails.UsernameNotFoundException;
import org.springframework.stereotype.Service;

import java.util.Locale;

@Service
public class DatabaseUserDetailsService
        implements UserDetailsService {

    private final JdbcTemplate jdbcTemplate;

    public DatabaseUserDetailsService(
            @Value("${scrap.auth.url}") String url,
            @Value("${scrap.auth.username}") String username,
            @Value("${scrap.auth.password}") String password) {

        DriverManagerDataSource dataSource =
                new DriverManagerDataSource();

        dataSource.setDriverClassName(
                "org.postgresql.Driver");

        dataSource.setUrl(url);
        dataSource.setUsername(username);
        dataSource.setPassword(password);

        this.jdbcTemplate = new JdbcTemplate(dataSource);
    }

    @Override
    public UserDetails loadUserByUsername(String username)
            throws UsernameNotFoundException {

        String sql = """
                SELECT
                    u.username,
                    u.password_hash,
                    u.is_active,
                    r.code AS role_code
                FROM scrap.users u
                JOIN scrap.roles r ON r.id = u.role_id
                WHERE u.username = ?
                """;

        var users = jdbcTemplate.query(
            sql,
            (rs, rowNum) -> User.builder()
                .username(rs.getString("username"))
                .password(rs.getString("password_hash"))
                .roles(rs.getString("role_code")
                    .toUpperCase(Locale.ROOT))
                .disabled(!rs.getBoolean("is_active"))
                .build(),
            username
        );

        if (users.isEmpty()) {
            throw new UsernameNotFoundException(
                "Пользователь не найден");
        }

        return users.getFirst();
    }
}