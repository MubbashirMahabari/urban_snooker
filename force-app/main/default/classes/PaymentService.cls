public with sharing class PaymentService {
    public class PaymentSummary {
        @AuraEnabled
        public Decimal totalAmount { get; set; }
        @AuraEnabled
        public Decimal totalPaid { get; set; }
        @AuraEnabled
        public Decimal outstanding { get; set; }
        @AuraEnabled
        public List<Payment__c> payments { get; set; }
    }

    @AuraEnabled
    public static Id recordPayment(
        Id sessionId,
        Decimal amount,
        String paymentMethod,
        String paymentNotes
    ) {
        if (sessionId == null) {
            throw new AuraHandledException('Session ID is required.');
        }

        if (amount == null || amount <= 0) {
            throw new AuraHandledException('Payment amount must be greater than zero.');
        }

        Set<String> validMethods = new Set<String>{ 'Cash', 'UPI', 'Card', 'Other' };

        if (!validMethods.contains(paymentMethod)) {
            throw new AuraHandledException('Invalid payment method.');
        }

        try {
            // Lock the session to prevent concurrent overpayments.
            Playing_Session__c sessionRecord = [
                SELECT Id, Session_Status__c, Total_Amount__c, Payer_Player__c, Payer_Name__c
                FROM Playing_Session__c
                WHERE Id = :sessionId
                WITH USER_MODE
                FOR UPDATE
            ];

            if (sessionRecord.Session_Status__c != 'Completed') {
                throw new AuraHandledException(
                    'Payments can only be recorded for completed sessions.'
                );
            }

            Decimal totalPaid = 0;

            for (Payment__c existingPayment : [
                SELECT Amount_Received__c
                FROM Payment__c
                WHERE Playing_Session__c = :sessionId
                WITH USER_MODE
            ]) {
                totalPaid += existingPayment.Amount_Received__c;
            }

            Decimal totalAmount = sessionRecord.Total_Amount__c == null
                ? 0
                : sessionRecord.Total_Amount__c;

            Decimal outstanding = (totalAmount - totalPaid).setScale(2, RoundingMode.HALF_UP);

            if (outstanding <= 0) {
                throw new AuraHandledException('This session is already fully paid.');
            }

            Decimal paymentAmount = amount.setScale(2, RoundingMode.HALF_UP);

            if (paymentAmount > outstanding) {
                throw new AuraHandledException(
                    'Payment exceeds outstanding balance. Outstanding: ' +
                    String.valueOf(outstanding)
                );
            }

            Payment__c newPayment = new Payment__c(
                Playing_Session__c = sessionId,
                Amount_Received__c = paymentAmount,
                Payment_Method__c = paymentMethod,
                Payment_Date__c = System.now(),
                Payer_Player__c = sessionRecord.Payer_Player__c,
                Payer_Name__c = sessionRecord.Payer_Name__c,
                Payment_Notes__c = paymentNotes
            );

            Database.insert(newPayment, AccessLevel.USER_MODE);

            return newPayment.Id;
        } catch (AuraHandledException ex) {
            throw ex;
        } catch (Exception ex) {
            throw new AuraHandledException('Unable to record payment: ' + ex.getMessage());
        }
    }

    @AuraEnabled
    public static PaymentSummary getPaymentSummary(Id sessionId) {
        if (sessionId == null) {
            throw new AuraHandledException('Session ID is required.');
        }

        PaymentSummary summary = new PaymentSummary();
        summary.totalPaid = 0;
        summary.payments = new List<Payment__c>();

        Playing_Session__c sessionRecord = [
            SELECT Id, Total_Amount__c
            FROM Playing_Session__c
            WHERE Id = :sessionId
            WITH USER_MODE
        ];

        summary.totalAmount = sessionRecord.Total_Amount__c == null
            ? 0
            : sessionRecord.Total_Amount__c;

        summary.payments = [
            SELECT
                Id,
                Name,
                Amount_Received__c,
                Payment_Method__c,
                Payment_Date__c,
                Payer_Name__c,
                Payment_Notes__c
            FROM Payment__c
            WHERE Playing_Session__c = :sessionId
            WITH USER_MODE
            ORDER BY Payment_Date__c DESC
        ];

        for (Payment__c payment : summary.payments) {
            summary.totalPaid += payment.Amount_Received__c;
        }

        summary.totalPaid = summary.totalPaid.setScale(2, RoundingMode.HALF_UP);

        summary.outstanding = (summary.totalAmount - summary.totalPaid)
            .setScale(2, RoundingMode.HALF_UP);

        return summary;
    }
}
