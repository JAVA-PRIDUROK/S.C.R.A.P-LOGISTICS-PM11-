package SCRAP.Backend.controller;

import SCRAP.Backend.repository.OrderRepository;
import org.springframework.security.core.Authentication;
import org.springframework.web.bind.annotation.*;

import java.util.List;
import java.util.Map;

@RestController
@RequestMapping("/api/orders")
public class OrderController {

    private final OrderRepository repository;

    public OrderController(OrderRepository repository) {
        this.repository = repository;
    }

    @GetMapping
    public List<Map<String, Object>> getOrders(
            Authentication auth) {

        return repository.findAll(auth);
    }
}