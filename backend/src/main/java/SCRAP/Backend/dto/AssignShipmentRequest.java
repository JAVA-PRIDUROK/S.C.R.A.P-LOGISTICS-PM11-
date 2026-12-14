package SCRAP.Backend.dto;

import java.time.OffsetDateTime;

public record AssignShipmentRequest(
        Long orderId,
        Long routeId,
        Long driverId,
        Long truckId,
        Long trailerId,
        OffsetDateTime plannedStart,
        OffsetDateTime plannedEnd) {
}
