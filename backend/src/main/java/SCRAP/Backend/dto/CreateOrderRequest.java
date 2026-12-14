package SCRAP.Backend.dto;

import java.math.BigDecimal;
import java.time.OffsetDateTime;

public record CreateOrderRequest(
        String orderNumber,
        Long clientId,
        BigDecimal priceRub,
        OffsetDateTime pickupFrom,
        OffsetDateTime deliveryDue,
        String notes,
        Long cargoCategoryId,
        String cargoName,
        BigDecimal massKg,
        BigDecimal volumeM3,
        BigDecimal lengthM,
        BigDecimal widthM,
        BigDecimal heightM,
        String specialConditions) {
}
