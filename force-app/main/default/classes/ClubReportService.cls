public with sharing class ClubReportService {

    public class RevenueSummary {
        @AuraEnabled public Decimal totalBilled { get; set; }
        @AuraEnabled public Decimal totalCollected { get; set; }
        @AuraEnabled public Decimal outstanding { get; set; }
    }

    public class PaymentMethodSummary {
        @AuraEnabled public String paymentMethod { get; set; }
        @AuraEnabled public Decimal totalCollected { get; set; }
        @AuraEnabled public Integer transactionCount { get; set; }
    }

    public class PlayerHistory {
        @AuraEnabled public Id playerId { get; set; }
        @AuraEnabled public String playerName { get; set; }
        @AuraEnabled public Integer sessionCount { get; set; }
        @AuraEnabled public Decimal totalFrames { get; set; }
        @AuraEnabled public Decimal totalHours { get; set; }
        @AuraEnabled public Decimal totalBilled { get; set; }
    }

    // 1. Player-wise playing history
    @AuraEnabled
    public static List<Session_Player__c> getPlayerHistory(Id playerId) {

        if (playerId == null) {
            throw new AuraHandledException('Player ID is required.');
        }

        return [
            SELECT Id, Player__c, Player__r.Name,
                   Playing_Session__c,
                   Playing_Session__r.Name,
                   Playing_Session__r.Start_Time__c,
                   Playing_Session__r.End_Time__c,
                   Playing_Session__r.Session_Type__c,
                   Playing_Session__r.Duration_Minutes__c,
                   Playing_Session__r.Total_Frames__c,
                   Playing_Session__r.Total_Amount__c,
                   Playing_Session__r.Session_Status__c,
                   Frames_Participated__c
            FROM Session_Player__c
            WHERE Player__c = :playerId
            AND Playing_Session__r.Session_Status__c = 'Completed'
            WITH USER_MODE
            ORDER BY Playing_Session__r.Start_Time__c DESC
            LIMIT 200
        ];
    }

    // 2. Table-wise session history
    @AuraEnabled
    public static List<Playing_Session__c> getTableHistory(Id tableId) {

        if (tableId == null) {
            throw new AuraHandledException('Table ID is required.');
        }

        return [
            SELECT Id, Name, Club_Table__c,
                   Club_Table__r.Name,
                   Session_Type__c,
                   Start_Time__c,
                   End_Time__c,
                   Duration_Minutes__c,
                   Total_Frames__c,
                   Total_Amount__c,
                   Session_Status__c
            FROM Playing_Session__c
            WHERE Club_Table__c = :tableId
            AND Session_Status__c = 'Completed'
            WITH USER_MODE
            ORDER BY Start_Time__c DESC
            LIMIT 200
        ];
    }

    // 3. Revenue summary for a date range
    @AuraEnabled
    public static RevenueSummary getRevenueSummary(
        Date fromDate,
        Date toDate
    ) {

        if (fromDate == null || toDate == null || fromDate > toDate) {
            throw new AuraHandledException('Please provide a valid date range.');
        }

        DateTime rangeStart = DateTime.newInstance(
            fromDate,
            Time.newInstance(0, 0, 0, 0)
        );

        DateTime rangeEnd = DateTime.newInstance(
            toDate.addDays(1),
            Time.newInstance(0, 0, 0, 0)
        );

        RevenueSummary summary = new RevenueSummary();
        summary.totalBilled = 0;
        summary.totalCollected = 0;
        summary.outstanding = 0;

        List<Playing_Session__c> sessions = [
            SELECT Id, Total_Amount__c
            FROM Playing_Session__c
            WHERE Session_Status__c = 'Completed'
            AND Billed_At__c >= :rangeStart
            AND Billed_At__c < :rangeEnd
            WITH USER_MODE
        ];

        Set<Id> sessionIds = new Set<Id>();

        for (Playing_Session__c sessionRecord : sessions) {
            sessionIds.add(sessionRecord.Id);

            if (sessionRecord.Total_Amount__c != null) {
                summary.totalBilled += sessionRecord.Total_Amount__c;
            }
        }

        if (!sessionIds.isEmpty()) {

            List<Payment__c> payments = [
                SELECT Amount_Received__c
                FROM Payment__c
                WHERE Playing_Session__c IN :sessionIds
                AND Payment_Date__c >= :rangeStart
                AND Payment_Date__c < :rangeEnd
                WITH USER_MODE
            ];

            for (Payment__c payment : payments) {
                summary.totalCollected += payment.Amount_Received__c == null
                    ? 0
                    : payment.Amount_Received__c;
            }

            // Calculate remaining balance for the sessions in this
            // billing period, including payments made after the period.
            List<Payment__c> allPayments = [
                SELECT Playing_Session__c, Amount_Received__c
                FROM Payment__c
                WHERE Playing_Session__c IN :sessionIds
                WITH USER_MODE
            ];

            Map<Id, Decimal> paidBySession = new Map<Id, Decimal>();

            for (Payment__c payment : allPayments) {
                Decimal previous = paidBySession.containsKey(
                    payment.Playing_Session__c
                ) ? paidBySession.get(payment.Playing_Session__c) : 0;

                paidBySession.put(
                    payment.Playing_Session__c,
                    previous + payment.Amount_Received__c
                );
            }

            for (Playing_Session__c sessionRecord : sessions) {
                Decimal billed = sessionRecord.Total_Amount__c == null
                    ? 0
                    : sessionRecord.Total_Amount__c;

                Decimal paid = paidBySession.containsKey(sessionRecord.Id)
                    ? paidBySession.get(sessionRecord.Id)
                    : 0;

                Decimal balance = billed - paid;

                if (balance > 0) {
                    summary.outstanding += balance;
                }
            }
        }

        summary.totalBilled = summary.totalBilled.setScale(
            2, RoundingMode.HALF_UP
        );
        summary.totalCollected = summary.totalCollected.setScale(
            2, RoundingMode.HALF_UP
        );
        summary.outstanding = summary.outstanding.setScale(
            2, RoundingMode.HALF_UP
        );

        return summary;
    }

    // 4. Collection grouped by payment method
    @AuraEnabled
    public static List<PaymentMethodSummary> getPaymentMethodSummary(
        Date fromDate,
        Date toDate
    ) {

        if (fromDate == null || toDate == null || fromDate > toDate) {
            throw new AuraHandledException('Please provide a valid date range.');
        }

        DateTime rangeStart = DateTime.newInstance(
            fromDate,
            Time.newInstance(0, 0, 0, 0)
        );

        DateTime rangeEnd = DateTime.newInstance(
            toDate.addDays(1),
            Time.newInstance(0, 0, 0, 0)
        );

        List<PaymentMethodSummary> results =
            new List<PaymentMethodSummary>();

        for (AggregateResult result : [
            SELECT Payment_Method__c method,
                   SUM(Amount_Received__c) total,
                   COUNT(Id) transactionCount
            FROM Payment__c
            WHERE Payment_Date__c >= :rangeStart
            AND Payment_Date__c < :rangeEnd
            WITH USER_MODE
            GROUP BY Payment_Method__c
        ]) {
            PaymentMethodSummary item = new PaymentMethodSummary();
            item.paymentMethod = (String) result.get('method');
            item.totalCollected = (Decimal) result.get('total');
            item.transactionCount = (Integer) result.get('transactionCount');

            results.add(item);
        }

        return results;
    }
}
