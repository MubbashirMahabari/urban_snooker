@IsTest
private class PaymentServiceTest {

    private static Playing_Session__c createSession(
        String sessionStatus,
        Decimal totalAmount
    ) {
        Club_Table__c clubTable = new Club_Table__c(
            Name = 'Test Snooker Table',
            Table_Type__c = 'Snooker',
            Billing_Type__c = 'Per Hour',
            Hourly_Rate__c = 300,
            Frame_Rate__c = 50,
            Table_Status__c = 'Available',
            Is_Active__c = true
        );
        insert clubTable;

        Playing_Session__c sessionRecord = new Playing_Session__c(
            Club_Table__c = clubTable.Id,
            Session_Type__c = 'Hourly',
            Start_Time__c = System.now().addHours(-1),
            End_Time__c = System.now(),
            Session_Status__c = sessionStatus,
            Duration_Minutes__c = 60,
            Total_Amount__c = totalAmount,
            Billed_At__c = System.now(),
            Applied_Hourly_Rate__c = 300
        );
        insert sessionRecord;

        return sessionRecord;
    }

    @IsTest
    static void testRecordFullPayment() {
        Playing_Session__c sessionRecord =
            createSession('Completed', 300);

        Test.startTest();
        Id paymentId = PaymentService.recordPayment(
            sessionRecord.Id,
            300,
            'Cash',
            'Full payment'
        );
        Test.stopTest();

        Payment__c payment = [
            SELECT Id, Amount_Received__c, Payment_Method__c
            FROM Payment__c
            WHERE Id = :paymentId
        ];

        System.assertEquals(300, payment.Amount_Received__c);
        System.assertEquals('Cash', payment.Payment_Method__c);

        PaymentService.PaymentSummary summary =
            PaymentService.getPaymentSummary(sessionRecord.Id);

        System.assertEquals(300, summary.totalAmount);
        System.assertEquals(300, summary.totalPaid);
        System.assertEquals(0, summary.outstanding);
    }

    @IsTest
    static void testPartialPayment() {
        Playing_Session__c sessionRecord =
            createSession('Completed', 500);

        Test.startTest();
        PaymentService.recordPayment(
            sessionRecord.Id, 200, 'UPI', 'First instalment'
        );
        Test.stopTest();

        PaymentService.PaymentSummary summary =
            PaymentService.getPaymentSummary(sessionRecord.Id);

        System.assertEquals(500, summary.totalAmount);
        System.assertEquals(200, summary.totalPaid);
        System.assertEquals(300, summary.outstanding);
        System.assertEquals(1, summary.payments.size());
    }

    @IsTest
    static void testMultipleInstallments() {
        Playing_Session__c sessionRecord =
            createSession('Completed', 500);

        Test.startTest();
        PaymentService.recordPayment(
            sessionRecord.Id, 200, 'Cash', 'First payment'
        );
        PaymentService.recordPayment(
            sessionRecord.Id, 150, 'UPI', 'Second payment'
        );
        Test.stopTest();

        PaymentService.PaymentSummary summary =
            PaymentService.getPaymentSummary(sessionRecord.Id);

        System.assertEquals(2, summary.payments.size());
        System.assertEquals(350, summary.totalPaid);
        System.assertEquals(150, summary.outstanding);
    }

    @IsTest
    static void testRejectOverpayment() {
        Playing_Session__c sessionRecord =
            createSession('Completed', 300);

        PaymentService.recordPayment(
            sessionRecord.Id, 200, 'Cash', 'First payment'
        );

        Boolean exceptionThrown = false;

        Test.startTest();
        try {
            PaymentService.recordPayment(
                sessionRecord.Id, 150, 'UPI', 'Excess payment'
            );
        } catch (AuraHandledException ex) {
            exceptionThrown = true;
        }
        Test.stopTest();

        System.assert(
            exceptionThrown,
            'An overpayment should be rejected.'
        );

        PaymentService.PaymentSummary summary =
            PaymentService.getPaymentSummary(sessionRecord.Id);

        System.assertEquals(200, summary.totalPaid);
        System.assertEquals(100, summary.outstanding);
    }

    @IsTest
    static void testRejectPaymentForActiveSession() {
        Playing_Session__c sessionRecord =
            createSession('Active', 300);

        Boolean exceptionThrown = false;

        Test.startTest();
        try {
            PaymentService.recordPayment(
                sessionRecord.Id, 100, 'Cash', 'Active session payment'
            );
        } catch (AuraHandledException ex) {
            exceptionThrown = true;
        }
        Test.stopTest();

        System.assert(
            exceptionThrown,
            'Payments for active sessions should be rejected.'
        );
    }

    @IsTest
    static void testRejectInvalidPaymentMethod() {
        Playing_Session__c sessionRecord =
            createSession('Completed', 300);

        Boolean exceptionThrown = false;

        Test.startTest();
        try {
            PaymentService.recordPayment(
                sessionRecord.Id, 100, 'Cheque', 'Invalid method'
            );
        } catch (AuraHandledException ex) {
            exceptionThrown = true;
        }
        Test.stopTest();

        System.assert(
            exceptionThrown,
            'An unsupported payment method should be rejected.'
        );
    }

    @IsTest
    static void testRejectZeroPayment() {
        Playing_Session__c sessionRecord =
            createSession('Completed', 300);

        Boolean exceptionThrown = false;

        Test.startTest();
        try {
            PaymentService.recordPayment(
                sessionRecord.Id, 0, 'Cash', 'Zero payment'
            );
        } catch (AuraHandledException ex) {
            exceptionThrown = true;
        }
        Test.stopTest();

        System.assert(
            exceptionThrown,
            'A zero payment should be rejected.'
        );
    }

    @IsTest
    static void testRejectNegativePayment() {
        Playing_Session__c sessionRecord =
            createSession('Completed', 300);

        Boolean exceptionThrown = false;

        Test.startTest();
        try {
            PaymentService.recordPayment(
                sessionRecord.Id, -50, 'Cash', 'Negative payment'
            );
        } catch (AuraHandledException ex) {
            exceptionThrown = true;
        }
        Test.stopTest();

        System.assert(
            exceptionThrown,
            'A negative payment should be rejected.'
        );
    }
}
