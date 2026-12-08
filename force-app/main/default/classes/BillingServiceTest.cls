@IsTest
private class BillingServiceTest {

    @IsTest
    static void testHourlyBilling() {

        Decimal result = BillingService.calculateHourlyBill(
            95,
            300
        );

        System.assertEquals(
            Decimal.valueOf('475.00'),
            result,
            '95 minutes at ₹300/hour should cost ₹475.'
        );
    }

    @IsTest
    static void testHourlyBillingRounding() {

        Decimal result = BillingService.calculateHourlyBill(
            1,
            100
        );

        System.assertEquals(
            Decimal.valueOf('1.67'),
            result,
            'Hourly billing should round to two decimal places.'
        );
    }

    @IsTest
    static void testFrameBilling() {

        Decimal result = BillingService.calculateFrameBill(
            5,
            50
        );

        System.assertEquals(
            Decimal.valueOf('250.00'),
            result
        );
    }

    @IsTest
    static void testZeroFrameBilling() {

        Decimal result = BillingService.calculateFrameBill(
            0,
            50
        );

        System.assertEquals(
            Decimal.valueOf('0.00'),
            result
        );
    }

    @IsTest
    static void testInvalidHourlyDuration() {

        try {
            BillingService.calculateHourlyBill(0, 300);
            System.assert(false, 'Expected BillingException.');
        } catch (BillingService.BillingException ex) {
            System.assert(
                ex.getMessage().contains('Duration')
            );
        }
    }

    @IsTest
    static void testInvalidHourlyRate() {

        try {
            BillingService.calculateHourlyBill(60, 0);
            System.assert(false, 'Expected BillingException.');
        } catch (BillingService.BillingException ex) {
            System.assert(
                ex.getMessage().contains('Hourly rate')
            );
        }
    }

    @IsTest
    static void testNegativeFrames() {

        try {
            BillingService.calculateFrameBill(-1, 50);
            System.assert(false, 'Expected BillingException.');
        } catch (BillingService.BillingException ex) {
            System.assert(
                ex.getMessage().contains('Total frames')
            );
        }
    }

    @IsTest
    static void testInvalidFrameRate() {

        try {
            BillingService.calculateFrameBill(5, 0);
            System.assert(false, 'Expected BillingException.');
        } catch (BillingService.BillingException ex) {
            System.assert(
                ex.getMessage().contains('Frame rate')
            );
        }
    }
}