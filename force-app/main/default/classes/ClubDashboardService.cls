public with sharing class ClubDashboardService {

    public class DashboardData {
        @AuraEnabled public Integer activeSessions { get; set; }
        @AuraEnabled public Integer totalTables { get; set; }
        @AuraEnabled public Integer availableTables { get; set; }
        @AuraEnabled public Integer occupiedTables { get; set; }
        @AuraEnabled public Integer maintenanceTables { get; set; }
        @AuraEnabled public Decimal todayBilled { get; set; }
        @AuraEnabled public Decimal todayCollected { get; set; }
        @AuraEnabled public Decimal totalOutstanding { get; set; }
        @AuraEnabled public List<Playing_Session__c> activeSessionList { get; set; }
    }

    @AuraEnabled
    public static DashboardData getDashboardData() {

        DashboardData data = new DashboardData();

        data.activeSessions = 0;
        data.totalTables = 0;
        data.availableTables = 0;
        data.occupiedTables = 0;
        data.maintenanceTables = 0;
        data.todayBilled = 0;
        data.todayCollected = 0;
        data.totalOutstanding = 0;
        data.activeSessionList = new List<Playing_Session__c>();

        DateTime todayStart = DateTime.newInstance(
            Date.today(),
            Time.newInstance(0, 0, 0, 0)
        );

        DateTime tomorrowStart = todayStart.addDays(1);

        // 1. Table statistics
        List<Club_Table__c> tables = [
            SELECT Id, Table_Status__c
            FROM Club_Table__c
            WHERE Is_Active__c = true
            WITH USER_MODE
        ];

        data.totalTables = tables.size();

        for (Club_Table__c tableRecord : tables) {
            if (tableRecord.Table_Status__c == 'Available') {
                data.availableTables++;
            } else if (tableRecord.Table_Status__c == 'Occupied') {
                data.occupiedTables++;
            } else if (tableRecord.Table_Status__c == 'Maintenance') {
                data.maintenanceTables++;
            }
        }

        // 2. Active sessions
        data.activeSessionList = [
            SELECT Id, Name, Start_Time__c, Session_Type__c,
                   Club_Table__c, Club_Table__r.Name,
                   Session_Status__c
            FROM Playing_Session__c
            WHERE Session_Status__c = 'Active'
            WITH USER_MODE
            ORDER BY Start_Time__c ASC
        ];

        data.activeSessions = data.activeSessionList.size();

        // 3. Completed sessions and total billed amount
        List<Playing_Session__c> completedSessions = [
            SELECT Id, Total_Amount__c, Billed_At__c
            FROM Playing_Session__c
            WHERE Session_Status__c = 'Completed'
            WITH USER_MODE
        ];

        Set<Id> completedSessionIds = new Set<Id>();

        for (Playing_Session__c sessionRecord : completedSessions) {
            completedSessionIds.add(sessionRecord.Id);

            if (
                sessionRecord.Billed_At__c != null &&
                sessionRecord.Billed_At__c >= todayStart &&
                sessionRecord.Billed_At__c < tomorrowStart
            ) {
                data.todayBilled += sessionRecord.Total_Amount__c == null
                    ? 0
                    : sessionRecord.Total_Amount__c;
            }
        }

        // 4. Payment statistics
        if (!completedSessionIds.isEmpty()) {

            List<Payment__c> payments = [
                SELECT Id, Playing_Session__c,
                       Amount_Received__c, Payment_Date__c
                FROM Payment__c
                WHERE Playing_Session__c IN :completedSessionIds
                WITH USER_MODE
            ];

            Map<Id, Decimal> paidBySession = new Map<Id, Decimal>();

            for (Payment__c payment : payments) {

                Decimal amount = payment.Amount_Received__c == null
                    ? 0
                    : payment.Amount_Received__c;

                Id sessionId = payment.Playing_Session__c;

                Decimal previousAmount = paidBySession.containsKey(sessionId)
                    ? paidBySession.get(sessionId)
                    : 0;

                paidBySession.put(sessionId, previousAmount + amount);

                if (
                    payment.Payment_Date__c != null &&
                    payment.Payment_Date__c >= todayStart &&
                    payment.Payment_Date__c < tomorrowStart
                ) {
                    data.todayCollected += amount;
                }
            }

            // 5. Outstanding balance across completed sessions
            for (Playing_Session__c sessionRecord : completedSessions) {

                Decimal billedAmount = sessionRecord.Total_Amount__c == null
                    ? 0
                    : sessionRecord.Total_Amount__c;

                Decimal paidAmount = paidBySession.containsKey(sessionRecord.Id)
                    ? paidBySession.get(sessionRecord.Id)
                    : 0;

                Decimal outstanding = billedAmount - paidAmount;

                if (outstanding > 0) {
                    data.totalOutstanding += outstanding;
                }
            }
        }

        data.todayBilled = data.todayBilled.setScale(
            2, RoundingMode.HALF_UP
        );

        data.todayCollected = data.todayCollected.setScale(
            2, RoundingMode.HALF_UP
        );

        data.totalOutstanding = data.totalOutstanding.setScale(
            2, RoundingMode.HALF_UP
        );

        return data;
    }
}
