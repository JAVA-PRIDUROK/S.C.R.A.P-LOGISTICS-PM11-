
package SCRAP.Backend.controller;

import SCRAP.Backend.repository.AdminRepository;

import org.springframework.security.core.Authentication;
import org.springframework.web.bind.annotation.*;

import java.util.List;
import java.util.Map;

@RestController
@RequestMapping("/api/admin/users")
public class AdminController {

    private final AdminRepository repository;

    public AdminController(AdminRepository repository) {
        this.repository = repository;
    }

    @GetMapping
    public List<Map<String, Object>> getUsers(
            Authentication auth) {

        return repository.findAll(auth);
    }
}
