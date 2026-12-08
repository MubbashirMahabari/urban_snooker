public with sharing class BillingService {

    public class BillingException extends Exception {}

    /**
     * Calculate hourly session billing.
     *
     * Example:
     * 95 minutes × ₹300/hour = ₹475.00
     */
    public static Decimal calculateHourlyBill(
        Decimal durationMinutes,
        Decimal hourlyRate
    ) {
        if (durationMinutes == null || durationMinutes <= 0) {
            throw new BillingException(
                'Duration must be greater than zero.'
            );
        }

        if (hourlyRate == null || hourlyRate <= 0) {
            throw new BillingException(
                'Hourly rate must be greater than zero.'
            );
        }

        Decimal totalAmount =
            (durationMinutes / 60) * hourlyRate;

        return totalAmount.setScale(2, RoundingMode.HALF_UP);
    }

    /**
     * Calculate frame-based session billing.
     *
     * Example:
     * 5 frames × ₹50/frame = ₹250.00
     */
    public static Decimal calculateFrameBill(
        Integer totalFrames,
        Decimal frameRate
    ) {
        if (totalFrames == null || totalFrames < 0) {
            throw new BillingException(
                'Total frames cannot be negative or null.'
            );
        }

        if (frameRate == null || frameRate <= 0) {
            throw new BillingException(
                'Frame rate must be greater than zero.'
            );
        }

        Decimal totalAmount = totalFrames * frameRate;

        return totalAmount.setScale(2, RoundingMode.HALF_UP);
    }
}