package SCRAP.Backend.config;

import org.springframework.beans.factory.annotation.Value;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.jdbc.datasource.DriverManagerDataSource;
import org.springframework.security.access.AccessDeniedException;
import org.springframework.security.core.Authentication;
import org.springframework.stereotype.Component;

@Component
public class RoleDatabase {

    private final JdbcTemplate admin;
    private final JdbcTemplate operator;

    public RoleDatabase(
            @Value("${spring.datasource.url}") String url,
            @Value("${scrap.admin.username}") String adminUser,
            @Value("${scrap.admin.password}") String adminPassword,
            @Value("${scrap.operator.username}") String operatorUser,
            @Value("${scrap.operator.password}") String operatorPassword) {

        admin = connect(url, adminUser, adminPassword);
        operator = connect(url, operatorUser, operatorPassword);
    }

    private JdbcTemplate connect(
            String url, String username, String password) {

        DriverManagerDataSource ds =
                new DriverManagerDataSource();

        ds.setDriverClassName("org.postgresql.Driver");
        ds.setUrl(url);
        ds.setUsername(username);
        ds.setPassword(password);

        return new JdbcTemplate(ds);
    }

    public JdbcTemplate forUser(Authentication auth) {

        for (var authority : auth.getAuthorities()) {
            switch (authority.getAuthority()) {
                case "ROLE_ADMINISTRATOR":
                    return admin;
                case "ROLE_OPERATOR":
                    return operator;
            }
        }

        throw new AccessDeniedException("Доступ запрещён");
    }
}