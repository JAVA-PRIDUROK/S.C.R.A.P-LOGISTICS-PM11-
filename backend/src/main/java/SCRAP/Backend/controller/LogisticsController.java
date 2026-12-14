package SCRAP.Backend.controller;

import SCRAP.Backend.dto.AssignShipmentRequest;
import SCRAP.Backend.dto.CreateOrderRequest;
import SCRAP.Backend.dto.UpdateShipmentStatusRequest;
import SCRAP.Backend.repository.LogisticsRepository;
import org.springframework.http.HttpStatus;
import org.springframework.security.core.Authentication;
import org.springframework.web.bind.annotation.*;

import java.util.List;
import java.util.Map;

@RestController
@RequestMapping("/api")
public class LogisticsController {

    private final LogisticsRepository logistics;

    public LogisticsController(LogisticsRepository logistics) {
        this.logistics = logistics;
    }

    @GetMapping("/shipments")
    public List<Map<String, Object>> shipments(Authentication auth) {
        return logistics.findShipments(auth);
    }

    @GetMapping("/reference-data")
    public Map<String, Object> referenceData(Authentication auth) {
        return logistics.referenceData(auth);
    }

    @GetMapping("/reports/{report}")
    public List<Map<String, Object>> report(@PathVariable String report, Authentication auth) {
        return logistics.report(auth, report);
    }

    @PostMapping("/orders")
    @ResponseStatus(HttpStatus.CREATED)
    public Map<String, Object> createOrder(
            @RequestBody CreateOrderRequest request,
            Authentication auth) {
        long id = logistics.createOrder(auth, request);
        return Map.of("id", id, "message", "Заказ создан.");
    }

    @PostMapping("/shipments")
    @ResponseStatus(HttpStatus.CREATED)
    public Map<String, Object> assignShipment(
            @RequestBody AssignShipmentRequest request,
            Authentication auth) {
        logistics.assignShipment(auth, request);
        return Map.of("message", "Перевозка назначена.");
    }

    @PutMapping("/shipments/{id}/status")
    public Map<String, Object> updateStatus(
            @PathVariable long id,
            @RequestBody UpdateShipmentStatusRequest request,
            Authentication auth) {
        logistics.updateShipmentStatus(auth, id, request.status());
        return Map.of("message", "Статус перевозки обновлён.");
    }
}
